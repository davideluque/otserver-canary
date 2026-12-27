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
[ "$(df --output=avail -k / | tail -1)" -gt 7000000 ] || stop "less than 7 GB free"

say "1/6 Database program and Python"
if command -v mariadb >/dev/null && [ ! -e /etc/ardora/server.lua ]; then
  others=$(mariadb -N -e "SHOW DATABASES" 2>/dev/null | grep -vxE 'mysql|sys|information_schema|performance_schema|ardora|ardora_signup' || true)
  [ -z "$others" ] || stop "MariaDB already holds other databases ($(echo $others)); step 1 would close its network door for them"
fi
DEBIAN_FRONTEND=noninteractive apt-get install -y -q mariadb-server python3 python3-pymysql curl >/dev/null
printf '# Ardora: only programs on this machine, through a file, never through the network.\n[mariadbd]\nskip-networking\n' >/etc/mysql/mariadb.conf.d/90-ardora.cnf
install -d /etc/systemd/system/mariadb.service.d # the last one to be ended if memory runs out
printf '[Service]\nOOMScoreAdjust=-800\n' >/etc/systemd/system/mariadb.service.d/90-ardora.conf
systemctl daemon-reload; systemctl enable -q mariadb; systemctl restart mariadb
[ "$(mariadb -N -e 'SELECT @@skip_networking')" = 1 ] || stop "the database still listens on the network"

# 2 GB on the disk for short peaks, used only when needed. Never by the game: its service says so. A container has no swap of its own.
if [ "$(awk '/^SwapTotal/{print $2}' /proc/meminfo)" = 0 ] && ! systemd-detect-virt -cq; then
  rm -f /swapfile; (umask 077; dd if=/dev/zero of=/swapfile bs=1M count=2048 status=none); mkswap /swapfile >/dev/null; swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >>/etc/fstab
  echo 'vm.swappiness = 10' >/etc/sysctl.d/90-ardora.conf; sysctl -q -p /etc/sysctl.d/90-ardora.conf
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
if [ "$(mariadb -N ardora -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='ardora'")" = 0 ]; then
  cat "$here/schema.sql" "$here/ardora/sql/remove-default-accounts.sql" | mariadb ardora || { mariadb -e "DROP DATABASE ardora"; stop "the database could not be filled"; }
fi

say "6/6 Start, now and after every reboot"
install -m 644 "$here"/ardora/live/*.service "$here"/ardora/live/*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable -q ardora ardora-api ardora-signup ardora-backup.timer
systemctl start ardora ardora-api ardora-backup.timer
/usr/local/sbin/ardora wait
systemctl start ardora-signup
/usr/local/sbin/ardora backup first
/usr/local/sbin/ardora status
