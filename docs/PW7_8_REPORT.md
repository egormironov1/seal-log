# Practical Works 7–8: SaaS Data Backup and Recovery

Mironov Egor, N4250c, 13 December 2026.

## Storage and backup

Seal Log ran locally in Docker with fictional test data.
SQLite stored all application data in `/data/seal-log.db`.
No separate file store was needed.

I created Cabinet 1 to Cabinet 5 through the API and saved their complete
contents in `evidence/pw7-8/before-backup.json`.
The backup script stopped the application and archived the data volume
to `backups/`, outside the working store.

The snapshot timestamp was 18:10:57 UTC.
After the backup, I created Cabinet 6 and Cabinet 7.

## Failure and recovery

The simulated failure started at 18:13:46 UTC.
I switched the application to a new empty volume and verified that its
previous records were unavailable.

I restored the archive into another newly created volume.
The five original objects returned. Comparing the complete API responses
with `cmp` confirmed that their contents matched the pre-backup data.
Cabinet 6 and Cabinet 7 were absent.

I then created Cabinet Recovered and read it back successfully.
Its ID was 6 because SQLite could reuse that ID after restoration.
The absence of the old Cabinet 6 was checked before this insertion.

## Timing and objectives

Reading and writing were verified at 18:15:50 UTC.

Recovery time: 18:15:50 minus 18:13:46 = 124 seconds.
Potential data loss window: 18:13:46 minus 18:10:57 = 169 seconds.
The actual loss was two objects created after the snapshot.

I propose an RTO of 10 minutes for manual recovery of this small prototype.
The measured 124 seconds met the 600-second target.

I propose an RPO of 15 minutes.
The measured 169-second loss window met the 900-second target.

The original failure timestamp was retained after startup troubleshooting.
The recovery time includes troubleshooting and verification pauses.

## Conclusion

Exactly five objects were recovered because the backup contained only
those five objects. More frequent successful backups reduce potential
data loss. Less frequent backups increase the possible loss window.
The recovered application successfully accepted and retrieved new data.

## Recorded API output

### Seven records before failure

```json
{"id":1,"name":"Cabinet 1","location":"Room 1","seal":"PW78-1"}
{"id":2,"name":"Cabinet 2","location":"Room 2","seal":"PW78-2"}
{"id":3,"name":"Cabinet 3","location":"Room 3","seal":"PW78-3"}
{"id":4,"name":"Cabinet 4","location":"Room 4","seal":"PW78-4"}
{"id":5,"name":"Cabinet 5","location":"Room 5","seal":"PW78-5"}
{"id":6,"name":"Cabinet 6","location":"Room 6","seal":"PW78-6"}
{"id":7,"name":"Cabinet 7","location":"Room 7","seal":"PW78-7"}
```

### Empty store after failure

```json
{
  "objects": []
}

```

### Five records after recovery

```json
{"id":1,"name":"Cabinet 1","location":"Room 1","seal":"PW78-1"}
{"id":2,"name":"Cabinet 2","location":"Room 2","seal":"PW78-2"}
{"id":3,"name":"Cabinet 3","location":"Room 3","seal":"PW78-3"}
{"id":4,"name":"Cabinet 4","location":"Room 4","seal":"PW78-4"}
{"id":5,"name":"Cabinet 5","location":"Room 5","seal":"PW78-5"}
```

### Full content comparison

```text
PASS: complete original and restored responses are identical.
```

### New record read back after recovery

```json
{
  "created_at": "2026-12-13 18:15:50",
  "current_seal": {
    "id": 6,
    "installed_at": "2026-12-13 18:15:50",
    "number": "PW78-R"
  },
  "id": 6,
  "location": "Room R",
  "name": "Cabinet Recovered",
  "tenant_id": "B"
}

```

### Measured results

```text
Snapshot UTC: 2026-12-13T18:10:57Z
Failure UTC: 2026-12-13T18:13:46Z
Read/write verified UTC: 2026-12-13T18:15:50Z
Recovery time: 124 seconds
RTO target: 600 seconds. Result: MET
Potential data loss window: 169 seconds
RPO target: 900 seconds. Result: MET
Actually lost: 2 records (Cabinet 6 and Cabinet 7)
Reading and writing: PASS
```
