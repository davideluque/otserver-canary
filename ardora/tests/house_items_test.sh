#!/bin/bash
# Do things in houses survive a restart? Uses the built server with the deployed data in a throwaway copy with its own database.
# Takes a few minutes, so it is not part of check.sh. Run: ARDORA_HOME=... ardora/tests/house_items_test.sh
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
source_run=$(realpath -e "${ARDORA_HOME:?}/run")
export ARDORA_HOME; ARDORA_HOME=$(mktemp -d "$(dirname "$source_run")/house-test.XXXXXX")
export ARDORA_PROJECT=ardora-house-test PORT_LOGIN=7771 PORT_1525=7772 PORT_860=7775
server=(bash "$repo/ardora/server.sh")
container=$ARDORA_PROJECT-server-1
compose() { docker compose -f "$repo/ardora/docker/compose.yml" --env-file "$ARDORA_HOME/private.env" "$@"; }
sql() { "${server[@]}" sql -N; }
trap 'compose down -v >/dev/null 2>&1; rm -rf "$ARDORA_HOME"' EXIT
fail() { echo "house items: FAILED: $*" >&2; docker logs --tail 15 "$container" >&2; exit 1; }
wait_online() { # the number of times it has been online so far
  for _ in $(seq 90); do
    [ "$(docker logs "$container" 2>&1 | grep -c 'server online')" -lt "$1" ] || return 0
    sleep 2
  done
  fail "not online"
}

"${server[@]}" init >/dev/null 2>&1
rsync -a "$source_run/" "$ARDORA_HOME/run/"
cp "$(dirname "$source_run")/build/server/bin/canary" "$ARDORA_HOME/run/canary"
"${server[@]}" accounts >/dev/null
compose up -d server >/dev/null 2>&1; wait_online 1; compose stop server >/dev/null 2>&1

# A player owns Alai Flats Flat 01, with a bed (items 694 and 695) and 10 gold (item 3031) in it.
house=2881
sql <<E2
-- An owner who paid the rent and was here today; others lose their house at the start.
UPDATE players SET lastlogin=UNIX_TIMESTAMP();
UPDATE houses SET owner=(SELECT MIN(id) FROM players), paid=UNIX_TIMESTAMP()+86400 WHERE id=$house;
INSERT INTO tile_store (house_id, data) VALUES
  ($house, UNHEX('787E037E0701000000B60200')), ($house, UNHEX('787E047E0701000000B70200')), ($house, UNHEX('797E037E0701000000D70B0F0A00'));
E2
check_items() {
  local found; found=$(sql <<<"SELECT SUM(HEX(data) LIKE '787E037E07%B602%'), SUM(HEX(data) LIKE '787E047E07%B702%'), SUM(HEX(data) LIKE '797E037E07%D70B%') FROM tile_store WHERE house_id=$house")
  [ "$found" = $'1\t1\t1' ] || fail "$1: bed head, bed foot, gold should be 1 1 1, but are $found. Stored: $(sql <<<"SELECT HEX(data) FROM tile_store WHERE house_id=$house" | tr '\n' ' ')"
}
check_items "before"

compose start server >/dev/null 2>&1; wait_online 2
[ "$(docker inspect -f '{{.RestartCount}}' "$container")" = 0 ] || fail "the first start with an owned house gave up"
compose stop server >/dev/null 2>&1
check_items "after a restart"

# A damaged entry before the others: the server refuses to start, and must not replace what is stored.
sql <<E2
CREATE TEMPORARY TABLE kept AS SELECT house_id, data FROM tile_store;
DELETE FROM tile_store;
INSERT INTO tile_store (house_id, data) VALUES ($house, UNHEX('777E037E0701000000'));
INSERT INTO tile_store (house_id, data) SELECT house_id, data FROM kept;
E2
compose start server >/dev/null 2>&1
for _ in $(seq 60); do docker logs "$container" 2>&1 | grep -q 'The server is NOT online' && break; sleep 1; done
docker logs "$container" 2>&1 | grep -q 'The server is NOT online' || fail "the damaged entry did not stop the start"
sleep 3; compose stop server >/dev/null 2>&1
check_items "after a start that failed"
echo "house items: ok"
