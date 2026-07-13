# Acceptance Matrix

This matrix maps the seven acceptance scenarios in `goal.md` to executable
checks that exist in the repository. Commands in this document are run from
`backend` unless a command explicitly changes directory. A missing prerequisite,
skipped test, warning, or risky test is a failed hosted gate, not passing
evidence.

## Goal Scenarios

| Scenario | Verification commands | Required evidence |
| --- | --- | --- |
| Recharge, image creative, AI pre-review, human approval, serving, and CPM billing | `composer run test:commercial-lifecycle-acceptance`; for hosted object storage, `composer run test:presigned-asset-upload-acceptance`; for MySQL CPM state, `composer run test:mysql-cpm-billing-rehearsal` | The deterministic lifecycle proves recharge idempotency, validated image/snapshot creation, review transitions, campaign activation, a valid impression, CPM debit, publisher credit, and ledger replay safety. The hosted upload runner proves the application signs a real S3-compatible upload and persists only the server-verified object. The MySQL rehearsal proves fractional accumulation, rule switching, replay locking, insufficient-balance finality, and transaction rollback. |
| Redirected click, accepted risk decision, CPC billing, click report, and CTR | `composer run test:commercial-lifecycle-acceptance` | The lifecycle proves the platform redirect, impression prerequisite, duplicate replay handling, CPC debit, aggregation, click total, and CTR. |
| Publisher revenue share and withdrawal | `composer run test:commercial-lifecycle-acceptance` | The lifecycle proves publisher earnings, idempotent withdrawal creation, approval, private proof verification, payment, and append-only ledger effects. |
| Last-click conversion attribution and ROI | `composer run test:commercial-lifecycle-acceptance`; `composer run test:attribution-browser-acceptance` | The deterministic lifecycle proves last-click selection and ROI math. The hosted browser runner proves a real pixel request, Redis/MySQL event path, authenticated report API, browser behavior, and cleanup. |
| Redis backlog, protected Cron drain, MySQL persistence, and aggregate reports | `composer run test:redis-backlog-acceptance` | The hosted runner proves real authenticated Redis writes, protected Cron consumption, MySQL persistence, aggregation, replay idempotency, isolated key cleanup, and database cleanup. |
| MySQL hot events, Parquet archive, S3-compatible storage, and DuckDB cold query | `composer run test:archive-cold-query-acceptance` | The hosted runner proves real MySQL migration/data, Parquet objects and manifests, S3-compatible metadata, queued DuckDB results, integrity checks, and cleanup. |
| PHP/API exception capture and super-admin operations view | `composer run test:error-operations-dashboard-acceptance` | The hosted browser runner proves API and PHP errors reach MySQL, request IDs remain stable across correlated error/system/audit records, list and timeline views redact by default, raw access is audited, and all temporary resources are removed. |

## Hosted Runner Opt-In

Hosted runners are deliberately excluded from the default `composer test`
command. Enable only the runner being executed and load connection secrets from
an external environment file or the CI secret store. Do not place credentials in
the command line, repository, test output, or this document.

