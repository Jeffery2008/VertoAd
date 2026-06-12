# VertoAD Permission And Security Matrix

This document is the Phase 3 parent-repo permission/security contract for
auth, RBAC, backend enforcement, and frontend navigation gating workers. It
does not replace `goal.md`; it makes the role and permission decisions
actionable for subagents implementing Phase 1-3 work.

## Scope And Principles

- RBAC is enforced by permission codes, not by frontend route names.
- Backend authorization is mandatory for every protected endpoint. Frontend
  gating only improves navigation and user experience.
- Organization-scoped roles can only act inside their organization and portal
  type unless a platform-admin permission explicitly allows cross-tenant access.
- Platform-admin roles must not inherit organization ownership implicitly.
  Cross-tenant support or review actions require explicit platform permissions.
- Sensitive operations require audit events with actor, target, organization,
  before/after state where applicable, request ID, IP, user agent, reason, and
  result.
- Raw PHP/API error context and raw operational logs are visible only to super
  admins. Every raw-log view must be audited.

## Role Definitions

| Role | Boundary | Intent |
| --- | --- | --- |
| Super admin | Platform-wide | Full operational authority, security controls, raw logs, break-glass fixes, role/config ownership. |
| Admin operator | Platform-wide | Day-to-day operations for organizations, review, support, config drafts, and non-sensitive logs. |
| Finance operator | Platform-wide | Recharge keys, ledger review, withdrawals, billing adjustments, and finance reporting. |
| Reviewer | Platform-wide | Creative, landing page, site, and compliance review without finance or system configuration authority. |
| Support agent | Platform-wide limited | Support tickets and linked entity read access needed to resolve tickets. |
| Advertiser owner | Organization-scoped advertiser | Full advertiser organization administration, billing, campaigns, OAuth clients, webhooks, and reports. |
| Advertiser member | Organization-scoped advertiser | Campaign, creative, report, and support work without member, billing-admin, or developer-secret authority by default. |
| Advertiser developer | Organization-scoped advertiser | OAuth/API client, webhook, conversion API, SDK/docs, and technical log access for that advertiser organization. |
| Publisher owner | Organization-scoped publisher | Full publisher organization administration, sites, slots, SDK setup, earnings, withdrawal requests, and reports. |
| Publisher member | Organization-scoped publisher | Site/slot/report/support work without member administration or withdrawal authority by default. |

## Permission Code Convention

Use stable, explicit permission codes in the shape
`domain.resource.action.scope`.

The current organization-member API uses the established
`organizations.members.read` and `organizations.members.manage` codes; tenant
or platform boundaries are enforced by the endpoint and middleware context.

Examples:

- `organizations.members.manage`
- `billing.recharge_key.view_plaintext.platform`
- `review.creative.decide.platform`
- `ops.error_log.view_raw.platform`
- `sdk.oauth_client.rotate_secret.own`

Scope suffixes:

- `own`: only the current organization or owned user resource.
- `linked`: only records linked to an assigned support ticket or review item.
- `platform`: cross-tenant or global platform authority.

## Role Matrix

Legend:

- `R`: read/list/view.
- `W`: create/update normal business records.
- `A`: approve/reject/execute privileged state transitions.
- `S`: sensitive operation; must require confirmation or step-up UX where
  available and always writes audit.
- `Raw`: full raw operational/error-log context.
- `-`: no access.

