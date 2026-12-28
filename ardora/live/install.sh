#!/bin/bash
# Installs the real server. Run once, as root, from the unpacked package: sudo bash install.sh
# It stops at the first problem. Running it again continues; it never touches an existing database.
set -euo pipefail
umask 022 # whatever the shell had: MariaDB ignores a settings file that everybody may write
here=$(cd "$(dirname "$0")/../.." && pwd)
say() { printf '\n== %s\n' "$*"; }
stop() { echo "STOPPED: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || stop "run this with sudo"
. /etc/os-release; [ "$ID $VERSION_ID" = "ubuntu 24.04" ] || stop "this package is for Ubuntu 24.04, here is $PRETTY_NAME"
built_for=$(bash "$here/ardora/live/built-for.sh" "$here/canary")
[ "$(uname -m)" = "$built_for" ] || stop "this package is for $built_for, this machine is $(uname -m): take the other package"
swap() { awk '/^SwapTotal/{print int($2/1024)}' /proc/meminfo; } # MB
swapfile=/ardora.swap; rm -f $swapfile.part # half a file, from a run that was interrupted
need=4000000; command -v mariadb >/dev/null || need=5000000 # KB; less is enough to go on where an earlier run stopped
[ "$(swap)" != 0 ] || [ -e $swapfile ] || systemd-detect-virt -cq || need=$((need + 2048 * 1024))
[ "$(df --output=avail -k / | tail -1)" -gt $need ] || stop "not enough free on the disk: $((need / 1048576 + 1)) GB are needed"

say "1/6 Database program and Python"
if command -v mariadb >/dev/null && [ ! -e /etc/ardora/server.lua ]; then
  others=$(mariadb -N -e "SHOW DATABASES" 2>/dev/null | grep -vxE 'mysql|sys|information_schema|performance_schema|ardora|ardora_signup' || true)
  [ -z "$others" ] || stop "MariaDB already holds other databases ($(echo $others)); step 1 would close its network door for them"
fi
# A fresh machine has no lists of packages, and is often busy with its own updates at first. "update" does not know the timeout of "install"
for _ in $(seq 60); do said=$(LC_ALL=C apt-get update -q 2>&1 >/dev/null) || true; [[ $said == *"nable to lock"* ]] || break; sleep 5; done
[ -z "$said" ] || printf 'the lists of packages could not be renewed. Going on with what is here:\n%s\n' "$said"
# Never a newer MariaDB here: that would restart the game too, with everybody in it. So would a restart without need
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-upgrade -o DPkg::Lock::Timeout=300 mariadb-server python3 python3-argon2 python3-pymysql curl >/dev/null
printf '# Ardora: only programs on this machine, through a file, never through the network.\n[mariadbd]\nskip-networking\n' >/etc/mysql/mariadb.conf.d/90-ardora.cnf
install -d /etc/systemd/system/mariadb.service.d # the last one to be ended if memory runs out
printf '[Service]\nOOMScoreAdjust=-800\n' >/etc/systemd/system/mariadb.service.d/90-ardora.conf
systemctl daemon-reload; systemctl enable -q mariadb
[ "$(mariadb -N -e 'SELECT @@skip_networking' 2>/dev/null)" = 1 ] || systemctl restart mariadb
[ "$(mariadb -N -e 'SELECT @@skip_networking')" = 1 ] || stop "the database still listens on the network"
# For a database that was not started again just now. Most containers may not lower this number
choom -n -800 -p "$(systemctl show -P MainPID mariadb)" >/dev/null 2>&1 || systemd-detect-virt -cq || stop "the database did not take its place in the order for the memory"

# 2 GB on the disk for short peaks, used only when needed. Never by the game, the API and the accounts: their services say so.
echo 'vm.swappiness = 10' >/etc/sysctl.d/90-ardora.conf
if systemd-detect-virt -cq; then echo "no swap file: this is a container, only the machine around it can have one"
else
  sysctl -q -p /etc/sysctl.d/90-ardora.conf
  if [ "$(swap)" != 0 ]; then echo "no new swap file: this machine has $(swap) MB of swap"
  elif { [ -e $swapfile ] || { (umask 077; dd if=/dev/zero of=$swapfile.part bs=1M count=2048 status=none) && mkswap $swapfile.part >/dev/null && mv $swapfile.part $swapfile; }; } && swapon $swapfile; then echo "swap file: 2 GB"
  else rm -f $swapfile $swapfile.part; echo "NO SWAP FILE: this disk cannot hold one (the reason is in the line above). The game runs without it"; fi
  [ ! -e $swapfile ] || grep -qE "^$swapfile\s" /etc/fstab || echo "$swapfile none swap sw 0 0" >>/etc/fstab # after a reboot too
fi

say "2/6 Users without a login and without rights"
id tibia >/dev/null 2>&1 || useradd --system --home-dir /srv/tibia --shell /usr/sbin/nologin tibia
for user in ardora_api ardora_signup; do id $user >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin $user; done
install -d -m 755 /srv/ardora /srv/ardora/releases /srv/ardora/map /etc/ardora
install -d -o tibia -g ardora_api -m 750 /var/lib/ardora; install -d -o tibia -g ardora_api -m 2750 /var/lib/ardora/events
install -d -o tibia -g tibia -m 750 /var/lib/ardora/logs /var/lib/ardora/cache
install -d -m 700 /var/backups/ardora

say "3/6 Settings: /etc/ardora/server.lua (this server), pace.lua (how fast the game is) and signup.conf (new accounts on the website: off)"
[ -e /etc/ardora/server.lua ] || install -m 644 "$here/ardora/live/server.lua" /etc/ardora/server.lua
[ -e /etc/ardora/pace.lua ] || install -m 644 "$here/ardora/pace.lua" /etc/ardora/pace.lua
[ -e /etc/ardora/signup.conf ] || install -m 644 "$here/ardora/live/signup.conf" /etc/ardora/signup.conf

say "4/6 Program, data and map"
bash "$here/ardora/live/ardora" unpack "$here"
version=$(cut -d' ' -f1 "$here/version.txt")
[ -e /srv/ardora/current ] || ln -s "releases/$version" /srv/ardora/current
ln -sfn /srv/ardora/current/ardora/live/ardora /usr/local/sbin/ardora
printf '#!/bin/sh\n# shown at every login; silent if all is well\n/usr/local/sbin/ardora problems\n' >/etc/update-motd.d/98-ardora; chmod 755 /etc/update-motd.d/98-ardora

say "5/6 Empty database, without Canary's default administrator"
mariadb <"$here/ardora/live/database.sql"
has() { mariadb -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='ardora' AND table_name LIKE '$1'"; }
# The table ardora_filling is there only while the database is being filled. It is part of the database: a restored or moved world has none.
half=$(has ardora_filling)
if [ "$half" != 0 ]; then
  # Every player has an account: with any but Canary's own, nothing is deleted. Asked again when nobody can add one any more
  for _ in 1 2; do
    people=0; [ "$(has accounts)" = 0 ] || people=$(mariadb -N ardora -e "SELECT COUNT(*) FROM accounts WHERE NOT (id = 1 AND name = 'god')")
    [ "$people" = 0 ] || stop "the database was not filled to its end, but $people accounts are in it. Nothing was deleted. Have it looked at, or put a backup back: sudo ardora backups"
    systemctl stop ardora ardora-signup 2>/dev/null || true
  done
  echo "an earlier run was cut off here: filling it again from the start"; mariadb -e "DROP DATABASE ardora"; mariadb <"$here/ardora/live/database.sql"
fi
if [ "$(has %)" = 0 ]; then
  { echo "CREATE TABLE ardora_filling (id INT);" && cat "$here/schema.sql" "$here/ardora/sql/remove-default-accounts.sql" && echo "DROP TABLE ardora_filling;"; } | mariadb ardora || stop "the database could not be filled. Running this again starts it from the beginning"
fi

say "6/6 Start, now and after every reboot"
install -m 644 "$here"/ardora/live/*.service "$here"/ardora/live/*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable -q ardora ardora-api ardora-signup ardora-backup.timer
systemctl start ardora ardora-api ardora-backup.timer
/usr/local/sbin/ardora wait
systemctl start ardora-signup
/usr/local/sbin/ardora backup first # only if there is none yet
/usr/local/sbin/ardora status