| Composer command | Explicit opt-in | External prerequisites |
| --- | --- | --- |
| `test:presigned-asset-upload-acceptance` | `VERTOAD_PRESIGNED_ASSET_UPLOAD_ACCEPTANCE=1` | MySQL 8 and an isolated S3-compatible/R2 bucket prefix |
| `test:attribution-browser-acceptance` | `VERTOAD_ATTRIBUTION_BROWSER_ACCEPTANCE=1` | MySQL 8, authenticated Redis, Node.js, and Chromium |
| `test:redis-backlog-acceptance` | `VERTOAD_REDIS_MYSQL_ACCEPTANCE=1` | MySQL 8 and authenticated Redis |
| `test:archive-cold-query-acceptance` | `VERTOAD_ARCHIVE_COLD_QUERY_ACCEPTANCE=1` | MySQL 8, DuckDB, and isolated S3-compatible storage |
| `test:error-operations-dashboard-acceptance` | `VERTOAD_ERROR_OPERATIONS_DASHBOARD_ACCEPTANCE=1` | MySQL 8, authenticated Redis, Node.js, and Chromium |
| `test:cloudflare-real-ip-acceptance` | `VERTOAD_CLOUDFLARE_REAL_IP_ACCEPTANCE=1` | MySQL 8, authenticated Redis, `ext-curl`, `cloudflared`, outbound Internet, and Cloudflare Quick Tunnel access |
| `test:mysql-cpm-billing-rehearsal` | Invoke the dedicated command with `TEST_DB_DATABASE` naming an isolated schema ending in `_test` | MySQL 8.4 and a fully migrated, exclusively owned `_test` schema |
| `test:serving-load-acceptance` | `VERTOAD_SERVING_LOAD_ACCEPTANCE=1` | MySQL 8 control account, authenticated Redis, `ext-curl`, `proc_open`, loopback ports, and Composer dev dependencies |
| `rehearse:serving-load` | Invoking the dedicated CLI command is explicit consent; thresholds may be supplied as CLI options | The same real MySQL, Redis, PHP worker, and network prerequisites as the PHPUnit load gate |
| `test:mysql-partition-query-rehearsal` | The Composer command includes the runner's required `--execute` consent flag | MySQL 8 control account with create/drop database and full migration privileges |

Command discovery, `--help`, syntax checks, and local contract tests are not
hosted acceptance evidence. Each row is passed only after its real runner
finishes successfully and its JSON/cleanup evidence is retained.

The Redis-backed, browser, storage, load, Cloudflare, and partition-query
harnesses create uniquely named databases, Redis prefixes, workspaces, or object
prefixes, then assert that cleanup succeeded. Their MySQL control account must
be able to create and drop isolated acceptance databases. That account is a
test-only control account and is not the deployed application or migration
account. The CPM runner is different: it uses an existing `_test` schema and
must restore its pre-run allocation and accumulator counts by transaction
rollback.

## CPM MySQL Billing Gate

Use a fully migrated, isolated MySQL schema whose name ends in `_test`. The
runner refuses any other database name. Load `DB_HOST`, `DB_PORT`, `DB_USERNAME`,
and `DB_PASSWORD` from an external secret file, select the schema explicitly,
and do not run concurrent tests against it:

```powershell
$env:TEST_DB_DATABASE = 'vertoad_cpm_test'
composer run test:mysql-cpm-billing-rehearsal
```

A passing JSON report must show 12 allocations with statuses `accrued: 6`,
`billed: 5`, and `skipped: 1`; 11 accepted impressions; 4 billed advertiser
points; and 2 publisher points. It must also show
`gross_remainder_milli_points: 0`,
`publisher_share_remainder_numerator: 3330000`, a persisted rule-switch ID, and
`duplicate_claim_locked: true`.

Those values prove the gross stream continues when the revenue-share rule moves
from 6000 to 5000 basis points, publisher fractional entitlement remains
weighted across the switch, duplicate ownership cannot be acquired, and an
insufficient-balance event remains a final duplicate after recharge. The script
prints success only after rolling back its transaction and verifying that both
`cpm_billing_event_allocations` and `cpm_billing_accumulators` returned to their
pre-run counts. It does not create or drop the supplied test database.

## Serving Performance Gate

The PHPUnit wrapper is an explicit hosted opt-in and fails on a skipped test:

```powershell
$env:VERTOAD_SERVING_LOAD_ACCEPTANCE = '1'
composer run test:serving-load-acceptance
```

For a JSON report or custom thresholds, use the same scenario through the CLI:

```powershell
composer run rehearse:serving-load
composer run rehearse:serving-load -- --help
```

