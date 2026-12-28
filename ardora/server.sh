#!/bin/bash
# Everything for Ardora's Canary server. Canary only ever runs in containers.
# Data, passwords, backups and the map live outside the repository, in $ARDORA_HOME.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export ARDORA_HOME=${ARDORA_HOME:-$(dirname "$repo")/ardora-server}
private=$ARDORA_HOME/private.env
export ARDORA_PASSWORD_COMMAND="bash '$repo/ardora/server.sh' store-password" # only used if Python here has no argon2
usage() {
  cat <<'U'
usage: ardora/server.sh <command>
  images             build the three container images
  build              compile the server (long; 2 cores, low priority)
  test [filter]      compile and run the C++ tests, e.g. test '*860*'
  check              quick tests: settings, speed, scripts
  init               make the private password file, the folders and an empty database without default accounts
  new-account <account>                            an account for a person; asks for the password
  new-character <account> "<Name>" <male|female>   a level 1 character in Rookgaard, without a vocation
  new-password <account>                           a new password for an account that is there
  new-bots <list> <output>                         accounts for bots (ardora/scripts/people.py says how)
  accounts           make the test accounts that do not exist yet
  deploy             copy the built server, data, settings and map into $ARDORA_HOME/run
  start|stop|restart|status|logs
  sql                run SQL from standard input
  backup [file]      dump the database
  restore <file>     replace the database with a dump (makes a dump of the current one first)
  move-out <folder>  stops the game and writes everything that "ardora move-in" needs on the new machine
  contents           every table with its rows and a checksum, to compare two machines
U
}
secret() { od -An -N18 -tx1 /dev/urandom | tr -d ' \n'; }
compose() {
  [ -f "$private" ] || { echo "no $private yet: run 'ardora/server.sh init'" >&2; exit 1; }
  grep -q '^API_DB_PASSWORD=' "$private" || echo "API_DB_PASSWORD=$(secret)" >>"$private" # servers from before the API
  docker compose -f "$repo/ardora/docker/compose.yml" --env-file "$private" "$@"
}
sql() { compose exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" exec mariadb --default-character-set=utf8mb4 -uroot "$@" ardora' -- "$@"; }
in_builder() {
  local jobs=${ARDORA_BUILD_JOBS:-2}
  mkdir -p "$ARDORA_HOME/build"
  docker run --rm --name "ardora-build-$$" --cpus="$jobs" --memory=10g --cap-drop=ALL --security-opt no-new-privileges \
    -e JOBS="$jobs" -v "$repo:/src:ro" -v "$ARDORA_HOME/build:/build" ardora-builder:1 \
    nice -n 19 bash /src/ardora/docker/build-inside.sh "$@"
}
# A default administrator would be an open door. Checked at every start.
no_default_accounts() {
  local n; n=$(sql -N <"$repo/ardora/sql/count-default-accounts.sql")
  [ "$n" = 0 ] || { echo "The database still has Canary's default account. Not starting." >&2; exit 1; }
}
# The API's database user can only read, and only some columns. Set again at every start.
api_user() {
  mkdir -p "$ARDORA_HOME"/{events,api}
  sed "s/@PASSWORD@/$(sed -n 's/^API_DB_PASSWORD=//p' "$private")/" "$repo/ardora/sql/api-user.sql" | sql
}
dump() {
  local file=$1; umask 077 # it holds all accounts
  compose exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" exec mariadb-dump --single-transaction --routines --triggers -uroot ardora' | gzip >"$file.part"
  gzip -t "$file.part"; mv "$file.part" "$file"; echo "dump: $file"
}
cmd=${1:-}; shift || true
case $cmd in
  images)
    docker build -t ardora-builder:1 -f "$repo/ardora/docker/Dockerfile.builder" "$repo/ardora/docker"
    docker build -t ardora-runtime:1 -f "$repo/ardora/docker/Dockerfile.runtime" "$repo/ardora/docker"
    docker build -t ardora-api:1 -f "$repo/ardora/docker/Dockerfile.api" "$repo/ardora/docker" ;;
  build) in_builder server ;;
  test) in_builder tests ${1:+--gtest_filter="$1"} ;;
  check) exec bash "$repo/ardora/tests/check.sh" ;;
  init)
    umask 077
    mkdir -p "$ARDORA_HOME"/{run,map,backup,crash,build,events,api}
    [ -f "$private" ] || for k in DB_ROOT_PASSWORD DB_PASSWORD OWNER_PASSWORD CLIENT_PASSWORD BOT_PASSWORD GM_PASSWORD; do
      echo "$k=$(secret)"; done >"$private"
    compose up -d --wait db
    if [ "$(sql -N <<<"SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE()")" = 0 ]; then
      cat "$repo/schema.sql" "$repo/ardora/sql/remove-default-accounts.sql" | sql
    fi
    no_default_accounts; echo "database ready, no default accounts" ;;
  new-account|new-character|new-bots|new-password) python3 -I "$repo/ardora/scripts/people.py" "$cmd" "$@" -- bash "$repo/ardora/server.sh" sql ;;
  accounts)
    (set -a; . "$private"; python3 -I "$repo/ardora/scripts/accounts.py") | sql
    sql <<<"SELECT a.name account, GROUP_CONCAT(CONCAT(p.name,' (',p.level,')') SEPARATOR ', ') characters FROM accounts a JOIN players p ON p.account_id=a.id GROUP BY a.id" ;;
  store-password) # from the input, never as an argument; and Docker keeps no log of the answer
    exec docker run --rm -i --pull=never --network none --log-driver none --cap-drop=ALL --memory=128m \
      -v "$repo/ardora/scripts/password.py:/password.py:ro" "${ARDORA_API_IMAGE:-ardora-api:1}" python3 -I /password.py ;;
  deploy)
    bash "$repo/ardora/scripts/deploy.sh" ;;
  start) compose up -d --wait db; no_default_accounts; api_user; compose up -d ;;
  restart) no_default_accounts; api_user; compose up -d; compose restart server ;;
  stop) compose stop ;;
  status) compose ps -a; compose logs --no-log-prefix --tail 5 server ;;
  logs) compose logs --no-log-prefix "$@" server ;;
  sql) sql "$@" ;;
  move-out)
    folder=$(realpath -m -- "${1:?folder}"); umask 077; mkdir -p "$folder"; [ -z "$(ls -A "$folder")" ] || { echo "$folder is not empty" >&2; exit 1; }
    compose stop -t 300 server; game=$(compose ps -aq server)
    [ -n "$game" ] && [ "$(docker inspect -f '{{.State.ExitCode}}' "$game")" = 0 ] || { echo "The game did not end by itself, so the last minutes may not be saved. Start it (ardora/server.sh start), wait until it is up, and do this again." >&2; exit 1; }
    # Also the last hour: whoever left the game before this was saved then
    ! docker logs --since 1h "$game" 2>&1 | grep -E 'Failed to save|occurred saving' || { echo "The game could not save everything, see the lines above. Start it (ardora/server.sh start), log in with that character, check it and log out. An hour after that line this works again." >&2; exit 1; }
    compose up -d --wait db; compose up -d api
    dump "$folder/move.sql.gz"; bash "$repo/ardora/scripts/contents.sh" bash "$repo/ardora/server.sh" sql >"$folder/move.txt"
    python3 -I "$repo/ardora/scripts/history.py" save "$ARDORA_HOME/api/api.sqlite" "$ARDORA_HOME/events" "$folder/history.sqlite"
    echo "ready: $folder. The game is stopped, so nothing changes any more. To play here again: ardora/server.sh start" ;;
  contents) bash "$repo/ardora/scripts/contents.sh" bash "$repo/ardora/server.sh" sql ;;
  backup) dump "$(realpath -m -- "${1:-$ARDORA_HOME/backup/manual-$(date -u +%Y%m%dT%H%M%SZ).sql.gz}")" ;;
  restore)
    file=$(realpath -e -- "${1:?which dump?}"); gzip -t "$file"
    compose up -d --wait db; compose stop server backup
    dump "$ARDORA_HOME/backup/before-restore-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
    sql <<<'DROP DATABASE ardora; CREATE DATABASE ardora CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;'
    gunzip -c "$file" | sql
    no_default_accounts; echo "restored $file; now run: ardora/server.sh start" ;;
  *) usage; exit 2 ;;
esac
