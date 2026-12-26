#!/bin/bash
# The copy of the backup on another computer, with a stand-in for ssh, in a container that is gone afterwards.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
docker run --rm -i --network none --cap-drop=ALL --user 1000:1000 --memory=128m --tmpfs /home:mode=1777,exec -v "$repo:/repo:ro" ubuntu:24.04 bash -s <<'I'
set -euo pipefail
export HOME=/home/me PATH=/home/me/bin:$PATH; mkdir -p ~/Desktop ~/bin; cd ~
printf '#!/bin/sh\necho "$*" >~/asked\n[ -e "$HOME/source" ] || { echo "ssh: no route to host" >&2; exit 255; }\ncat ~/source; exit $(cat ~/code 2>/dev/null || echo 0)\n' >bin/ssh; chmod +x bin/ssh
body() { printf 'CREATE TABLE `%s` (\n' accounts players; seq "$1" 20000; echo "-- Dump completed on 2026-12-26"; }
body 1 | gzip >one; body 2 | gzip >two; note=Desktop/ARDORA-BACKUP-FAILED.txt; copy=ArdoraBackups/ardora-$(date +%F).sql.gz
fail() { echo "FAILED: $*" >&2; exit 1; }
good() { sh /repo/ardora/live/copy-backup.sh me@server >/dev/null || fail "$1: no copy"; cmp -s source "$copy" || fail "$1: another file"; [ ! -e $note ] || fail "$1: the note is still there"; }
bad() { ! sh /repo/ardora/live/copy-backup.sh me@server >/dev/null 2>&1 || fail "$1: called good"; cmp -s one "$copy" || fail "$1: the good copy is gone"; grep -q "$2" $note || fail "$1: no note"; }
cp one source; good "first copy"
rm source; bad "no connection" "no route to host"
head -c 20000 one >source; bad "cut off" "damaged"
{ head -c -4 two; printf 'xxxx'; } >source; bad "damaged at the very end" "damaged"
seq 100 | gzip >source; bad "a dump without its end" "not a whole backup"
echo "-- Dump completed on 2026-12-26" | gzip >source; bad "a dump with nothing in it" "not a whole backup"
cp two source; echo 1 >code; bad "the server says no" "No good backup"; rm code
chmod 500 ArdoraBackups; bad "a folder that cannot be written" "cannot write"; chmod 700 ArdoraBackups
cp one source; good "it works again"; [ -z "$(ls -A ArdoraBackups | grep '^\.new' || true)" ] || fail "half files are left"
[ "$(stat -c %a ArdoraBackups)$(stat -c %a "$copy")" = 700600 ] || fail "others can read the copy"
sh /repo/ardora/live/copy-backup.sh copy@server ~/other -p 2222 >/dev/null; grep -q -- '-p 2222 copy@server' asked || fail "ssh options"
rm asked $note 2>/dev/null || true; ! ARDORA_COPY_FREE_MB=99999999 sh /repo/ardora/live/copy-backup.sh me@server >/dev/null 2>&1 || fail "no space left: called good"
[ ! -e asked ] || fail "it asked the server although it had no space: the server would think that the backup is safe"; grep -q "less than" $note || fail "no space left: no note"
echo "copy of the backup: ok"
I
