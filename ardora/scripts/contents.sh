#!/bin/bash
# What is in the database: for every table its name, rows and checksum, and its triggers. The same list on two machines means the same data.
# contents.sh <program that runs SQL from its input, for the ardora database>
set -euo pipefail
tables=$("$@" -N <<<"SELECT table_name FROM information_schema.tables WHERE table_schema=DATABASE() AND table_type='BASE TABLE' ORDER BY table_name")
[ -n "$tables" ] || { echo "the database is empty" >&2; exit 1; }
sums=$("$@" -N <<<"CHECKSUM TABLE $(paste -sd, <<<"$tables")")
rows=$("$@" -N <<<"$(sed "s/.*/SELECT '&', COUNT(*) FROM \`&\`;/" <<<"$tables")")
awk -v want="$(wc -l <<<"$tables")" 'NR==FNR { rows[$1] = $2; next }
  { sub(/^.*\./, "", $1); if ($2 !~ /^[0-9]+$/ || !($1 in rows)) bad = 1; printf "%-32s %8s %s\n", $1, rows[$1], $2; n++ }
  END { if (bad || n != want) { print "a table has no checksum: this list is not complete" >"/dev/stderr"; exit 1 } }' <(echo "$rows") <(echo "$sums")
"$@" -N <<<"SELECT CONCAT('trigger:',trigger_name), event_object_table, CRC32(CONCAT_WS('|',action_timing,event_manipulation,action_statement)) FROM information_schema.triggers WHERE trigger_schema=DATABASE() ORDER BY trigger_name"