| Permission domain | Super admin | Admin operator | Finance operator | Reviewer | Support agent | Advertiser owner | Advertiser member | Advertiser developer | Publisher owner | Publisher member |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Organizations | R/W/A/S platform | R/W platform, no super-admin ownership | R platform billing context | R linked review context | R linked support context | R/W/A own advertiser org | R own advertiser org | R own advertiser org | R/W/A own publisher org | R own publisher org |
| RBAC | R/W/A/S platform | R/W limited non-super roles | R finance-role evidence only | - | - | R/W own org non-owner members | - | - | R/W own org non-owner members | - |
| Billing, ledger, recharge, withdrawal | R/W/A/S platform | R platform, limited manual notes | R/W/A/S platform finance actions | R linked billing evidence only | R linked ticket evidence only | R/W own recharge redemption and billing views | R own spend/ledger views | R own API-billing metadata | R/W own withdrawals and earnings | R own earnings only |
| Campaigns, creatives, review | R/W/A/S platform | R/W platform ops actions | R spend context only | R/W/A review decisions | R linked ticket context | R/W/A own campaigns and submit review | R/W own campaigns and creatives | R own technical delivery metadata | R linked ad-slot effects only | R linked ad-slot effects only |
| Publisher sites and slots | R/W/A/S platform | R/W/A platform ops actions | R revenue context only | R/W/A review/verifications | R linked ticket context | R placement/report context only | R placement/report context only | R placement/API context only | R/W/A own verified sites and slots | R/W own sites and slots, no destructive actions |
| SDK, API clients, webhooks, attribution | R/W/A/S platform | R/W platform diagnostics, no secret reveal | R billing webhook status only | R review webhook context only | R linked ticket diagnostics | R/W/A own clients/webhooks/conversion API, secret rotate | R own integration status | R/W/A own clients/webhooks/conversion API, secret rotate | R own SDK setup | R own SDK setup |
| Reports | R platform all | R platform ops reports | R platform finance reports | R review/risk reports | R linked support reports | R own advertiser reports | R own advertiser reports | R own API/delivery reports | R own publisher reports | R own publisher reports |
| Config and feature flags | R/W/A/S platform | R/W draft platform, no security secrets | R finance config only | R review config only | - | R own enabled feature metadata | R own enabled feature metadata | R own API feature metadata | R own enabled feature metadata | R own enabled feature metadata |
| Audit and error logs | R/W/A/S/Raw platform | R platform redacted logs | R finance audit and redacted billing errors | R review audit only | R linked support audit only | R own org audit, redacted | R own org audit, redacted | R own API audit, redacted | R own org audit, redacted | R own org audit, redacted |
| Cron, ops, security | R/W/A/S/Raw platform | R/W platform ops runbooks, no raw secrets | R finance job status | R review queue job status | R support incident status | R own integration health | R own integration health | R own API/webhook health | R own SDK/site health | R own SDK/site health |

## Domain Rules

### Organizations

- Organization ownership transfer is sensitive for all portal organizations.
- Platform workers may suspend or restore organizations only with
  `org.status.update.platform` and a required reason.
- Organization members can only see users, invites, and roles inside their own
  organization unless platform-scoped access is granted.
- Support agents can view organization details only when linked to assigned or
  escalated tickets.

### RBAC

- Super-admin creation, removal, role grant, and permission-code mutation are
  super-admin-only sensitive operations.
- Admin operators may assign predefined non-super platform roles only if the
  backend supports this as a separate delegated permission.
- Organization owners may invite, remove, and assign organization roles below
  owner level. Removing the last owner must be rejected.
- Permission metadata returned to the frontend must include stable permission
  codes, portal, domain, and route hints, but never imply authorization by
  itself.

### Billing, Ledger, Recharge, And Withdrawal

- Ledger entries are append-only. Corrections use reversal or adjustment
  entries with reason and source references.
- Viewing recharge-key plaintext is super-admin or finance-operator only,
  requires `billing.recharge_key.view_plaintext.platform`, and is always
  audited as sensitive.
- Recharge key generation, cancellation, export, redemption override,
  withdrawal approval/rejection/paid marking, proof upload, and manual ledger
  adjustment are sensitive operations.
- Advertiser members may view campaign spend but cannot generate keys, view
  plaintext keys, create adjustments, or approve withdrawals.
- Publisher members may view earnings but cannot submit withdrawals unless
  granted an explicit owner-equivalent withdrawal permission.

### Campaigns, Creatives, And Review

- Advertiser owners and members may create and edit their own draft campaigns
  and creatives, subject to org role grants.
- Activation requires approved creative/review state plus budget and balance
  checks enforced by backend services.
- Reviewers can approve/reject creatives, landing pages, and compliance items,
  but cannot edit advertiser campaign economics or finance records.
- Human final review decisions are sensitive when they override AI risk,
  reverse a prior decision, or force-activate delivery.

### Publisher Sites And Slots

- Publisher owners can create sites, trigger verification, and create slots
  after site verification.
- Publisher members may create and edit slots only when granted
  `publisher.slot.write.own`; destructive slot/site actions require owner.
- Admin operators and reviewers may review or suspend sites/slots with reason.
- Site verification attempts and ownership evidence must be audited.

### SDK, API Clients, And Webhooks

- OAuth client secret display, API key creation, secret rotation, webhook
  signing-secret reveal/rotation, redirect URI change, and scope expansion are
  sensitive operations.
- Advertiser developers can manage technical clients and webhooks for their own
  advertiser organization, but cannot access billing secrets or member admin by
  default.
- Server-side conversion API writes require `attribution.conversion.write.own`.
  Client Credentials tokens are scoped to the OAuth client's advertiser
  organization and must not be allowed to write or attribute conversions for any
  other advertiser organization.
- Publisher API access is read/setup-oriented until the product explicitly
  opens publisher write APIs.
- Webhook failure logs shown to non-super roles must redact payload secrets,
  signatures, tokens, and raw headers.

### Reports

- Platform report access must distinguish operations, finance, review/risk, and
  support contexts.
