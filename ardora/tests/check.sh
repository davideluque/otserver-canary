#!/bin/bash
# Quick tests, under a minute. The C++ tests are 'ardora/server.sh test'.
set -euo pipefail
cd "$(dirname "$0")/../.."
# Only our own workflows: Canary's publish packages, change pull requests and answer issues by themselves
tracked=$(git ls-files .github/workflows && git ls-tree -r --name-only HEAD .github/workflows) # also what is committed already
foreign=$(sort -u <<<"$tracked" | sed '/^$/d;/\/ardora-/d')
[ -z "$foreign" ] || { echo "not ours, remove them (docs/ardora/server.md, Taking an update from Canary):"; echo "$foreign"; exit 1; }
for f in ardora/server.sh ardora/*/*.sh; do bash -n "$f"; done
docker run --rm --network none --cap-drop=ALL --memory=256m -v "$PWD:/repo:ro" -w /repo ardora-runtime:1 sh -c 'luajit ardora/tests/settings_test.lua && for t in tests/lua/test_ardora_*.lua; do [ ! -e "$t" ] || luajit "$t" || exit 1; done' &
settings=$!
bash ardora/tests/database_test.sh &
database=$!
bash ardora/tests/signup_test.sh >/dev/null 2>&1 &
signup=$!
bash ardora/tests/copy_backup_test.sh &
copy=$!
bash ardora/tests/backup_test.sh &
backup=$!
python3 -I ardora/tests/messages.py check docs/ardora/messages
python3 -I ardora/api/examples.py --check
python3 -I ardora/tests/api_test.py 2>&1 | tail -1
python3 -I ardora/tests/history_test.py 2>&1 | tail -1
python3 -I ardora/tests/password_test.py 2>&1 | tail -1
wait $settings; wait $database; wait $copy; wait $backup
wait $signup || { echo "accounts on the website: FAILED, see bash ardora/tests/signup_test.sh"; exit 1; }
echo "all quick tests passed"
