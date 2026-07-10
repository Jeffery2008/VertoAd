# Acceptance Matrix

This matrix maps the seven `goal.md` acceptance scenarios to concrete checks.
It does not claim that missing end-to-end runners already exist.

| Scenario | Verification commands | Expected evidence | Gap |
| --- | --- | --- | --- |
| Advertiser redeems recharge key, creates image ad, AI pre-review runs, human approves, publisher slot serves it, and CPM billing occurs. | `cd backend; composer test -- --filter RechargeKeyServiceTest`; `cd backend; composer test -- --filter AssetUploadServiceTest`; `cd backend; composer test -- --filter AiReviewPolicyTest`; `cd backend; composer test -- --filter ReviewRouteIntegrationTest`; `cd backend; composer test -- --filter ServingRouteIntegrationTest`; `cd backend; composer test -- --filter AdEventBillingTest` | Passing tests show recharge, upload validation, review state, serve response, and CPM ledger behavior. | Planned runner: `composer run e2e:acceptance:recharge-review-serve` |
| Same ad click redirects through platform, fraud/risk accepts it, CPC billing occurs, and reports show click plus CTR. | `cd backend; composer test -- --filter ServingRouteIntegrationTest`; `cd backend; composer test -- --filter DatabaseServingRiskAssessorTest`; `cd backend; composer test -- --filter AdEventBillingTest`; `cd backend; composer test -- --filter ReportDashboardActionTest` | Passing tests show redirect/click path, risk acceptance, CPC ledger effects, and dashboard metrics. | Planned runner: `composer run e2e:acceptance:click-cpc-report` |
| Publisher earnings are credited by revenue share and publisher can request withdrawal. | `cd backend; composer test -- --filter RevenueShareTest`; `cd backend; composer test -- --filter WithdrawalTest`; `cd backend; composer test -- --filter BillingRouteIntegrationTest` | Passing tests show revenue share math, withdrawal state changes, and billing API coverage. | Planned runner: `composer run e2e:acceptance:publisher-withdrawal` |
| Advertiser installs conversion pixel, post-click conversion occurs, and ROI report attributes it to last click. | `cd backend; composer test -- --filter AttributionRouteIntegrationTest`; `cd backend; composer test -- --filter ConversionPathReportActionTest`; `cd backend; composer test -- --filter ConversionPathReportServiceTest` | Passing tests show conversion persistence, last-click attribution, and conversion path report output. | Planned runner: `composer run e2e:acceptance:last-click-attribution` |
| Redis events accumulate, Cron API drains them to MySQL, and aggregate reports are correct. | `cd backend; composer test -- --filter EventConsumptionJobTest`; `cd backend; composer test -- --filter AggregateStatisticsJobTest`; `cd backend; composer test -- --filter CronRouteIntegrationTest`; `powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -SelfTest` | Cron/job tests pass and the env validator self-test proves strict env files pass while placeholder staging/prod-style files fail closed. | Planned runner: `composer run e2e:acceptance:redis-backlog-drain` |
| Hot data archives to Parquet and DuckDB cold query reads archived data. | `cd backend; composer test -- --filter ArchiveJobTest`; `cd backend; composer test -- --filter DuckDbCliArchiveWriterTest`; `cd backend; composer test -- --filter DuckDbCliColdQueryRunnerTest`; `cd backend; composer test -- --filter S3ArchiveObjectStorageTest` | Passing tests show archive job, Parquet writer, cold query runner, and S3-compatible storage behavior. | Planned runner: `composer run e2e:acceptance:archive-cold-query` |
| PHP API throws error, error log is stored, and super admin can view full context in operations dashboard. | `cd backend; composer test -- --filter OperationErrorHandlerTest`; `cd backend; composer test -- --filter OperationErrorCaptureServiceTest`; `cd backend; composer test -- --filter DatabaseOperationErrorLogRepositoryTest`; `cd backend; composer test -- --filter OperationsSummaryServiceTest` | Passing tests show error capture, persistence, and operations summary behavior. | Planned runner: `composer run e2e:acceptance:error-log-admin-view` |

## Deployment Gate

Run these parent-repo checks before deployment:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env local -Path .\deployments\local.example.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env staging -Path C:\vertoad\env\staging.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env prod -Path C:\vertoad\env\prod.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -SelfTest
```

`local.example.env` is allowed to contain obvious placeholders. Staging and prod
templates are intentionally fail-closed; copy the matching template into the
target environment's secret store, replace all placeholders, and validate that
real runtime file before expecting the validator to pass.

## Backup Recovery Gate

Before a production release, run the targeted backup suite and OpenAPI gate:

```powershell
cd backend
$files = rg --files tests | Where-Object { $_ -match 'Backup|ProcessMysql' }
php vendor/bin/phpunit @files --fail-on-warning --fail-on-risky
composer openapi:check
```

Staging must then complete the real rehearsal in
[Backup And Restore](runbooks/backup-restore.md). Acceptance requires trusted
manifest and object hashes, AES256 storage metadata, restored MySQL and critical
objects, completed source/restore jobs, valid restore evidence, and rejection of
same-size manifest/object tampering.
