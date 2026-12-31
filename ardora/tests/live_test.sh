#!/bin/bash
# The whole life of a real server, on a fresh Ubuntu 24.04 that is thrown away afterwards. It installs, plays, breaks and repairs.
#   sudo bash ardora/tests/live_test.sh <package.tar.gz> throw-this-machine-away
set -euo pipefail
package=$(realpath -e -- "${1:?package}") tests=$(cd "$(dirname "$0")" && pwd)
[ "${2:-}" = throw-this-machine-away ] || { echo "only for a machine that is thrown away afterwards" >&2; exit 2; }
[ ! -e /srv/ardora ] || { echo "there is a server on this machine already" >&2; exit 2; }
[ "$(id -u)" = 0 ] || { echo "use sudo" >&2; exit 2; }
step() { printf '\n######## %s\n' "$*"; }
fail() { echo "FAILED: $*" >&2; journalctl -u ardora -u ardora-api -n 40 --no-pager -o cat >&2 || true; exit 1; }
expect() { [ "$2" = "$3" ] || fail "$1: expected '$2', got '$3'"; echo "ok: $1"; }
refused() { # what, a part of the right reason, the command
  local what=$1 why=$2; shift 2
  if "$@" >/tmp/out 2>&1; then cat /tmp/out; fail "$what was accepted"; fi
  grep -qi -- "$why" /tmp/out || { cat /tmp/out; fail "$what was refused for another reason"; }; echo "ok: $what is refused"
}
one() { mariadb -N ardora -e "$1"; }
running() { cut -d' ' -f1 /srv/ardora/current/version.txt; }
plays() { python3 -I "$tests/login.py" 7171 anna 7172 "Anna Bell" <<<"Lamp-river-42" | tail -1; }
as() { local user=$1; shift; setpriv --reuid "$user" --regid "$user" --clear-groups "$@"; }

step "three packages: this one, a newer one, and one that does not start"
work=$(mktemp -d); mkdir "$work/www"; tar -xzf "$package" -C "$work"
first=$(basename "$(echo "$work"/ardora-*)"); first=${first#ardora-} second=2099.01.01-2 broken=2099.01.01-3
for v in $second $broken; do
  cp -r "$work/ardora-$first" "$work/ardora-$v"; sed -i "s/^[^ ]*/$v/" "$work/ardora-$v/version.txt"
  [ $v = $second ] || cp "$(type -P false)" "$work/ardora-$v/canary" # a program that ends at once
  mkdir "$work/www/live-$v"; tar -C "$work" -czf "$work/www/live-$v/ardora-$v-$(uname -m).tar.gz" "ardora-$v"
done
sum() { sha256sum "$work/www/live-$1/"*.gz | cut -d' ' -f1; }
export ARDORA_PACKAGES=http://127.0.0.1:8099
python3 -m http.server 8099 --bind 127.0.0.1 --directory "$work/www" >/dev/null 2>&1 & web=$!; trap 'kill $web' EXIT

step "install"
free_swap() { awk '/^SwapTotal/{print $2}' /proc/meminfo; }; swap_before=$(free_swap)
swaps() { swapon --show=NAME,SIZE --bytes --noheadings; cat /etc/fstab; }; swaps_before=$(swaps); echo half >/ardora.swap.part # as if an earlier run was interrupted
# Into a file, not through a pipe: a started service would keep the pipe open
bash "$work/ardora-$first/ardora/live/install.sh" >/tmp/install 2>&1 || { cat /tmp/install; fail "the installation"; }; cat /tmp/install
expect "version" "$first" "$(running)"
for unit in mariadb ardora ardora-api ardora-signup ardora-backup.timer; do expect "$unit after a reboot" enabled "$(systemctl is-enabled $unit)"; done
# Asked as each program's own user: in a container, root may not see whose port it is
for user in tibia ardora_api ardora_signup; do as $user ss -Hltnp | grep users: || true; done >/tmp/ports
expect "ports of the game, only on this machine" "$(printf '127.0.0.1:%s ' 7171 7172 7173 7174 7175 | xargs)" "$(awk '/"canary"/ {print $4}' /tmp/ports | sort -u | xargs)"
expect "the database: no network, no port" "1 0" "$(one "SELECT @@skip_networking") $(ss -Hltn | grep -c ':3306 ')"
expect "port of the API" "127.0.0.1:7180" "$(awk '/pid='"$(systemctl show -P MainPID ardora-api)"',/ {print $4}' /tmp/ports)"
expect "port of the account service" "127.0.0.1:7190" "$(awk '/pid='"$(systemctl show -P MainPID ardora-signup)"',/ {print $4}' /tmp/ports)"
for pair in ardora:tibia ardora-api:ardora_api ardora-signup:ardora_signup; do
  expect "user of ${pair%:*}" "${pair#*:}" "$(ps -o user:20= -p "$(systemctl show -P MainPID "${pair%:*}")" | xargs)"
done

step "the hourly report and the night window"
systemd=yes; [ "$(ps -o comm= -p 1)" = systemd ] || { systemd=no; echo "NOT CHECKED HERE: no systemd runs in this container. The next lines read the installed files, nothing puts the limits and the order in force"; }
timers() {
  local unit time file calendar key
  for unit in ardora-backup.timer ardora-report.timer apt-daily.timer apt-daily-upgrade.timer; do
    expect "$unit after a reboot" enabled "$(systemctl is-enabled "$unit")"
    expect "$unit now" active "$(systemctl is-active "$unit")"
    file=/etc/systemd/system/$unit.d/90-ardora.conf
    case $unit in
      ardora-backup.timer) time='*:30'; file=/etc/systemd/system/$unit ;;
      ardora-report.timer) time='*:20'; file=/etc/systemd/system/$unit ;;
      apt-daily.timer) time=06:35 ;;
      apt-daily-upgrade.timer) time=06:45 ;;
    esac
    calendar=$(sed -n 's/^OnCalendar=\(.\+\)/\1/p' "$file")
    expect "$unit in UTC" "*-*-* $time:00 UTC" "$calendar"; systemd-analyze calendar "$calendar"
    [ "$systemd" = yes ] || continue
    TZ=UTC LC_ALL=C systemctl list-timers --full --no-legend --no-pager "$unit" >"$work/next"
    [[ $(awk '{print substr($3, 1, 5)}' "$work/next") == $time ]] || fail "$unit is not due at $time UTC"
    [[ $unit != ardora-* ]] || continue
    expect "one time only" 1 "$(systemctl show -P TimersCalendar "$unit" | grep -o OnCalendar= | wc -l)"
    expect "no random delay" 0 "$(systemctl show -P RandomizedDelayUSec "$unit")"
    expect "no catching up" no "$(systemctl show -P Persistent "$unit")"
  done
  expect "unattended upgrades installed" installed "$(dpkg-query -W -f='${db:Status-Status}' unattended-upgrades)"
  for key in Enable Update-Package-Lists Unattended-Upgrade; do expect "$key" "on='1'" "$(apt-config shell on APT::Periodic::$key)"; done
  for key in Automatic-Reboot Automatic-Reboot-WithUsers; do expect "$key" "on='true'" "$(apt-config shell on Unattended-Upgrade::$key)"; done
  expect "reboot when needed" "at='now'" "$(apt-config shell at Unattended-Upgrade::Automatic-Reboot-Time)"
}
timers

