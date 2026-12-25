#!/bin/bash
# Puts together the folder the server runs in: Canary's data, our settings, the built server, the map.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
run=${ARDORA_HOME:?}/run built=$ARDORA_HOME/build/server/bin/canary
map=$ARDORA_HOME/map/otservbr.otbm map_sha=a80de1dda6a9aca3956a9d5b7fb2e0caebb451570d26853fc21beb40d5f31da2
[ -x "$built" ] || { echo "no built server: run 'ardora/server.sh build'" >&2; exit 1; }
[ -f "$map" ] || { echo "no map: put otservbr.otbm from Canary's release v3.6.1 into $ARDORA_HOME/map" >&2; exit 1; }
echo "$map_sha  $map" | sha256sum -c --quiet
mkdir -p "$run"
rsync -a --delete "$repo/data/" "$run/data/"
rsync -a --delete --exclude world/otservbr.otbm "$repo/data-otservbr-global/" "$run/data-otservbr-global/"
rsync -a "$map" "$run/data-otservbr-global/world/"
cp "$repo/config.lua.dist" "$repo/key.pem" "$repo/schema.sql" "$run/"
cp "$repo/ardora/config.lua" "$run/config.lua"
cp "$repo/ardora/stages.lua" "$run/data/stages.lua"
cp "$repo/ardora/pace.lua" "$run/pace.lua"
cp "$built" "$run/canary.new" && mv "$run/canary.new" "$run/canary" # a running server keeps its old file
git -C "$repo" log -1 --format='%H %cs %s' >"$run/version.txt"
echo "deployed $(cut -c1-60 "$run/version.txt")"