The default release floor models the documented single-node 1 vCPU target: 16
complete warmup flows, then 160 measured requests for each of `serve`, `track`,
and `click`, concurrency 16, and four loopback PHP workers. Every stage must
have zero contract/transport errors, p95 latency no greater than 1500 ms, and at
least 10 successful requests per second. This is a regression gate, not the
production SLA.

Passing evidence must include all three stages, a canonical geo cache hit, one
filled decision and stable request ID per flow, three buffered serving events
per complete flow, and the verified click redirect location without following
the redirect. Cleanup is part of the gate: worker processes must stop, all keys
under the isolated Redis prefix must be deleted (`redis_keys_after: 0`), and the
generated MySQL database must be absent (`database_after: 0`).

## MySQL Partition Query Gate

This destructive rehearsal is limited to a generated
`vertoad_partition_rehearsal_<32 hex>` database and refuses existing or unsafe
names. The Composer command supplies the required `--execute` opt-in:

```powershell
composer run test:mysql-partition-query-rehearsal
```

Load connection values from the external secret store through standard `DB_*`
variables or the `MYSQL_PARTITION_QUERY_REHEARSAL_*` overrides. The MySQL 8
control account must create and drop databases and run the complete Phinx
migration set. When binary logging is enabled, the trigger prerequisite in the
MySQL 8.4 migration gate below also applies.

A passing `vertoad.mysql-partition-query-rehearsal.v1` report must record a
positive migration count, six partitions created across the two event tables
on the first maintenance run, no topology change on the second run, fixtures in
their expected physical partitions, and exact `EXPLAIN` pruning for January,
February, March, and the cross-month query. No bounded query may scan
`p_future`.

Cleanup is mandatory even after failure. Passing evidence requires
`database_was_created: true`, `database_drop_attempted: true`,
`database_absence_verified: true`, `temporary_artifacts_created: 0`, and an
empty `cleanup_failures` list. This document does not treat the gate as passed
until that hosted JSON evidence has been retained.

## Cloudflare Real-IP Gate

Run the dedicated command because the test belongs to both the
`redis-integration` and `external-tools-integration` groups and is intentionally
excluded from the default suite:

```powershell
cd backend
$env:VERTOAD_CLOUDFLARE_REAL_IP_ACCEPTANCE = '1'
composer run test:cloudflare-real-ip-acceptance
```

Use standard `DB_*` and `REDIS_*` settings from the external test environment.
`VERTOAD_REDIS_MYSQL_ACCEPTANCE_DB_*` variables may override the MySQL values
for the isolated base harness. Set
`VERTOAD_CLOUDFLARE_REAL_IP_ACCEPTANCE_CLOUDFLARED_BINARY` only when
`cloudflared` is not on `PATH`.

Passing evidence includes official Cloudflare trace/IP-range responses, a real
Quick Tunnel request where Cloudflare overwrites or rejects a spoofed
`CF-Connecting-IP`, trusted-proxy resolution in serve/track/click/risk requests,
unknown-geo non-blocking behavior, durable geo queue/request links, stable
request IDs, and process/database/Redis cleanup.

## MySQL 8.4 Migration Gate

Phinx must run with the same external environment file as the application and a
non-root migration account. The account needs the normal DDL/DML privileges for
the VertoAD schema, including `TRIGGER`; do not grant it `SUPER` merely to make
trigger migrations pass.

When MySQL binary logging is enabled, a MySQL administrator must enable trusted
function creators before the non-root account runs migrations. Persist the
setting in managed MySQL configuration, or apply the equivalent administrative
command:

```sql
SELECT VERSION(), @@GLOBAL.log_bin, @@GLOBAL.log_bin_trust_function_creators;
SET PERSIST log_bin_trust_function_creators = ON;
```

The supported server line is MySQL 8.4. Verify the global value is `1`, point
`VERTOAD_ENV_FILE` at the external absolute runtime file, set
`PHINX_ENVIRONMENT=production`, run `composer run migrate`, and confirm every
migration is `up` with `vendor/bin/phinx status -e production`. Password
rotation is safe; removing or renaming the trigger definer account requires an
explicit trigger recreation plan.

