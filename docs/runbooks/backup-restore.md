# Backup And Restore Runbook

VertoAD backup and restore jobs are asynchronous operations executed through the
protected Cron API. A backup contains a full MySQL dump, the versioned business
configuration snapshot, and critical objects copied from each registered source
storage into an independent backup target. Restore is intentionally limited to
staging.

## Storage Topology

The backup inventory uses these stable logical source IDs:

| Source ID | Physical configuration | Included objects |
| --- | --- | --- |
| `assets` | Primary `S3_*` storage | Rows from `creative_assets` |
| `withdrawal_proofs` | Private `WITHDRAWAL_PROOF_S3_*` storage | Only rows whose status is `verified` |
| `archive` | Primary `S3_*` storage | Partitions from `completed` archive manifests, restored as `application/vnd.apache.parquet` |

`assets` and `archive` currently share the primary S3-compatible client, while
`withdrawal_proofs` uses its private storage client. `BACKUP_S3_*` is the target,
not another source. Outside local/testing, all source credentials and the backup
target credentials are required.

The source and target may use different endpoints or providers. The executor does
not call S3 `CopyObject`: it downloads one source object to a job-scoped file in
`BACKUP_TEMP_DIR`, verifies that file, uploads it to the backup target, and
verifies the target. Restore performs the inverse transfer and writes the object
back to its source storage with its manifest `content_type`.

## Safety Invariants

- `BACKUP_S3_ENDPOINT` plus `BACKUP_S3_BUCKET` must identify a target isolated
  from the primary asset/archive location and the private withdrawal-proof
  location. Staging and production must also use separate backup targets.
- `WITHDRAWAL_PROOF_S3_*` must identify a private bucket distinct from both the
  public asset bucket and the backup target.
- `BACKUP_S3_ENDPOINT` must use HTTPS outside local/testing. Public MinIO or any
  other S3-compatible target over plaintext HTTP is not acceptable because the
  target contains a full database dump and private financial evidence.
- Backup-target writes must use server-side encryption. The configured default is
  `AES256`; Cloudflare R2 targets may explicitly use `R2-AES256`, which verifies
  the HTTPS account endpoint and R2's managed AES-256 at-rest evidence. Verify
  the actual provider evidence during every staging drill.
- Keep `BACKUP_RESTORE_ALLOWED_ENVIRONMENTS=staging` in both staging and
  production configuration. The API and executor both reject production restore.
- Run restore only during a staging maintenance window after stopping traffic and
  pausing all non-restore Cron calls. Restore replaces the database before it
  restores source objects, so the operation is not transactional across MySQL and
  object stores.
- Never edit `operation_backup_jobs` to force a status. Queue a new operation and
  retain failed rows as audit evidence.
- The Apache/PHP identity needs create/read/write/delete permissions for
  `BACKUP_TEMP_DIR`. Reserve space for the MySQL dump, the largest critical
  object, and operational headroom. Temporary job directories are removed on
  success and failure.

## Required Configuration

The primary and private source stores must already be configured:

```text
S3_ENDPOINT=https://primary-s3.example.com
S3_REGION=auto
S3_BUCKET=vertoad-assets-staging
S3_ACCESS_KEY_ID=<source-read-write-credential>
S3_SECRET_ACCESS_KEY=<secret>
S3_PATH_STYLE_ENDPOINT=true

WITHDRAWAL_PROOF_S3_ENDPOINT=https://private-s3.example.com
WITHDRAWAL_PROOF_S3_REGION=us-east-1
WITHDRAWAL_PROOF_S3_BUCKET=vertoad-withdrawal-proofs-staging
WITHDRAWAL_PROOF_S3_ACCESS_KEY_ID=<source-read-write-credential>
WITHDRAWAL_PROOF_S3_SECRET_ACCESS_KEY=<secret>
WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT=true
WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION=AES256
WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES=10485760
```

