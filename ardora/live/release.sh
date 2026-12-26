#!/bin/bash
# Makes the package for the real server from the built server and this repository: release.sh <version> <output folder>
# It holds no password, no map and no player data. The map is downloaded from Canary's own release when it is installed.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd) version=${1:?version, such as 2026.12.25-1} out=$(realpath -m -- "${2:?output folder}")
built=${ARDORA_HOME:-$(dirname "$repo")/ardora-server}/build/server/bin/canary
[[ $version =~ ^[0-9]{4}\.[0-9]{2}\.[0-9]{2}-[0-9]+$ ]] || { echo "a version looks like 2026.12.25-1" >&2; exit 1; }
[ -z "$(git -C "$repo" status --porcelain)" ] || { echo "commit your changes first" >&2; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
top=$work/ardora-$version; mkdir -p "$top" "$out"
# only what is in git: no logs, no caches, no local files
git -C "$repo" archive HEAD data data-otservbr-global config.lua.dist key.pem schema.sql ardora docs/ardora | tar -x -C "$top"
cp "$repo/ardora/config.lua" "$top/config.lua"; cp "$repo/ardora/stages.lua" "$top/data/stages.lua"
install -m 755 "$built" "$top/canary"; strip --strip-debug "$top/canary" 2>/dev/null || true
echo "$version $(git -C "$repo" log -1 --format='%H %cs')" >"$top/version.txt"
rm -rf "$top/data/logs"; ln -s /var/lib/ardora/logs "$top/data/logs"; ln -s /var/lib/ardora/cache "$top/cache" # the only things the server writes in its folder
file=ardora-$version-$(bash "$repo/ardora/live/built-for.sh" "$built").tar.gz # one package for each processor type: aarch64 (ARM) and x86_64
tar -C "$work" --owner=0 --group=0 --sort=name -czf "$out/$file" "ardora-$version"
(cd "$out" && sha256sum "$file")