- Organization report access must enforce organization ID filters in backend
  repositories, not only in API controllers.
- Cold DuckDB query results inherit the same report permissions as hot reports.
- Exports are sensitive when they contain raw events, user identifiers, billing
  details, or cross-tenant data.

### Config And Feature Flags

- Business config changes are versioned, rollback-capable, and audited.
- Security-sensitive config, AI provider keys, Turnstile secrets, signing keys,
  Redis credentials, and master-key related settings are super-admin only and
  should not expose plaintext through normal UI.
- Admin operators may draft non-secret business config where allowed, but
  production activation should require explicit approval permission.
- Feature flags may target environment, organization, user, role, percentage,
  time window, site, and slot. Creating broad platform flags is sensitive.

### Audit And Error Logs

- Raw error context is super-admin-only. Other roles receive redacted summaries
  with request ID, timestamp, service, status, and safe message.
- Every raw-log view writes an audit event containing actor, log ID or query,
  reason if supplied, request ID, IP, user agent, and result.
- Audit logs are append-only. Backfill or repair jobs must write separate repair
  audit events.
- Support agents only see logs linked to assigned tickets and never raw context.

### Cron, Ops, And Security

- Cron endpoints are backend-only protected GET endpoints with fixed key, IP
  allowlist, and Redis locks. UI users do not receive the Cron fixed key.
- Triggering manual reruns, clearing locks, forcing cache refresh, restoring
  backups, changing deployment/security settings, and viewing raw incident
  payloads are sensitive operations.
- Admin operators can view job health and initiate allowed operational actions
  only through backend-mediated endpoints.
- Redis risk status, failed login trends, OAuth anomalies, webhook failures,
  and backup status must be visible in redacted operations dashboards.

## Sensitive-Operation Audit Requirements

All sensitive operations must emit an audit event before returning success or a
controlled failure response. Required fields:

- `event_type`: stable enum such as `rbac.role_assigned`,
  `billing.recharge_key_plaintext_viewed`, or `ops.raw_log_viewed`.
- `actor_user_id` and, where applicable, `actor_org_id`.
- `target_type`, `target_id`, and `target_org_id` where applicable.
- `permission_code` checked by the backend.
- `request_id`, IP, user agent, auth client/session ID, and portal.
- `reason` for manual overrides, finance actions, security actions, raw-log
  access, review reversals, organization suspension, and backup/restore.
- `before_state` and `after_state` for state transitions and config changes.
- `result`: success, denied, validation_failed, conflict, or failed.
- `created_at` from the server clock.

Sensitive operation examples:

- Super-admin role grant/revoke, permission-code mutation, and last-owner
  changes.
- Recharge-key plaintext view, key batch generation/export/cancel, redemption
  override.
- Ledger adjustment/reversal, withdrawal approve/reject/mark-paid, proof
  upload/change.
- Creative/site/slot forced approval, rejection reversal, force activation, or
  suspension.
- OAuth/API secret display, client secret rotation, webhook signing-secret
  reveal/rotation, redirect URI or scope expansion.
- Config publish/rollback, feature flag broad rollout, security provider config
  change.
- Raw error/log view, raw event export, cross-tenant report export, cold-query
  raw result download.
- Cron manual rerun, lock clear, backup restore, cache flush, security incident
  state change.

## Raw-Log Visibility Rule

Raw logs include complete PHP/API error context, stack traces, request/response
fragments, raw headers, raw event payloads, webhook payloads, SDK debug
payloads, and any stored operational context that may contain secrets or user
data.

- Only super admins may use `ops.error_log.view_raw.platform` or equivalent raw
  permissions.
- Raw-log access must be denied even to admin operators, finance operators,
  reviewers, support agents, organization owners, and developers.
- Non-super roles may receive redacted views scoped to their role and tenant.
- Raw-log queries, individual raw-log opens, raw exports, and raw cold-query
  downloads are audited.
- Frontend routes must not render raw-log affordances unless the permission
  metadata includes raw permission codes. Backend still rejects unauthorized
  raw-log requests.

## Frontend Navigation Gating Notes

- The frontend should consume a permission metadata endpoint after login and
  organization selection.
- Route metadata should declare required permission codes, portal, organization
  type, and optional feature-flag dependencies.
- Hide navigation entries when the user lacks all required permissions.
- Disable or hide row actions based on the same permission codes plus record
  state. Example: show withdrawal `Mark paid` only with
  `billing.withdrawal.mark_paid.platform` and an approved withdrawal state.
- Portal switching must filter routes by selected organization type:
  advertiser orgs cannot expose publisher mutation routes and publisher orgs
  cannot expose advertiser campaign mutation routes.