Configure an independent backup target and local process runner:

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
BACKUP_S3_ACCESS_KEY_ID=<target-read-write-credential>
BACKUP_S3_SECRET_ACCESS_KEY=<secret>
BACKUP_S3_PATH_STYLE_ENDPOINT=true
BACKUP_S3_SERVER_SIDE_ENCRYPTION=AES256
```

Source credentials need `GetObject`, `HeadObject`, and `PutObject` for every
database-inventoried key. The backup-target credential needs `PutObject`,
`GetObject`, and `HeadObject`
under `BACKUP_BASE_OBJECT_KEY`. The MySQL account needs enough privileges for
`mysqldump --single-transaction --routines --triggers --events` and for restoring
the dump into the isolated staging database. Passwords are passed to child
processes only through `MYSQL_PWD`; they are never placed in command arguments.

## Manifest V2 Contract

Every completed backup stores
`<BACKUP_BASE_OBJECT_KEY>/<backup_id>/manifest.json` with schema
`vertoad-backup-manifest-v2`:

```json
{
  "schema": "vertoad-backup-manifest-v2",
  "backup_id": "backup_job_id",
  "created_at": "2026-07-11T00:00:00+00:00",
  "environment": "staging",
  "mysql": {
    "object_key": "backups/backup_job_id/mysql.sql",
    "sha256": "<64 lowercase hex characters>",
    "byte_count": 1
  },
  "configuration": {
    "object_key": "backups/backup_job_id/configuration.json",
    "sha256": "<64 lowercase hex characters>",
    "byte_count": 1
  },
  "objects": [
    {
      "source_storage": "assets",
      "source_key": "assets/example.png",
      "target_key": "backups/backup_job_id/objects/assets/<source-key-sha256>/example.png",
      "sha256": "<64 lowercase hex characters>",
      "bytes": 1,
      "content_type": "image/png"
    }
  ],
  "payload_byte_count": 3
}
```

The database stores the trusted `manifest_sha256`. Restore rejects the operation
unless all of the following match:

- The downloaded manifest SHA-256 equals the database-trusted hash, the schema is
  v2, and `backup_id` and `environment` match the source job.
- MySQL/configuration keys, hashes, non-zero byte counts, object count, and total
  payload bytes match trusted job metadata.
- Every object uses a configured source ID; source IDs, keys, and deterministic
  target keys are valid and unique.
- Every object has a syntactically valid normalized MIME type, a non-negative exact
  byte count, and a 64-character lowercase SHA-256. Restore preserves that MIME
  type when writing back to the source.
- The actual backup-target object, each downloaded temporary file, and each
  restored source object match the exact manifest byte count and SHA-256.

The MIME value is validated as manifest metadata and preserved on restore; byte
count and SHA-256 are independently measured against object contents. Same-size
manifest, target-object, temporary-file, or restored-object tampering therefore
fails closed.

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

3. Fetch `/api/v1/operations/backups/{job_id}` and require
   `status=completed`, 64-character `manifest_sha256` and `mysql_sha256`, a
   non-zero `byte_count`, the expected `object_count`, and no `error_message`.
4. Read the target manifest through the backup provider. Require schema v2 and
   reconcile each `source_storage` count with the database inventory. A missing
   critical source object fails the entire backup; it is not silently skipped.
5. Independently hash the stored manifest and compare it with
   `manifest_sha256`. Verify exact bytes and SHA-256 for MySQL, configuration,
   and every manifest object.
6. Confirm the backup provider reports the configured server-side encryption for
   the dump, configuration, manifest, and all critical objects, or retain the R2
   managed AES-256 readiness evidence for an R2 target.
7. Monitor `/api/v1/operations/summary`; the durable backup job, not static
   configuration, drives `backup_status`.

Schedule `backup-create` after data ingestion and archive jobs. Calling it when
no job is queued is idempotent and returns an idle result.

## Staging Restore Drill

1. Put staging in maintenance mode, stop traffic, and pause every Cron call except
   `backup-restore`.
2. Verify the selected source backup is completed, its target retention policy
   has not expired, and all three registered source clients can read/write their
   intended buckets. Record endpoint and bucket aliases, never credentials.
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

4. Trigger `/api/v1/cron/jobs/backup-restore/run` once. If it fails after MySQL
   restore, keep maintenance mode enabled and start a new restore from the same
   known-good backup after correcting the source-storage failure.
5. Require both the source backup and restore job to be `completed`. Fetch the
   evidence object from
   `<BACKUP_BASE_OBJECT_KEY>/restore-evidence/<restore_id>.json` and require:
   - `schema=vertoad-restore-evidence-v1`;
   - the expected `restore_id`, source `backup_id`, and `environment=staging`;
   - `manifest_sha256` equal to the database-trusted source value;
   - `mysql_sha256` equal to the manifest MySQL hash;
   - `objects_restored` equal to the manifest object count;
   - the expected operator, non-empty drill reason, and completion time.
6. Independently verify restored bytes and SHA-256 in `assets`,
   `withdrawal_proofs`, and `archive`; verify restored object MIME metadata; and
   confirm that non-`verified` proofs were not added to the backup inventory.
7. Run application health, migration/schema integrity, login, asset fetch,
   withdrawal-proof access, archive read, and core billing smoke checks before
   re-enabling staging traffic and Cron schedules.

## Required Staging Evidence

Attach the following evidence to the drill record:

- source backup ID, restore ID, timestamps, operator, reason, and redacted
  environment/endpoint/bucket aliases;
- API detail responses showing both jobs completed and the Operations summary;
- the manifest v2 object, its independently calculated SHA-256, and its comparison
  with the trusted database value;
- provider metadata showing server-side encryption for every AWS/MinIO
  backup-target object, or the R2 managed AES-256 readiness evidence;
- the `vertoad-restore-evidence-v1` object and field reconciliation;
- per-source restored object counts plus sampled MIME, byte-count, and SHA-256
  comparisons for `assets`, `withdrawal_proofs`, and `archive`;
- MySQL marker/schema checks and application smoke-test output;
- logs for the protected Cron calls and the corresponding backup/restore audit
  records.

Repository tests that use in-memory storage prove the executor's multi-source
transfer, validation, tamper rejection, and evidence-writing behavior. They do not
prove connectivity, permissions, TLS, provider encryption evidence, or behavior
of a hosted MinIO, R2, or other S3-compatible service. Do not record a hosted-provider rehearsal as
completed until the staging run above has produced and retained this evidence.
