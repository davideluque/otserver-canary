#!/bin/bash
# The hourly backup of the real server, in a throwaway database: every file is put back as a test, and only a few of them stay.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
image=$(grep -om1 'mariadb@sha256:[0-9a-f]*' "$repo/ardora/docker/compose.yml") name=ardora-backuptest-$$
trap 'docker rm -f "$name" >/dev/null 2>&1' EXIT
docker run -d --rm --name "$name" --network none --cpus=1 --memory=1g --tmpfs /var/lib/mysql -v "$repo:/repo:ro" \
  -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=1 -e MARIADB_DATABASE=ardora "$image" >/dev/null
for _ in $(seq 60); do docker exec "$name" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1 && break; sleep 0.5; done
docker exec -i "$name" mariadb ardora <"$repo/schema.sql"
docker exec -i "$name" bash -s <<'I'
set -euo pipefail
b=/var/backups/ardora; mkdir -p -m 700 $b
ardora() { bash /repo/ardora/live/ardora "$@"; }
fail() { echo "FAILED: $*" >&2; cat /tmp/said >&2 || true; exit 1; }
expect() { [ "$2" = "$3" ] || fail "$1: expected '$2', got '$3'"; }
files() { (cd $b && ls | xargs); }
no_try() { expect "nothing left of the test: $1" "" "$(mariadb -N -e "SHOW DATABASES LIKE 'ardora_try'")"; }
mariadb ardora -e "INSERT INTO accounts (name,email,password) VALUES ('zoë','z','a''b\\\\c'); INSERT INTO players (name,account_id,conditions) VALUES ('Anna Bell',LAST_INSERT_ID(),X'00FF27220A5C'), ('Ben',1,'')"

# What was there before the rule, or made by hand, stays, however old it is
for old in daily-20250101T063000Z manual-20250101T120000Z before-update-20250102T120000Z; do echo old | gzip >$b/$old.sql.gz; touch -d '300 days ago' $b/$old.sql.gz; done
others=$(files)
ardora backup auto >/tmp/said 2>&1 || fail "the first backup"; no_try "a good one"
expect "one new file, only for root" "1 600" "$(ls $b/auto-*.sql.gz | wc -l) $(stat -c %a $b/auto-*.sql.gz)"
[ "$(gunzip -c $b/auto-*.sql.gz | grep -ac 'Anna Bell')" -gt 0 ] || fail "Anna is not in it"
rm $b/auto-*
# Twenty days with a backup every hour: the newest six stay, and the last one of each of fourteen days
now=$(date -u +%s); for h in $(seq 1 480); do echo x | gzip >$b/auto-$(date -u -d "@$((now - h * 3600))" +%Y%m%dT%H%M%SZ).sql.gz; done
all=$(cd $b; ls -r auto-*)
ardora backup auto >/tmp/said 2>&1 || fail "with many old ones"
new=$(cd $b; ls -r auto-* | head -1)
want=$({ printf '%s\n%s\n' "$new" "$all" | head -6; printf '%s\n%s\n' "$new" "$all" | awk '{d=substr($0,6,8)} !s[d]++' | head -14; } | sort -u | xargs)
expect "the ones that stay" "$want" "$(cd $b; ls auto-* | xargs)"
expect "all others are untouched" "$others" "$(cd $b; ls | grep -v ^auto- | xargs)"
before=$(files); ardora backup >/tmp/said 2>&1 || fail "one by hand"
expect "one by hand takes nothing away" "$before" "$(cd $b; ls | grep -v "$(basename "$(ls -t $b/manual-2* | head -1)")" | xargs)"

# Backups that look whole and are not
real=$(type -P mariadb-dump) kept=$(files); mkdir /tmp/bin
broken() { printf '#!/bin/bash\n%s\n' "$1" >/tmp/bin/mariadb-dump; chmod 755 /tmp/bin/mariadb-dump; if PATH=/tmp/bin:$PATH ardora backup auto >/tmp/said 2>&1; then fail "$2 counts as a backup"; fi
  grep -q 'could not be put back' /tmp/said || fail "$2: another reason"; no_try "$2"
  expect "$2: the good ones are still there" "$kept" "$(cd $b; ls | grep -v ^unproven- | xargs)"; expect "$2: kept to be looked at" 1 "$(ls $b/unproven-*.gz | wc -l)"; }
broken "$real \"\$@\" | sed 's/^-- Dump completed/INSERT INTO nowhere VALUES (1);\n&/'" "one that cannot be read"
sleep 1; broken "$real \"\$@\" | if [ \"\${!#}\" = ardora_try ]; then sed 's/Anna Bell/Anna Bill/'; else cat; fi" "one that comes back different"
broken "if [ \"\${!#}\" = ardora_try ]; then exit 1; fi; exec $real \"\$@\"" "one that cannot be compared"
ardora backup auto >/tmp/said 2>&1 || fail "a good one after that"
expect "half files" "" "$(cd $b; ls | grep -E 'part|again' || true)"
old=$(cd $b; ls auto-* | sed -n 3p); day=${old:5:8}; : >$b/auto-${day}T235959Z.sql.gz; ardora backup auto >/tmp/said 2>&1; [ -e "$b/$old" ] || fail "a damaged file took the place of a good one"; rm $b/auto-${day}T235959Z.sql.gz
for name in auto-party unproven; do if ardora backup $name >/tmp/said 2>&1; then fail "a name that the rule would take for its own"; fi; done

