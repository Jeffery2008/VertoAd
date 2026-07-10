# Backup And Restore Runbook

VertoAD backups are asynchronous operations executed through protected Cron API
jobs. A backup contains a full MySQL dump, versioned business configuration, and
copies of critical creative, confirmed withdrawal-proof, and completed Parquet
archive objects. Restore is intentionally limited to staging.

## Safety Invariants

- Use a dedicated backup endpoint or bucket. It must not be the primary asset
  bucket; staging and production must also use separate backup buckets.
- `BACKUP_S3_ENDPOINT` must use HTTPS outside local/testing. Public MinIO over
  plaintext HTTP is not acceptable because a backup contains the full database.
- Keep `BACKUP_RESTORE_ALLOWED_ENVIRONMENTS=staging` in both staging and
  production configuration. Production restore requests fail closed.
- Run restore only during a staging maintenance window after stopping traffic
  and pausing all non-restore Cron calls. Restore replaces the staging database.
- Never edit `operation_backup_jobs` to force a status. Queue a new operation
  and retain failed rows as audit evidence.

## Required Configuration

```text
BACKUP_BASE_OBJECT_KEY=backups
BACKUP_TEMP_DIR=C:\vertoad\backup-tmp
BACKUP_MYSQL_DUMP_BINARY=C:\tools\mysql\bin\mysqldump.exe
BACKUP_MYSQL_RESTORE_BINARY=C:\tools\mysql\bin\mysql.exe
BACKUP_COMMAND_TIMEOUT_SECONDS=900
BACKUP_RESTORE_ALLOWED_ENVIRONMENTS=staging
BACKUP_S3_ENDPOINT=https://backup-minio.example.com
BACKUP_S3_REGION=us-east-1
BACKUP_S3_BUCKET=vertoad-backups-staging
BACKUP_S3_ACCESS_KEY_ID=<secret>
BACKUP_S3_SECRET_ACCESS_KEY=<secret>
BACKUP_S3_PATH_STYLE_ENDPOINT=true
BACKUP_S3_SERVER_SIDE_ENCRYPTION=AES256
```

The Apache/PHP identity needs read/write/delete access to `BACKUP_TEMP_DIR`.
The MySQL account needs enough privileges for `mysqldump --single-transaction
--routines --triggers --events` and for restoring the dump into the isolated
staging database. Passwords are passed to child processes only through
`MYSQL_PWD`; they are never placed in command arguments.

## Create And Verify A Backup

1. Queue a backup with an authenticated platform token carrying
   `ops.backup.create.platform`:

```powershell
$apiHeaders = @{
  Authorization = "Bearer $env:VERTOAD_OPERATOR_TOKEN"
  "Content-Type" = "application/json"
}
$backup = Invoke-RestMethod -Method Post -Headers $apiHeaders `
  "https://staging-api.example.com/api/v1/operations/backups"
```

2. Trigger the protected worker from an allowed scheduler IP:

```powershell
$cronHeaders = @{ "X-Cron-Token" = $env:CRON_API_TOKEN }
Invoke-RestMethod -Method Get -Headers $cronHeaders `
  "https://staging-api.example.com/api/v1/cron/jobs/backup-create/run"
```

3. Fetch `/api/v1/operations/backups/{job_id}` and require:
   `status=completed`, a 64-character `manifest_sha256`, a 64-character
   `mysql_sha256`, non-zero `byte_count`, and no `error_message`.
4. Confirm the backup provider reports `AES256` server-side encryption for the
   MySQL dump, configuration snapshot, manifest, and copied critical objects.
5. Monitor `/api/v1/operations/summary`; the durable backup job, not static
   configuration, drives `backup_status`.

Schedule `backup-create` after the data-ingestion and archive jobs. Calling it
when no job is queued is idempotent and returns an idle result.

## Staging Restore Drill

1. Put staging in maintenance mode, stop traffic, and pause every Cron call
   except `backup-restore`.
2. Verify the selected source backup is completed and its object-storage
   retention policy has not expired.
3. Queue restore. `confirmation` must exactly equal the source backup ID and
   `reason` must explain the drill:

```powershell
$backupId = $backup.data.job_id
$body = @{
  confirmation = $backupId
  reason = "Scheduled staging recovery drill"
} | ConvertTo-Json
Invoke-RestMethod -Method Post -Headers $apiHeaders -Body $body `
  "https://staging-api.example.com/api/v1/operations/backups/$backupId/restore"
```

4. Trigger `/api/v1/cron/jobs/backup-restore/run` once.
5. Require the restore job and source backup to remain `completed`. Verify the
   evidence object uses schema `vertoad-restore-evidence-v1`, references the
   source `backup_id`, carries the trusted `manifest_sha256`, and reports the
   expected object count.
6. Run application health, database integrity, object fetch, login, and core
   billing smoke checks before re-enabling staging traffic and Cron schedules.

Before changing MySQL or objects, the executor validates the database-trusted
manifest hash, manifest schema and identity, MySQL/config sizes and hashes, and
every copied object's size and SHA-256. It verifies restored object hashes again
after copying. Same-size manifest or object tampering fails the restore.

## Rehearsal Evidence

The isolated MySQL 8 + MinIO rehearsal on 2026-07-10 verified:

- source backup and restore jobs completed through the real database repository;
- MySQL dump/restore used the shell-free process runner;
- creative, confirmed withdrawal-proof, and Parquet objects were inventoried;
- database `manifest_sha256` matched the stored manifest;
- every manifest object SHA-256 matched stored bytes;
- all backup and evidence objects reported `AES256`;
- a changed database marker and changed primary objects were restored;
- restore evidence matched the source backup and object count;
- same-size copied-object and manifest tampering were rejected.

The rehearsal used an isolated database and temporary MinIO data directory; no
development or production database was modified.
