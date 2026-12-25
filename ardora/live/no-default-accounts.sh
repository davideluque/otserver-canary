#!/bin/bash
# Refuses a database with Canary's default administrator, whose password everybody knows.
set -euo pipefail
found=$(mariadb -N ardora <"$(dirname "$0")/../sql/count-default-accounts.sql")
[ "$found" = 0 ] || { echo "The database has Canary's default account. Not starting." >&2; exit 1; }
