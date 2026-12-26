#!/bin/sh
# For your own computer (Mac or Linux): fetches the server's newest backup. sh copy-backup.sh <user@server> [folder]
# If there is no fresh and complete one, a file on the desktop says so, until it works again.
server=${1:?user@server} folder=${2:-$HOME/ArdoraBackups} note=$HOME/Desktop/ARDORA-BACKUP-FAILED.txt
[ -d "$HOME/Desktop" ] || note=$HOME/ARDORA-BACKUP-FAILED.txt
mkdir -p "$folder" && chmod 700 "$folder" && cd "$folder" || exit 1
if ssh "$server" sudo ardora newest-backup >new.part 2>why.txt && gunzip -c new.part 2>>why.txt | tail -n 1 | grep -q '^-- Dump completed'; then
  mv new.part "ardora-$(date +%F).sql.gz"; rm -f "$note" why.txt; echo "good: $folder/ardora-$(date +%F).sql.gz"
else
  { date; echo "No good backup from $server. On the server: sudo ardora status"; cat why.txt; } >"$note"; rm -f new.part why.txt; cat "$note"; exit 1
fi