- Sensitive actions should show confirmation UI and collect a reason when the
  backend requires one. The UI must not claim an action is authorized until the
  backend succeeds.
- Redacted log views and raw log views should be separate route/actions so
  accidental raw exposure cannot happen through a shared component.
- Feature flag visibility is additive to RBAC. A flag can hide a feature, but a
  flag cannot grant permission.

## Backend Enforcement Notes

- Check authentication, tenant boundary, permission code, feature flag, record
  state, and rate limit before executing mutations.
- Apply organization scoping in repository queries or service-level query
  builders so controller mistakes cannot leak cross-tenant data.
- Use explicit platform permissions for cross-tenant reads and mutations.
- Never trust frontend-provided organization IDs without verifying membership
  or platform permission.
- Require idempotency/concurrency controls for ledger, recharge redemption,
  budget spend, withdrawal state changes, review decisions, Cron jobs, and
  webhook retry operations.
- Return standard API envelopes with request IDs for authorization failures.
- Keep permission tests close to each domain test suite. Any endpoint in the
  domains above needs positive, denied, and cross-tenant tests.
- OpenAPI operation descriptions should list required permission codes and
  sensitive-audit behavior.

## Initial Permission Code Inventory

Use this as the first implementation seed. Subagents may add narrower codes
when implementing endpoints, but must keep code names stable once exposed.

| Domain | Seed permission codes |
| --- | --- |
| Organizations | `org.read.own`, `org.read.platform`, `org.write.own`, `org.write.platform`, `org.status.update.platform`, `organizations.members.read`, `organizations.members.manage` |
| RBAC | `rbac.permission.read.platform`, `rbac.role.manage.platform`, `rbac.role.assign.platform`, `rbac.role.assign.own`, `rbac.super_admin.manage.platform` |
| Billing | `billing.ledger.read.own`, `billing.ledger.read.platform`, `billing.ledger.adjust.platform`, `billing.recharge_key.generate.platform`, `billing.recharge_key.view_plaintext.platform`, `billing.recharge_key.redeem.own`, `billing.withdrawal.request.own`, `billing.withdrawal.review.platform`, `billing.withdrawal.mark_paid.platform` |
| Campaign/review | `campaign.read.own`, `campaign.write.own`, `campaign.status.update.own`, `creative.read.own`, `creative.write.own`, `review.queue.read.platform`, `review.creative.decide.platform`, `review.site.decide.platform`, `review.override.platform` |
| Publisher | `publisher.site.read.own`, `publisher.site.write.own`, `publisher.site.verify.own`, `publisher.site.status.update.platform`, `publisher.slot.read.own`, `publisher.slot.write.own`, `publisher.slot.status.update.platform` |
| SDK/API/webhooks/attribution | `sdk.integration.read.own`, `sdk.oauth_client.read.own`, `sdk.oauth_client.write.own`, `sdk.oauth_client.rotate_secret.own`, `sdk.oauth_client.manage.platform`, `webhook.read.own`, `webhook.write.own`, `webhook.secret.rotate.own`, `webhook.delivery.read.own`, `webhook.delivery.read.platform`, `attribution.conversion.write.own` |
| Reports | `report.read.own`, `report.read.platform`, `report.finance.read.platform`, `report.review.read.platform`, `report.export.own`, `report.export.platform`, `report.raw_event.export.platform` |
| Config/flags | `config.read.platform`, `config.write.platform`, `config.publish.platform`, `config.rollback.platform`, `feature_flag.read.platform`, `feature_flag.write.platform`, `feature_flag.publish.platform` |
| Audit/logs | `audit.read.own`, `audit.read.platform`, `audit.read.linked`, `ops.error_log.read_redacted.platform`, `ops.error_log.read_redacted.own`, `ops.error_log.view_raw.platform`, `ops.raw_export.platform` |
| Cron/ops/security | `ops.dashboard.read.platform`, `ops.cron.read.platform`, `ops.cron.rerun.platform`, `ops.cron.lock_clear.platform`, `ops.cache.flush.platform`, `ops.backup.read.platform`, `ops.backup.restore.platform`, `security.event.read.platform` |

## Subagent Handoff Checklist

- Frontend navigation workers: map each route and row action to one or more
  permission codes from this document and add tests for hidden/disabled states.
- Backend RBAC workers: seed roles with these permissions and write tenant
  isolation tests before exposing protected endpoints.
- Billing workers: treat plaintext recharge keys, ledger adjustments, and
  withdrawal state transitions as sensitive audited operations.
- Review workers: separate reviewer decision permissions from advertiser edit
  permissions and audit override decisions.
- Operations workers: implement redacted log views first; raw views require
  super-admin-only checks and audit-on-view.
- OpenAPI workers: list required permission codes and audit behavior in each
  protected operation.
