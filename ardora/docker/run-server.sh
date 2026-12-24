#!/bin/bash
# Runs in the server container. Keeps the server under gdb, so every crash leaves a full report in /crash.
# Ends with the server's own exit code, or 139 after a crash.
set -u
log=/tmp/gdb.log
gdb -q -batch -x /ardora/crash.gdb --args /canary/canary > >(tee "$log") 2>&1 &
gdb=$!
stop() { pkill -TERM -x canary; }
trap stop TERM INT
while kill -0 "$gdb" 2>/dev/null; do wait "$gdb"; code=$?; done
sleep 0.2
if grep -q 'ARDORA CRASH REPORT' "$log"; then
  report=/crash/crash-$(date -u +%Y%m%dT%H%M%SZ).txt
  { sha256sum /canary/canary; cat /canary/version.txt 2>/dev/null; tail -n 200000 "$log"; } > "$report"
  echo "The server crashed. Report: $report"
  exit 139
fi
exit "$code"