step "limits and order for the memory"
while read -r unit most swap order; do
  for pair in MemoryMax:$most MemorySwapMax:$swap OOMScoreAdjust:$order; do expect "$unit, ${pair%:*}" "${pair#*:}" "$(systemctl show -P "${pair%:*}" "$unit")"; done
  [ $systemd = yes ] || continue
  pid=$(systemctl show -P MainPID "$unit"); group=/sys/fs/cgroup$(cut -d: -f3 "/proc/$pid/cgroup")
  expect "$unit, in force" "${most/infinity/max} ${swap/infinity/max} $order" "$(cat "$group/memory.max" "$group/memory.swap.max" "/proc/$pid/oom_score_adj" | xargs)"
done <<'L'
ardora 2621440000 0 -500
ardora-api 268435456 0 200
ardora-signup 134217728 0 200
mariadb infinity infinity -800
L
expect "swappiness after a reboot" "vm.swappiness = 10" "$(cat /etc/sysctl.d/90-ardora.conf)"
if systemd-detect-virt -cq; then
  echo "NOT CHECKED HERE: a container has no right to switch swap on or to set swappiness"
  expect "it says why there is no swap file" 1 "$(grep -c '^no swap file: this is a container' /tmp/install)"
  expect "and leaves nothing half done" "" "$(ls /ardora.swap* 2>/dev/null; grep '^/ardora.swap' /etc/fstab || true)"
else
  expect "swappiness now" 10 "$(cat /proc/sys/vm/swappiness)"
  if [ "$swap_before" != 0 ]; then
    expect "it says why there is no new swap file" 1 "$(grep -c '^no new swap file: this machine has' /tmp/install)"
    expect "the machine's own swap is as before" "$swaps_before" "$(swaps)"; expect "and no other file" "" "$(ls /ardora.swap* 2>/dev/null)"
  else
    expect "swap file" "/ardora.swap $((2147483648 - $(getconf PAGESIZE)))" "$(swapon --show=NAME,SIZE --bytes --noheadings | xargs)"
    expect "only root reads it" "600 root" "$(stat -c '%a %U' /ardora.swap)"
    expect "swap file after a reboot" 1 "$(grep -c '^/ardora.swap none swap sw 0 0$' /etc/fstab)"
    expect "and no half file" "" "$(ls /ardora.swap.part 2>/dev/null)"
  fi
