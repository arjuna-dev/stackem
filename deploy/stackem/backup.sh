#!/bin/sh
set -eu
umask 077
backup_dir=/opt/stackem/backups
mkdir -p "$backup_dir"
tmp=$(mktemp "$backup_dir/.nakama-backup.XXXXXX")
trap 'rm -f "$tmp"' EXIT HUP INT TERM
docker exec stackem-production-postgres-1 pg_dump -U postgres -d nakama -Fc > "$tmp"
docker exec -i stackem-production-postgres-1 pg_restore --list < "$tmp" > /dev/null
mv "$tmp" "$backup_dir/nakama-$(date -u +%Y%m%dT%H%M%SZ).dump"
find "$backup_dir" -maxdepth 1 -type f -name 'nakama-????????T??????Z.dump' -mtime +30 -delete
