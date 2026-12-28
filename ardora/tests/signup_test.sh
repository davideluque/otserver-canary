#!/bin/bash
# The account service against a real database that is thrown away afterwards.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
image=$(grep -om1 'mariadb@sha256:[0-9a-f]*' "$repo/ardora/docker/compose.yml") name=ardora-signuptest-$$
trap 'docker rm -f "$name" >/dev/null 2>&1' EXIT
docker run -d --rm --name "$name" --network none --cpus=1 --memory=1g --tmpfs /var/lib/mysql \
  -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=1 -e MARIADB_DATABASE=ardora "$image" >/dev/null
sql() { docker exec -i "$name" mariadb -N -uroot ardora; }
for _ in $(seq 60); do docker exec "$name" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1 && break; sleep 0.5; done
cat "$repo/schema.sql" "$repo/ardora/sql/remove-default-accounts.sql" | sql
# twice: it runs at every start of the service
for _ in 1 2; do sed "s/@PASSWORD@/test/g" "$repo/ardora/sql/signup-user.sql" | sql; done
# somebody who was there before, made with the command for people
export ARDORA_PASSWORD_COMMAND="bash '$repo/ardora/server.sh' store-password"
people() { python3 -I "$repo/ardora/scripts/people.py" "$@" -- docker exec -i "$name" mariadb -uroot ardora; }
people new-account oldfriend <<<"long-enough-1" >/dev/null; people new-character oldfriend "Old Friend" male >/dev/null
docker run --rm --network "container:$name" --cap-drop=ALL --memory=256m -v "$repo:/repo:ro" "${ARDORA_API_IMAGE:-ardora-api:1}" python3 -I /repo/ardora/tests/signup_test.py "$@"
