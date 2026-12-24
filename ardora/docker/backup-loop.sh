#!/bin/bash
# Runs in the backup container: a dump now and then every 6 hours, kept for 30 days.
set -uo pipefail
while true; do
  file=/backup/auto-$(date -u +%Y%m%dT%H%M%SZ).sql.gz
  if MYSQL_PWD="$MARIADB_PASSWORD" mariadb-dump --single-transaction --routines --triggers -hdb -uardora ardora | gzip > "$file.part"; then
    mv "$file.part" "$file"; echo "backup $file $(stat -c %s "$file") bytes"
  else
    rm -f "$file.part"; echo "BACKUP FAILED $(date -u)" >&2
  fi
  find /backup -name 'auto-*.sql.gz' -mtime +30 -delete
  sleep 6h & wait $!
done
