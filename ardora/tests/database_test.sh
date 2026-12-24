#!/bin/bash
# In a throwaway database: Canary's schema brings a default administrator, our SQL removes it, and the test accounts work.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
image=$(grep -om1 'mariadb@sha256:[0-9a-f]*' "$repo/ardora/docker/compose.yml") name=ardora-dbtest-$$
trap 'docker rm -f "$name" >/dev/null 2>&1' EXIT
docker run -d --rm --name "$name" --network none --cpus=1 --memory=1g --tmpfs /var/lib/mysql \
  -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=1 -e MARIADB_DATABASE=ardora "$image" >/dev/null
sql() { docker exec -i "$name" mariadb -N -uroot ardora; }
for _ in $(seq 60); do docker exec "$name" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1 && break; sleep 0.5; done
expect() { [ "$2" = "$3" ] || { echo "FAILED: $1: expected $2, got $3" >&2; exit 1; }; }
count() { sql <"$repo/ardora/sql/count-default-accounts.sql"; }
sql <"$repo/schema.sql"
[ "$(count)" -gt 0 ] || { echo "FAILED: the check does not see Canary's default account" >&2; exit 1; }
sql <"$repo/ardora/sql/remove-default-accounts.sql"
expect "default accounts left" 0 "$(count)"
expect "accounts in a new database" 0 "$(sql <<<'SELECT COUNT(*) FROM accounts')"
expect "players in a new database" 0 "$(sql <<<'SELECT COUNT(*) FROM players')"
make() { OWNER_PASSWORD=a CLIENT_PASSWORD=b BOT_PASSWORD=c GM_PASSWORD=d python3 -I "$repo/ardora/scripts/accounts.py" | sql; }
make; make # twice: the second run must change nothing
expect "test accounts" 24 "$(sql <<<'SELECT COUNT(*) FROM accounts')"
expect "test characters" 34 "$(sql <<<'SELECT COUNT(*) FROM players')"
expect "administrators" gm "$(sql <<<'SELECT GROUP_CONCAT(name) FROM accounts WHERE type > 1')"
expect "default accounts after that" 0 "$(count)"
echo "database: ok"