fi
state() { cat /etc/systemd/system/ardora* /etc/systemd/system/mariadb.service.d/* /etc/mysql/mariadb.conf.d/90-ardora.cnf /etc/sysctl.d/90-ardora.conf /etc/fstab /etc/ardora/* | md5sum; free_swap; ls /var/backups/ardora
  for unit in mariadb ardora ardora-api ardora-signup; do pid=$(systemctl show -P MainPID $unit); echo "$unit, process $pid, order $(cat "/proc/$pid/oom_score_adj")"; done; }
before=$(state)
[ $systemd = no ] || choom -n 0 -p "$(systemctl show -P MainPID mariadb)" # as if an earlier run was interrupted: the next one must repair it, without a restart
bash "$work/ardora-$first/ardora/live/install.sh" >/tmp/install 2>&1 || { cat /tmp/install; fail "installing again"; }
expect "installing again changes nothing and restarts nothing" "$before" "$(state)"

step "a warning before the memory runs out" # with invented numbers; the last word says if this is a machine or a container
mkdir /tmp/machine /tmp/container /tmp/nolimit; printf '#!/bin/sh\nexit 1\n' >/tmp/machine/systemd-detect-virt; printf '#!/bin/sh\nexit 0\n' >/tmp/container/systemd-detect-virt; chmod 755 /tmp/{machine,container}/systemd-detect-virt
printf '#!/bin/sh\ncase "$*" in *MemoryMax*) echo infinity ;; *) exec %s "$@" ;; esac\n' "$(type -P systemctl)" >/tmp/nolimit/systemctl; chmod 755 /tmp/nolimit/systemctl
warns() { printf 'MemTotal: 4000000 kB\nMemAvailable: %s kB\nSwapTotal: %s kB\n%s\n' "$(($1 * 1024))" "$2" "${4:+RssAnon: $((${4:-0} * 1024)) kB}" >/tmp/meminfo; PATH=/tmp/$3:$PATH ARDORA_MEMINFO=/tmp/meminfo ardora problems; }
expect "500 MB left" "" "$(warns 500 2097148 machine)"
expect "499 MB left" "ARDORA: less than 500 MB of memory available. Who uses it: sudo systemd-cgtop -m" "$(warns 499 2097148 machine)"
expect "no swap on a machine" "ARDORA: no swap file. Run the installer again to make one" "$(warns 500 0 machine)"
expect "no swap in a container" "" "$(warns 500 0 container)"
expect "the game at 2249 of 2500 MB" "" "$(warns 500 2097148 machine 2249)"
expect "the game at 2250 of 2500 MB" 1 "$(warns 500 2097148 machine 2250 | grep -c 'the game uses 2250 of the 2500 MB')"
expect "the game without a limit" "" "$(PATH=/tmp/nolimit:$PATH warns 500 2097148 machine 2250)"
expect "with the real numbers" "" "$(ardora problems | grep -v 'MB of memory available' || true)" # this machine may really be low

step "the hourly report"
(
  cd "$work"
  openssl req -x509 -newkey rsa:2048 -nodes -days 10 -subj /CN=private.invalid -addext subjectAltName=IP:127.0.0.1 -keyout key -out cert 2>/dev/null
  python3 -I - <<'PYTHON' &
import http.server, pathlib, ssl
class Ping(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args): pass
    def do_GET(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        with open("received", "ab") as out:
            out.write(self.path.encode() + b" " + body + b"\n")
        self.send_response(403 if pathlib.Path("refuse").exists() else 200)
        self.end_headers()
        self.wfile.write(b"OK (not found)" if pathlib.Path("unknown").exists() else b"OK")
    do_POST = do_GET
server = http.server.HTTPServer(("127.0.0.1", 0), Ping)
tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls.load_cert_chain("cert", "key")
server.socket = tls.wrap_socket(server.socket, server_side=True)
pathlib.Path("port").write_text(str(server.server_port))
server.serve_forever()
PYTHON
  listener=$!; trap 'kill "$listener"' EXIT
  for _ in {1..50}; do [ ! -s port ] || break; sleep .1; done
  ping=https://127.0.0.1:$(cat port)/private-ping
  export CURL_CA_BUNDLE=$work/cert ARDORA_MEMINFO=$work/memory
  printf 'MemAvailable: 1000000 kB\nSwapTotal: 100000 kB\n' >memory
  mkdir bin
  printf '#!/bin/sh\necho "$@" >>arguments\nexec /usr/bin/curl "$@"\n' >bin/curl
  printf '#!/bin/sh\necho "$1" >>waited\nrm -f /etc/letsencrypt/live/second.invalid/cert.pem\n' >bin/sleep
  chmod 755 bin/*; export PATH=$work/bin:$PATH
  ardora report-to <<<"$ping" >said 2>&1; grep -q 'test report arrived' said || fail "no answer to the test"
  expect "only root reads the address" "600 root" "$(stat -c '%a %U' /etc/ardora/report-to)"
  for bad in "http://localhost/x" "$ping two" "$ping'" "$ping\"" "$ping?create=1" "$ping/"; do
    if ardora report-to <<<"$bad" >>said 2>&1; then fail "accepted a bad address"; fi
  done
  if ardora report-to an-argument >>said 2>&1; then fail "accepted the address as an argument"; fi
  touch unknown; if ardora report >>said 2>&1; then fail "an unknown address looked good"; fi; rm unknown; tail -n 1 received >last; sed -i '$d' received
  ardora report >>said 2>&1
  [ ! -e waited ] || fail "a good report waited"
  mkdir -p /etc/letsencrypt/live/{private,second}.invalid
  for name in private second; do cp cert "/etc/letsencrypt/live/$name.invalid/cert.pem"; done
  warning="ARDORA: a certificate expires within 14 days or cannot be read"
  expect "both certificates, without their names" "$warning"$'\n'"$warning" "$(ardora problems 2>&1)"
  ardora report >>said 2>&1 # one was renewed during the wait
  mv /etc/letsencrypt/live/{private,second}.invalid/cert.pem
  ardora report >>said 2>&1 # this time the only problem went away
  expect "two minutes each time" "120 120" "$(xargs <waited)"
  printf '/private-ping \n/private-ping \n/private-ping/fail %s\n/private-ping \n' "$warning" | cmp -s - received || fail "wrong reports"
  systemctl kill -s STOP ardora; ardora report >>said 2>&1; systemctl kill -s CONT ardora
  expect "a game that hangs" "/private-ping/fail ARDORA: the game runs, but nobody can get in" "$(tail -n 1 received)"
  expect "when it goes on" "" "$(ardora problems)"
  touch refuse
  if ardora report >>said 2>&1; then fail "a refused report looked good"; fi
  grep -q 'report could not be sent' said || fail "the failed report said nothing"
  if [ "$systemd" = yes ]; then # the service does not trust our own certificate
    if systemctl start ardora-report >>said 2>&1; then fail "accepted our own certificate"; fi
    journalctl -u ardora-report --no-pager >journal
    grep -q 'report could not be sent' journal || fail "no failed report in the journal"
    cat journal >>said
    systemctl reset-failed ardora-report
  fi
  ardora report-to off >>said 2>&1; [ ! -e /etc/ardora/report-to ] || fail "kept the address"
  cp received before; ardora report >>said 2>&1; cmp -s before received || fail "reported while off"
  grep -q -- '--config -' arguments || fail "curl did not read its settings from the pipe"
  if grep -qF private-ping said arguments; then fail "the address was shown, logged or passed to curl on the command line"; fi
)

step "an account, playing, saving"
ardora new-account anna <<<"Lamp-river-42"; ardora new-character anna "Anna Bell" female
expect "the list a client gets" "Anna Bell 7172" "$(python3 -I "$tests/login.py" 7171 anna <<<"Lamp-river-42")"
expect "playing" "Anna Bell was in the world" "$(plays)"
expect "saved" 1 "$(one "SELECT lastlogout>0 FROM players WHERE name='Anna Bell'")"
refused "a wrong password" "password is not correct" python3 -I "$tests/login.py" 7171 anna <<<"wrong"
refused "a stranger in the database" "access denied" as www-data mariadb ardora -e "SELECT 1"
expect "the API reads names" "Anna Bell" "$(as ardora_api mariadb -N ardora -e "SELECT name FROM players")"
expect "the API answers" 200 "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:7180/v1/players)"
bash "$work/ardora-$first/ardora/live/install.sh" >/dev/null; expect "installing again keeps everything" "Anna Bell was in the world" "$(plays)"
refused "the API reading passwords" "SELECT command denied" as ardora_api mariadb ardora -e "SELECT password FROM accounts"

step "a friend makes an account in the browser" # through nginx, with the lines from docs/ardora/signup.md
DEBIAN_FRONTEND=noninteractive apt-get install -y -q nginx >/dev/null
printf 'server {\nlisten 127.0.0.1:8098;\n%s\n}\n' "$(sed -n '/^```nginx/,/^```/p' "$tests/../../docs/ardora/signup.md" | sed '/^```/d')" >/etc/nginx/conf.d/signup.conf
nginx -t -q; systemctl restart nginx
site() { curl -s -m 20 "$@" http://127.0.0.1:8098/signup; }
form() { printf '{"account": "%s", "password": "%s", "character": "%s", "sex": "male"}' "$1" "$2" "$3"; }
sign_up() { site -H 'Content-Type: application/json' -H 'Origin: http://127.0.0.1:8098' -H "X-Real-IP: 203.0.113.$RANDOM" -d "$(form "$@")"; } # an invented address
says() { python3 -I -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1]))' "$1"; }
expect "at first it is off" False "$(site | says open)"; expect "and refuses" closed "$(sign_up ben Lamp-river-43 "Ben Friend" | says error)"
ardora signup on; expect "switched on" True "$(site | says open)"
before=$(one "CHECKSUM TABLE accounts, players")
expect "a taken name" account_taken "$(sign_up anna Lamp-river-43 "Ben Friend" | says error)"
expect "a name that is not allowed" character_invalid "$(sign_up ben Lamp-river-43 "ben" | says error)"
expect "a short password" password_short "$(sign_up ben Lamp "Ben Friend" | says error)"
expect "nothing changed by that" "$before" "$(one "CHECKSUM TABLE accounts, players")"
expect "a new account" True "$(sign_up ben Lamp-river-43 "Ben Friend" | says ok)"
expect "the friend plays at once" "Ben Friend was in the world" "$(python3 -I "$tests/login.py" 7171 ben 7172 "Ben Friend" <<<"Lamp-river-43" | tail -1)"
ardora backup with-ben >/dev/null; one "DELETE FROM accounts WHERE name='ben'"; ardora restore "$(ls /var/backups/ardora/with-ben-*.gz)"
expect "a new account comes back from a backup" "Ben Friend was in the world" "$(python3 -I "$tests/login.py" 7171 ben 7172 "Ben Friend" <<<"Lamp-river-43" | tail -1)"
for _ in $(seq 25); do last=$(sign_up ben Lamp "Ben Friend" | says error); done
expect "an invented address does not escape the limit" too_many_tries "$last"
refused "the account service reading names" "SELECT command denied" as ardora_signup mariadb -e "SELECT name FROM ardora.accounts"
journalctl -u ardora-signup -o cat >/tmp/log; grep -q "Ardora accounts on" /tmp/log || fail "its log cannot be read"
if grep -E 'Lamp|ben|[$][A-Za-z0-9+/]{22}[$]' /tmp/log; then fail "the log holds what somebody typed, or a stored password"; fi; echo "ok: its log holds nothing somebody typed, and no stored password"
ardora signup off; expect "switched off" False "$(site | says open)"; systemctl enable -q nginx; systemctl stop nginx
expect "nginx stopped" 1 "$(ardora problems | grep -c 'nginx is not running')"
systemctl disable -q nginx
expect "nginx switched off" 0 "$(ardora problems | grep -c nginx || true)"

step "restart, and a crash"
ardora restart; expect "playing after a restart" "Anna Bell was in the world" "$(plays)"
systemctl kill -s KILL ardora; sleep 5; ardora wait; expect "playing after a crash" "Anna Bell was in the world" "$(plays)"

step "an update of the database stops it and starts it again"
if [ $systemd = no ]; then echo "NOT CHECKED HERE: only the real systemd starts the game together with the database"
else systemctl stop mariadb; expect "the game without its database" inactive "$(systemctl is-active ardora || true)"; systemctl start mariadb; ardora wait; expect "playing after that" "Anna Bell was in the world" "$(plays)"; fi

step "backup and restore"
ardora backup; ardora newest-backup | gzip -t; good=$(ls -t /var/backups/ardora/manual-*.gz | head -1)
one "DELETE FROM accounts WHERE name='anna'"; refused "a deleted account" "password is not correct" python3 -I "$tests/login.py" 7171 anna <<<"Lamp-river-42"
ardora restore "$good"; expect "playing after the restore" "Anna Bell was in the world" "$(plays)"
gunzip -c "$good" >/tmp/whole.sql; head -c $(($(stat -c %s /tmp/whole.sql) / 2)) /tmp/whole.sql | gzip >/root/cut.sql.gz; refused "a cut-off backup" "not a complete backup" ardora restore /root/cut.sql.gz
expect "the newest backup is this world again" "" "$(cmp "$good" "$(ls -t /var/backups/ardora/*.gz | head -1)" 2>&1)"
one "DELETE FROM accounts WHERE name='anna'"; (cd /; ardora restore "$(basename "$good")" >/dev/null); expect "playing after a restore by the name alone" "Anna Bell was in the world" "$(plays)"
{ gunzip -c "$good" | grep -av '^-- Dump completed'; echo 'INSERT INTO nowhere VALUES (1);'; echo '-- Dump completed'; } | gzip >/root/unreadable.sql.gz
refused "a file that cannot be read back" "cannot be read back" ardora restore /root/unreadable.sql.gz; expect "the game goes on after that" "Anna Bell was in the world" "$(plays)"
systemctl stop mariadb; refused "a restore without the database" "does not answer" ardora restore "$good"; systemctl start mariadb; ardora start
expect "the game goes on" active "$(systemctl is-active ardora)"
systemctl stop ardora; one "SET FOREIGN_KEY_CHECKS=0; DROP TABLE players"; ardora restore "$good" >/dev/null; expect "playing after a restore over a damaged database" "Anna Bell was in the world" "$(plays)"
expect "what was left is kept" 1 "$(gunzip -c /var/backups/ardora/damaged-*.gz | grep -c "INSERT INTO .accounts.")"; rm /var/backups/ardora/damaged-*.gz

step "a failed backup is noticed"
seen() { run-parts /etc/update-motd.d 2>/dev/null | grep ARDORA | grep -v 'MB of memory available' || true; } # what the owner sees at login; that one has its own test
expect "at login when all is well" "" "$(seen)"
mv /usr/bin/mariadb-dump /usr/bin/mariadb-dump.away; refused "an hourly backup that cannot work" "failed" systemctl start ardora-backup; mv /usr/bin/mariadb-dump.away /usr/bin/mariadb-dump
expect "at login after that" 1 "$(seen | grep -c 'last backup FAILED')"
systemctl start ardora-backup; expect "at login after a good one" "" "$(seen)"
cp "$good" /root/good.gz; mkdir /root/away; mv /var/backups/ardora/*.gz /root/away/
expect "without any backup" 1 "$(seen | grep -c 'NO BACKUP')"; refused "fetching none" "no backup" ardora newest-backup
cp /root/cut.sql.gz /var/backups/ardora/manual-1.sql.gz; expect "with a damaged one" 1 "$(seen | grep -c 'DAMAGED')"; refused "fetching a damaged one" "not complete" ardora newest-backup
cp /root/good.gz /var/backups/ardora/manual-1.sql.gz; touch -d '2 hours ago' /var/backups/ardora/manual-1.sql.gz; expect "with one from two hours ago" "" "$(seen)"
touch -d '3 hours ago' /var/backups/ardora/manual-1.sql.gz; expect "with one from three hours ago" 1 "$(seen | grep -c 'hours old')"; touch -d '3 days ago' /var/backups/ardora/manual-1.sql.gz
expect "with an old one" 1 "$(seen | grep -c 'hours old')"; refused "fetching an old one" "hours old" ardora newest-backup
mv /root/away/*.gz /var/backups/ardora/

step "another computer fetches the backup" # this one plays both; the login is the one from the guide
DEBIAN_FRONTEND=noninteractive apt-get install -y -q openssh-server >/dev/null; install -d -m 755 /run/sshd /root/Desktop; mkdir -p -m 700 /root/.ssh; pgrep -x sshd >/dev/null || /usr/sbin/sshd
ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/ardora_copy
login() { ssh -i /root/.ssh/ardora_copy -o StrictHostKeyChecking=accept-new -o BatchMode=yes "$@"; }
refused "the key before it is let in" "permission denied" login ardora_copy@127.0.0.1
refused "nonsense instead of a key" "not a public key" ardora backup-login 'command="sh" ssh-ed25519 AAAA'
ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/second; ardora backup-login "$(cat /root/.ssh/ardora_copy.pub)"
ardora backup-login "$(cat /root/.ssh/second.pub)"; ardora backup-login "$(cat /root/.ssh/second.pub)"; expect "computers that may fetch" 2 "$(wc -l </var/lib/ardora-copy/.ssh/authorized_keys)"
newest=$(ls -t /var/backups/ardora/*.gz | head -1)
login ardora_copy@127.0.0.1 >/tmp/got; cmp /tmp/got "$newest"; echo "ok: it fetches the newest backup"
login ardora_copy@127.0.0.1 "cat /etc/passwd" >/tmp/got; cmp /tmp/got "$newest"; echo "ok: whatever it asks for, it gets only the backup"
refused "a tunnel through that login" "prohibited\|refused\|failed" login -o ExitOnForwardFailure=yes -N -R 9999:127.0.0.1:7171 ardora_copy@127.0.0.1
refused "more rights with sudo" "password\|not allowed" as ardora_copy sudo -n /usr/local/sbin/ardora backup
copy() { sh /srv/ardora/current/ardora/live/copy-backup.sh ardora_copy@127.0.0.1 /root/copies -i /root/.ssh/ardora_copy; }
rm -f /var/backups/ardora/last-copy; touch -d '4 days ago' /var/lib/ardora-copy/.ssh/authorized_keys; expect "when nobody ever fetched one" 1 "$(seen | grep -c 'no other computer')"
ardora newest-backup >/dev/null; expect "when only the owner reads one here" 1 "$(seen | grep -c 'no other computer')"
copy; expect "after the first copy" "" "$(seen)"; cmp /root/copies/ardora-*.sql.gz "$newest"; echo "ok: the copy is the newest backup"
touch -d '47 hours ago' /var/backups/ardora/last-copy; expect "not two days yet" "" "$(seen)"
touch -d '48 hours ago' /var/backups/ardora/last-copy; expect "when nobody fetches any more" 1 "$(seen | grep -c 'no other computer')"
copy; expect "and when somebody does again" "" "$(seen)"
touch -d '4 days ago' /var/backups/ardora/last-copy; ardora backup-login off; expect "no warning when it is switched off" "" "$(seen)"
refused "copying after it is switched off" "permission denied" copy
expect "note on the other computer" yes "$([ -e /root/Desktop/ARDORA-BACKUP-FAILED.txt ] && echo yes)"

step "everything moves to a new machine" # this one plays both here too
systemctl stop ardora ardora-signup; mkdir /root/move; ardora backup move >/dev/null; mv /var/backups/ardora/move-*.gz /root/move/move.sql.gz; ardora contents >/root/move/move.txt
past() { python3 -I -c 'import sqlite3,sys; db=sqlite3.connect("/var/lib/ardora-api/api.sqlite"); print(db.execute(sys.argv[1]).fetchall()); db.commit()' "$1"; }
passwords() { gunzip -c "$1" | LC_ALL=C sed -n '/^INSERT INTO `accounts`/,/;$/p' | grep -aoE "'([0-9a-f]{40}|[$][A-Za-z0-9+/]+[$][A-Za-z0-9+/]+)'" | sort; } # the rows are on their own lines
accounts=$(awk '$1 == "accounts" {print $2}' /root/move/move.txt); [ "$accounts" -gt 0 ] || fail "no accounts to move"
systemctl stop ardora-api; past "INSERT INTO events(time,type,player) VALUES(9999999999,'death','From The Old Machine')" >/dev/null
python3 -I /srv/ardora/current/ardora/scripts/history.py save /var/lib/ardora-api/api.sqlite /var/lib/ardora/events /root/move/history.sqlite
past "DELETE FROM events WHERE player='From The Old Machine'" >/dev/null; ardora start # from here on this is the new machine, with an account of its own
one "UPDATE accounts SET name='another' WHERE name='anna'"; state() { ardora contents | grep -v ^players_online | md5sum; systemctl is-active ardora; past "SELECT COUNT(*) FROM events WHERE player='From The Old Machine'"; mariadb -N -e "SHOW DATABASES LIKE 'ardora_try'"; }; before=$(state)
refused "a move without a clear yes" "nothing was changed" ardora move-in /root/move <<<"no"
mkdir /root/bad; cp /root/move/* /root/bad/; sed -i 's/^accounts .*/accounts 1 2/' /root/bad/move.txt
refused "a move that lost something" "tables differ: accounts$" ardora move-in /root/bad <<<"yes"
cp /root/cut.sql.gz /root/bad/move.sql.gz; refused "a move that was cut off" "not complete" ardora move-in /root/bad <<<"yes"
expect "the new machine after all that" "$before" "$(state)"
printf 'old=%s\nfile=%s\ndb=0\n' "$first" "$good" >/srv/ardora/before-update # as if there had been an update before
ardora move-in /root/move <<<"yes" >/tmp/out 2>&1 || { cat /tmp/out; fail "the move"; }; grep "the same: all" /tmp/out
moved=$(ls /var/backups/ardora/moved-*.gz); ardora newest-backup | cmp - "$moved"; echo "ok: other computers get the moved world now"
expect "passwords in the old world and in the moved one" "$accounts $accounts" "$(passwords /root/move/move.sql.gz | wc -l) $(passwords "$moved" | wc -l)"
expect "old passwords in it" "" "$(comm -12 <(passwords "$moved") <(passwords /root/move/move.sql.gz))"
refused "going back to the world from before the move" "no update to take back" ardora go-back
expect "the dashboard's history" 1 "$(past "SELECT COUNT(*) FROM events WHERE player='From The Old Machine'" | tr -dc 0-9)"
refused "the password from the old machine" "password is not correct" plays
ardora new-password anna <<<"Lamp-river-42" >/dev/null; expect "playing after the move" "Anna Bell was in the world" "$(plays)"
expect "the friend is still there" "Ben Friend" "$(one "SELECT p.name FROM players p JOIN accounts a ON a.id=p.account_id WHERE a.name='ben'")"
refused "the friend's old password" "password is not correct" python3 -I "$tests/login.py" 7171 ben <<<"Lamp-river-43"
ardora bot-passwords /root/moved-bots.json ben >/tmp/said 2>&1; expect "file with the bots' new passwords" 600 "$(stat -c %a /root/moved-bots.json)"
bot() { python3 -I -c 'import json; print(json.load(open("/root/moved-bots.json"))[0]["'"$1"'"])'; }
python3 -I "$tests/login.py" 7171 ben <<<"$(bot password)" >/dev/null; echo "ok: a bot that came along can log in again"
journalctl --no-pager >/tmp/log 2>&1 || true; [ -s /tmp/log ] || fail "the log cannot be read"; cat /tmp/log >>/tmp/said # into a file: grep -q would end the pipe early, and that looks like "not found"
if grep -qF -- "$(bot password)" /tmp/said; then echo "FAILED: a bot's password was shown or logged"; exit 1; fi

step "no database, and one that was filled only half"
ardora backup whole >/dev/null; kept=$(ls /var/backups/ardora/whole-*.gz); cp /root/move/move.sql.gz /root/bad/
gone() { systemctl stop ardora; mariadb -e "DROP DATABASE ardora"; }
systemctl stop ardora; systemctl stop mariadb; refused "a move while the database does not answer" "does not answer" ardora move-in /root/bad; systemctl start mariadb
gone; refused "a bad move when there is no database" "tables differ: accounts$" ardora move-in /root/bad </dev/null
top=$work/ardora-$first; cp "$top/schema.sql" /tmp/schema.sql
sed -i '/^CREATE TABLE IF NOT EXISTS `players`/i \\\\! kill -9 $(ps -o ppid= -p $PPID) $PPID' "$top/schema.sql" # ends the installer and its database client in the middle
bash "$top/ardora/live/install.sh" >/tmp/install 2>&1 && fail "the installation was not cut off"; cp /tmp/schema.sql "$top/schema.sql"
expect "a half-filled database" "1 0" "$(one "SELECT SUM(table_name='accounts'), SUM(table_name='players') FROM information_schema.tables WHERE table_schema='ardora'" | tr '\t' ' ')"
bash "$top/ardora/live/install.sh" >/tmp/install 2>&1 || { cat /tmp/install; fail "installing after that"; }
expect "filled to the end, and empty" "0 0" "$(one "SELECT (SELECT COUNT(*) FROM accounts), (SELECT COUNT(*) FROM players)" | tr '\t' ' ')"
gone; ardora restore "$kept" >/dev/null; expect "playing after a restore without any database" "Anna Bell was in the world" "$(plays)"; rm /var/backups/ardora/damaged-*.gz
one "CREATE TABLE ardora_filling (id INT)"; refused "filling a database with accounts in it again" "Nothing was deleted" bash "$top/ardora/live/install.sh"
one "DROP TABLE ardora_filling"; expect "and everybody is still there" "Anna Bell was in the world" "$(plays)"

step "a database that was filled on another processor" # made-up accounts, saved on an ARM machine by database_test.sh
mariadb -e "CREATE DATABASE other CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"; gunzip -c "$tests/moved/move.sql.gz" | mariadb other
expect "all of it on $(uname -m)" "$(cat "$tests/moved/move.txt")" "$(bash /srv/ardora/current/ardora/scripts/contents.sh mariadb other)"; mariadb -e "DROP DATABASE other"

step "update and going back"
refused "a package with a wrong sum" "not the expected file" ardora update $second "$(printf '0%.0s' {1..64})"; expect "version" "$first" "$(running)"
argon=$(python3 -I -c 'import argon2; print(*argon2.__path__)'); mv "$argon" "$argon.away"
refused "an update without python3-argon2" "apt-get install python3-argon2" ardora update $second "$(sum $second)"; mv "$argon.away" "$argon"
list() { mkdir "$work/list-$1"; echo "logger.info('Discover list $1')" >"$work/list-$1/main.lua"; echo "return {}" >"$work/list-$1/data.inc"; }
pack_list() { tar -C "$work" -czf "$work/list-$1.tar.gz" "list-$1"; sha256sum "$work/list-$1.tar.gz" | cut -d' ' -f1; }
list one; list two; list more; touch "$work/list-more/third.lua"; lists=/srv/ardora/releases; place=data-otservbr-global/scripts/ardora/discovery
two=$(pack_list two) more=$(pack_list more)
refused "a Discover file without its sum" "needs its sha256" ardora update $second "$(sum $second)" "$work/list-two.tar.gz"
refused "a Discover file with a wrong sum" "not the expected one" ardora update $second "$(sum $second)" "$work/list-two.tar.gz" "$more"
refused "a Discover file with more in it" "nothing else" ardora update $second "$(sum $second)" "$work/list-more.tar.gz" "$more"
expect "version" "$first" "$(running)"; expect "nothing of the new version" no "$([ -e /srv/ardora/releases/$second ] && echo yes || echo no)"
remove_timers() {
  systemctl disable -q --now ardora-report.timer
  rm /etc/systemd/system/apt-daily{,-upgrade}.timer.d/90-ardora.conf /etc/apt/apt.conf.d/zz-ardora
}
remove_timers
install -d -m 750 -g tibia "$lists/$first/$place"; install -m 640 -g tibia "$work"/list-one/* "$lists/$first/$place/" # the version before has a list too
mv /usr/bin/mariadb-dump /usr/bin/mariadb-dump.away; refused "an update without a backup" "the backup failed" ardora update $second "$(sum $second)"; mv /usr/bin/mariadb-dump.away /usr/bin/mariadb-dump
expect "the game goes on after that" "$first active" "$(running) $(systemctl is-active ardora)"; expect "playing after that" "Anna Bell was in the world" "$(plays)"
heard() { journalctl -u ardora -o cat --no-pager | grep -c "Discover list $1" || true; } # how often the game has read it
n=$(heard two); ardora update $second "$(sum $second)" "$work/list-two.tar.gz" "$two"; timers
expect "the new list, for nobody but the game" "750 root tibia 640 root tibia 640 root tibia" "$(cd "$lists/$second/$place"; stat -c '%a %U %G' . data.inc main.lua | xargs)"
expect "the game reads it" $((n + 1)) "$(heard two)"
 expect "version" $second "$(running)"; expect "playing in the new version" "Anna Bell was in the world" "$(plays)"
was=$(grep ^db= /srv/ardora/before-update); sed -i 's/^db=.*/db=0/' /srv/ardora/before-update # as if the update had changed the database
ardora restore "$good" stopped >/dev/null; refused "going back after a restore, without a word about it" "NOT the backup you put back" ardora go-back
refused "older data without a clear yes" "nothing was changed" ardora go-back --lose-new-data <<<"no"; sed -i "s/^db=.*/$was/" /srv/ardora/before-update
n=$(heard one); ardora go-back; expect "the list from before" $((n + 1)) "$(heard one)"
expect "version" "$first" "$(running)"; expect "playing in the old version" "Anna Bell was in the world" "$(plays)"
refused "an update that does not start" "going back to $first" ardora update $broken "$(sum $broken)"
expect "it had really been tried" yes "$([ -d /srv/ardora/releases/$broken ] && echo yes)"
expect "without a new list the old one comes along" "" "$(diff -r "$lists/$first/$place" "$lists/$broken/$place" 2>&1)"
expect "the newest backup after it is this world" "" "$(cmp "$(ls -t /var/backups/ardora/*.sql.gz | head -1)" "$(ls -t /var/backups/ardora/before-update-*.gz | head -1)" 2>&1)"
expect "version after an update that does not start" "$first" "$(running)"; expect "playing after it" "Anna Bell was in the world" "$(plays)"

step "state"
ardora status; for unit in ardora mariadb ardora-api ardora-signup; do echo "$unit: most memory so far $(($(systemctl show -P MemoryPeak $unit) / 1048576)) MB"; done

# The package must run on any cheap machine, not only on one like the build machine. These two are simpler than anything one can rent today.
step "an old, simple processor"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q qemu-user-static gcc >/dev/null
case $(uname -m) in
  x86_64) old="qemu-x86_64-static -cpu qemu64" new="-mavx2 -O3" ;;
  aarch64) old="qemu-aarch64-static -cpu cortex-a53" new="-march=armv8.1-a+lse -mno-outline-atomics -O3" ;;
esac
cat >/tmp/new.c <<'C'
int a[64], b[64]; volatile int n = 64;
int main(void) { for (int i = 0; i < 64; i++) b[i] = i; for (int i = 0; i < n; i++) a[i] += b[i] * 3; __atomic_fetch_add(&a[1], 1, __ATOMIC_SEQ_CST); return a[1] == 4 ? 0 : 1; }
C
gcc -static $new -o /tmp/new /tmp/new.c; refused "a program for a newer processor" "illegal instruction" bash -c "$old /tmp/new; exit \$?"
gcc -static -O3 -o /tmp/plain /tmp/new.c; $old /tmp/plain; echo "ok: a plain program runs"
mkdir -p /run/systemd/system/ardora.service.d
printf '[Service]\nExecStart=\nExecStart=/usr/bin/%s /srv/ardora/current/canary\nSystemCallFilter=\n' "$old" >/run/systemd/system/ardora.service.d/old.conf
systemctl daemon-reload; systemctl restart ardora
for _ in 1 2 3 4 5 6; do if ardora wait; then break; fi; done
expect "restarts on the old processor" 0 "$(systemctl show -P NRestarts ardora)"
expect "playing on the old processor" "Anna Bell was in the world" "$(plays)"
rm -r /run/systemd/system/ardora.service.d; systemctl daemon-reload; systemctl restart ardora; ardora wait
printf '\nthe whole rehearsal passed on %s\n' "$(uname -m)"
