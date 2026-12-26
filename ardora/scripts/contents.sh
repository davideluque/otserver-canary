#!/bin/bash
# What is in the database: for every table its name, rows and checksum. The same list on two machines means the same data.
# contents.sh <program that runs SQL from its input, for the ardora database>
set -euo pipefail
tables=$("$@" -N <<<"SELECT table_name FROM information_schema.tables WHERE table_schema=DATABASE() AND table_type='BASE TABLE' ORDER BY table_name")
[ -n "$tables" ] || { echo "the database is empty" >&2; exit 1; }
sums=$("$@" -N <<<"CHECKSUM TABLE $(paste -sd, <<<"$tables")")
rows=$("$@" -N <<<"$(sed "s/.*/SELECT COUNT(*) FROM \`&\`;/" <<<"$tables")")
paste <(echo "$tables") <(echo "$rows") <(cut -f2 <<<"$sums") | column -t