For example, with the secret file outside the checkout:

```powershell
$env:VERTOAD_ENV_FILE = 'C:\vertoad\env\staging.env'
$env:PHINX_ENVIRONMENT = 'production'
composer run migrate
vendor/bin/phinx status -e production
```

The Webhook business-outbox migration installs exactly seven triggers. Verify
them after migration:

```sql
SELECT TRIGGER_NAME, EVENT_MANIPULATION, EVENT_OBJECT_TABLE
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()
  AND TRIGGER_NAME LIKE 'trg_webhook_%'
ORDER BY TRIGGER_NAME;
```

Expected trigger names are:

- `trg_webhook_review_decision_outbox`
- `trg_webhook_ledger_entry_outbox`
- `trg_webhook_campaign_created_outbox`
- `trg_webhook_campaign_status_outbox`
- `trg_webhook_conversion_outbox`
- `trg_webhook_withdrawal_status_outbox`
- `trg_webhook_api_client_outbox`

Against a fully migrated, disposable schema whose name contains `test`, run:

```powershell
composer run test:mysql-webhook-outbox-rehearsal
```

The rehearsal must report `event_count: 11`, all eight wired business event
types, two conversion events, `request_id_preserved: true`, and
`rollback_clean: true`. Never point this rehearsal at staging or production.

## Contract And Deployment Gates

Run metadata, OpenAPI, and deployment-environment checks before deployment:

```powershell
cd backend
composer validate --no-check-publish
composer run openapi:check
cd ..
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -SelfTest
cd frontend
pnpm test:i18n
pnpm test:contract
cd ..
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env local -Path .\deployments\local.example.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env staging -Path C:\vertoad\env\staging.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env prod -Path C:\vertoad\env\prod.env
```

The backend OpenAPI command must report `documented_routes=105`; a different
count requires an intentional route-contract review. The frontend contract gate
must exercise every typed-client/SDK operation currently used by the SPA,
including backup list/create/detail/restore, and match its method, path, query,
and required headers to that same OpenAPI document. The i18n gate must keep
`zh-CN` and `en-US` dictionary shapes identical and verify runtime locale
switching.

`local.example.env` may contain obvious placeholders. Staging and production
templates fail closed; validate the real external runtime file only after every
placeholder has been replaced in the target secret store.

## Coverage Gate

The release gate requires measured coverage, not only a passing test process.
From the repository root, run both commands from their respective
subdirectories:

```powershell
cd frontend
pnpm test:coverage
cd ..\backend
$env:XDEBUG_MODE = 'coverage'
composer run test:coverage
```

The frontend command must exit successfully with `statements`, `branches`,
`functions`, and `lines` all at `100%` under the configured per-file
thresholds. The backend command must run with a real coverage driver and print
`Coverage line-rate: 100.00%; required: 100.00%`. Output containing
`Coverage driver blocker` or the fallback message about running PHPUnit without
coverage is not evidence and fails the gate, even when the ordinary tests pass.
Retain the generated coverage summary alongside the release evidence. A skipped,
risky, or warning-producing test run is also a failed gate.

## Backup Recovery Gate

Before a production release, run the targeted backup suite and OpenAPI gate:

```powershell
cd backend
$files = rg --files tests | Where-Object { $_ -match 'Backup|ProcessMysql' }
php vendor/bin/phpunit @files --fail-on-warning --fail-on-risky
composer run openapi:check
```

Staging must then complete the real rehearsal in
[Backup And Restore](runbooks/backup-restore.md). Acceptance requires trusted
manifest and object hashes, AES256 storage metadata, restored MySQL and critical
objects, completed source/restore jobs, valid restore evidence, and rejection of
same-size manifest/object tampering.
