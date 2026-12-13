#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

api='http://127.0.0.1:8000'
auth='Authorization: Bearer demo-token-b'
ev='evidence/pw7-8'
backup=$(cat "$ev/backup-file.txt")
snapshot_epoch=$(cat "$ev/snapshot_epoch.txt")
test -f "$backup"



get_objects() {
  curl -fsS -H "$auth" "$api/objects" | jq -S .
}

start_app() {
  sudo docker run -d --name seal-log-pw78 \
    -p 127.0.0.1:8000:8000 \
    -v "$1:/data" seal-log:lab >/dev/null

  curl -fsS --retry 20 --retry-all-errors --retry-connrefused --retry-delay 1 \
    "$api/health" >/dev/null
}

if [ ! -f "$ev/failure_epoch.txt" ]; then
get_objects > "$ev/current-seven.json"
cmp "$ev/seven-before-failure.json" "$ev/current-seven.json"
sudo -v

failure_epoch=$(date +%s)
printf '%s\n' "$failure_epoch" > "$ev/failure_epoch.txt"
echo "Failure UTC: $(date -u -d "@$failure_epoch" +%FT%TZ)"

empty_volume="seal-log-pw78-empty-$failure_epoch"
restored_volume="seal-log-pw78-restored-$failure_epoch"

sudo docker stop seal-log-pw78 >/dev/null
sudo docker rm seal-log-pw78 >/dev/null

sudo docker volume create "$empty_volume" >/dev/null
sudo docker run --rm -v "$empty_volume:/data" \
  seal-log:lab flask --app app init-db >/dev/null

start_app "$empty_volume"
else

failure_epoch=$(cat "$ev/failure_epoch.txt")
empty_volume="seal-log-pw78-empty-$failure_epoch"
restored_volume="seal-log-pw78-restored-$failure_epoch"

sudo -v
current_volume=$(sudo docker inspect seal-log-pw78 --format '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Name}}{{end}}{{end}}')

if [ "$current_volume" != "$empty_volume" ]; then
  echo "Unexpected data volume. Stopped."
  exit 1
fi

sudo docker start seal-log-pw78 >/dev/null
curl -fsS --retry 20 --retry-all-errors --retry-delay 1   "$api/health" >/dev/null

echo "Continuing with the original failure timestamp."
fi

get_objects > "$ev/empty-after-failure.json"
jq -e '.objects == []' "$ev/empty-after-failure.json" >/dev/null

echo "New empty volume: $empty_volume"
echo "Previous records are unavailable:"
cat "$ev/empty-after-failure.json"

read -r -p "Press Enter to continue: "

sudo docker stop seal-log-pw78 >/dev/null
sudo docker rm seal-log-pw78 >/dev/null

sudo docker volume create "$restored_volume" >/dev/null

sudo docker run --rm --user 0:0 \
  -v "$restored_volume:/data" \
  -v "$PWD/backups:/backup:ro" \
  seal-log:lab \
  tar --numeric-owner -xzf "/backup/$(basename "$backup")" -C /data

start_app "$restored_volume"
get_objects > "$ev/restored-five.json"

cmp "$ev/before-backup.json" "$ev/restored-five.json"
echo
echo "Restored volume: $restored_volume"
echo "MATCH: all original records and their fields are identical."

jq -r '"Total restored records: \(.objects | length)"' \
  "$ev/restored-five.json"

jq -c '.objects[] | {id,name,location,seal:.current_seal.number}' \
  "$ev/restored-five.json"

jq -n \
  --slurpfile seven "$ev/seven-before-failure.json" \
  --slurpfile five "$ev/restored-five.json" \
  '$seven[0].objects - $five[0].objects' > "$ev/lost-records.json"

jq -e \
  '(length == 2) and (map(.name) == ["Cabinet 6","Cabinet 7"])' \
  "$ev/lost-records.json" >/dev/null

echo "Cabinet 6 and Cabinet 7 are absent."
read -r -p "Press Enter to continue: "

curl -fsS "$api/objects" \
  -H "$auth" \
  -H 'Content-Type: application/json' \
  -d '{"name":"Cabinet Recovered","location":"Room R","seal_number":"PW78-R"}' \
  | jq -S . > "$ev/new-record-created.json"

new_id=$(jq -er '.id' "$ev/new-record-created.json")

curl -fsS -H "$auth" "$api/objects/$new_id" \
  | jq -S . > "$ev/new-record-readback.json"

cmp "$ev/new-record-created.json" "$ev/new-record-readback.json"

verified_epoch=$(date +%s)
printf '%s\n' "$verified_epoch" > "$ev/verified_epoch.txt"

recovery_seconds=$((verified_epoch - failure_epoch))
loss_window=$((failure_epoch - snapshot_epoch))

rto_result=NOT_MET
rpo_result=NOT_MET
if (( recovery_seconds <= 600 )); then rto_result=MET; fi
if (( loss_window >= 0 && loss_window <= 900 )); then rpo_result=MET; fi

echo
echo "New record successfully created and read back:"
jq -c '{id,name,location,seal:.current_seal.number}' \
  "$ev/new-record-readback.json"

{
  echo "Snapshot UTC: $(date -u -d "@$snapshot_epoch" +%FT%TZ)"
  echo "Failure UTC: $(date -u -d "@$failure_epoch" +%FT%TZ)"
  echo "Read/write verified UTC: $(date -u -d "@$verified_epoch" +%FT%TZ)"
  echo "Recovery time: $recovery_seconds seconds"
  echo "RTO target: 600 seconds. Result: $rto_result"
  echo "Potential data loss window: $loss_window seconds"
  echo "RPO target: 900 seconds. Result: $rpo_result"
  echo "Actually lost: 2 records (Cabinet 6 and Cabinet 7)"
  echo "Reading and writing: PASS"
} | tee "$ev/recovery-summary.txt"

echo "Experiment completed."
