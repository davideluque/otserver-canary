#!/bin/sh
# For another computer (Linux or Mac): fetches the server's newest backup. sh copy-backup.sh <user@server> [folder] [ssh options]
# One file for each day, and none is ever deleted: they are small. A copy replaces nothing unless it is whole. If there is no good one, a file says so until it works again.
server=${1:?user@server} folder=${2:-$HOME/ArdoraBackups}
[ $# -lt 2 ] && shift || shift 2
name=ARDORA-BACKUP-FAILED.txt new='' why=''
failed() {
  text="$(date)
No good backup from $server: $1
On the server: sudo ardora status"
  for place in "$HOME/Desktop" "$HOME" /tmp; do [ -d "$place" ] && echo "$text" 2>/dev/null >"$place/$name" && break; done
  echo "$text" >&2; [ -z "$new" ] || rm -f "$new"; exit 1
}
(umask 077; mkdir -p "$folder") && new=$(mktemp "$folder/.new.XXXXXX") || failed "cannot write in $folder"
free=$(df -Pk "$folder" | awk 'NR==2 {print int($4 / 1024)}') least=${ARDORA_COPY_FREE_MB:-500}
# Before asking the server: it takes a fetched backup for a safe one
[ "$free" -ge "$least" ] || failed "less than $least MB free in $folder"
why=$(ssh -o BatchMode=yes -o ConnectTimeout=30 "$@" "$server" sudo ardora newest-backup 2>&1 >"$new") || failed "$why"
gzip -t "$new" 2>/dev/null || failed "the file is damaged or cut off"
[ "$(gunzip -c "$new" | grep -aoE '^(CREATE TABLE `(accounts|players)`|-- Dump completed)' | cut -d' ' -f3 | xargs)" = '`accounts` `players` completed' ] || failed "the file is not a whole backup"
good=$folder/ardora-$(date +%F).sql.gz
mv "$new" "$good" || failed "cannot write $good"
rm -f "$HOME/Desktop/$name" "$HOME/$name" "/tmp/$name" 2>/dev/null; echo "good: $good"