# Whatever goes wrong before anything was changed: a game that ran goes on, a stopped one stays stopped. systemctl is a stand-in that only remembers
mkdir -p /srv/ardora/releases/{2026.01.01-1,2026.01.01-2}/ardora/live; ln -s releases/2026.01.01-2 /srv/ardora/current; for v in 2026.01.01-1 2026.01.01-2; do echo "$v x" >/srv/ardora/releases/$v/version.txt; cp /repo/ardora/live/* /srv/ardora/releases/$v/ardora/live/; done
cat >/usr/local/bin/systemctl <<'S'
#!/bin/bash
[ "$*" != "restart ardora-api" ] || [ ! -e /tmp/no-api ] || exit 1
for unit in "${@:2}"; do case $1 in start | restart) echo active >"/run/unit-$unit" ;; stop) echo inactive >"/run/unit-$unit" ;; is-active) [ "$unit" = -q ] || { cat "/run/unit-$unit"; grep -qx active "/run/unit-$unit"; exit; } ;; esac; done
S
printf '#!/bin/sh\n' >/usr/local/bin/sleep; printf '#!/bin/sh\n' >/usr/local/bin/curl; chmod 755 /usr/local/bin/{systemctl,sleep,curl}
game() { echo "$1" >/run/unit-ardora; echo "$1" >/run/unit-ardora-signup; }
is() { expect "$1: the game" "$2" "$(cat /run/unit-ardora)"; expect "$1: the world" "$world" "$(mariadb -N ardora -e 'CHECKSUM TABLE accounts, players' | xargs)"; no_try "$1"; }
world=$(mariadb -N ardora -e 'CHECKSUM TABLE accounts, players' | xargs); good=$(ls -t $b/auto-*.gz | head -1)
{ gunzip -c "$good" | grep -av '^-- Dump completed'; echo 'INSERT INTO nowhere VALUES (1);'; echo '-- Dump completed'; } | gzip >/root/unreadable.sql.gz
printf 'old=2026.01.01-1\nfile=/root/unreadable.sql.gz\ndb=0\n' >/srv/ardora/before-update
printf '#!/bin/bash\nkill -TERM $PPID\n' >/tmp/bin/mariadb-dump
for state in active inactive; do
  game $state; if ardora restore /root/unreadable.sql.gz >/tmp/said 2>&1; then fail "restored an unreadable file"; fi; is "a file that cannot be read back" $state
  if ardora go-back --lose-new-data </dev/null >/tmp/said 2>&1; then fail "went back to an unreadable file"; fi; is "going back to such a file" $state; expect "version" 2026.01.01-2 "$(cut -d' ' -f1 /srv/ardora/current/version.txt)"
  if PATH=/tmp/bin:$PATH ardora restore "$good" >/tmp/said 2>&1; then fail "went on after it was ended"; fi; is "ended during the backup" $state
done
# An update that does not start goes back, also when nothing more can be saved
sed -i "s|^file=.*|file=$good|" /srv/ardora/before-update; game activating; printf '#!/bin/sh\nexit 1\n' >/tmp/bin/mariadb-dump
PATH=/tmp/bin:$PATH update_failed=yes ardora go-back --lose-new-data >/tmp/said 2>&1 || true # nobody listens here, so it ends with "NOT online"
is "back from a broken update without a new backup" active; expect "version after that" 2026.01.01-1 "$(cut -d' ' -f1 /srv/ardora/current/version.txt)"
# The same with a full disk: nothing can be saved, and nothing can be loaded into the try-out database
again() { ln -sfn releases/2026.01.01-2 /srv/ardora/current; printf 'old=2026.01.01-1\nfile=%s\ndb=%s\n' "$good" "$(mariadb -N ardora -e "SELECT value FROM server_config WHERE config='db_version'")" >/srv/ardora/before-update; game activating; }
again; printf '#!/bin/bash\n[ "$*" != ardora_try ] || { cat >/dev/null; exit 1; }\nexec %s "$@"\n' "$(type -P mariadb)" >/tmp/bin/mariadb; chmod 755 /tmp/bin/mariadb
PATH=/tmp/bin:$PATH update_failed=yes ardora go-back --lose-new-data >/tmp/said 2>&1 || true; grep -q '^ATTENTION' /tmp/said || fail "no word about the backup that could not be put back"
is "back from a broken update with a full disk" active; expect "version after that" 2026.01.01-1 "$(cut -d' ' -f1 /srv/ardora/current/version.txt)"
# The API is not needed for playing
touch /tmp/no-api; game active; ardora restore "$good" >/tmp/said 2>&1 || true; is "a restore while the API does not start" active
again; ardora go-back >/tmp/said 2>&1 || true; is "going back while the API does not start" active; expect "version after that" 2026.01.01-1 "$(cut -d' ' -f1 /srv/ardora/current/version.txt)"
echo "hourly backups: ok"
I
