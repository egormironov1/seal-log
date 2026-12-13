#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p backups evidence/pw7-8

sudo docker stop seal-log-pw78 >/dev/null
trap 'sudo docker start seal-log-pw78 >/dev/null' EXIT

snapshot_epoch=$(date +%s)
snapshot_utc=$(date -u -d "@$snapshot_epoch" +%FT%TZ)
backup="seal-log-${snapshot_epoch}.tar.gz"

sudo docker run --rm --user 0:0 \
  -v seal-log-pw78-data:/data:ro \
  -v "$PWD/backups:/backup" \
  seal-log:lab \
  tar -czf "/backup/$backup" -C /data .

printf '%s\n' "$snapshot_epoch" > evidence/pw7-8/snapshot_epoch.txt
printf '%s\n' "backups/$backup" > evidence/pw7-8/backup-file.txt
printf 'Snapshot UTC: %s\nBackup: backups/%s\n' "$snapshot_utc" "$backup"
sha256sum "backups/$backup"

sudo docker start seal-log-pw78 >/dev/null
trap - EXIT
echo "Backup complete. Application restarted."
