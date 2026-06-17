# Creative Template And Design Version Design

## Goal

Implement VertoAD's first-class Fabric creative template and design-version workflow so advertisers can start from platform or organization templates, edit Fabric JSON in the designer, autosave locally, and persist backend version history for review and reuse.

## Product Scope

This slice covers the missing `goal.md` requirements for:

- Platform templates managed by administrators.
- Organization-private templates managed by advertisers.
- Fabric structured ad designs stored as canonical JSON plus snapshot metadata.
- Design version history for autosave and named save points.
- Frontend designer access to templates and version history with full i18n.

This slice does not introduce realtime collaboration, arbitrary HTML/JS uploads, video transcoding, or campaign launch changes.

## User Experience

The Creative Designer remains a Modern SaaS Ad Console workflow surface:

- The canvas stays dominant and never collapses into a small preview.
- The toolbar is a single compact command strip with icon buttons for add text, add shape, add image, undo, redo, generate snapshot, save version, and submit review.
- The right rail uses tabs for `Layers`, `Templates`, and `Versions`; it must not become nested cards.
- Templates are rows with name, scope, size, and tags. Platform templates and organization templates are visually distinguishable with small badges, not large colored blocks.
- Applying a template loads its `fabric_json`, derives a stable layer list from Fabric object IDs/types, updates selection state, and leaves local undo/redo coherent.
- Saving a version calls the backend only when the user has a session and organization scope. Missing session or organization shows localized status and does not issue a request.
- Version history is a vertical list ordered newest first, showing version number, summary, author, and timestamp.

Visual rules follow `docs/frontend-design-system.md`: white canvas, thin neutral borders, black primary actions, restrained badges, professional chart colors only for data visualization, and no decorative gradients or tinted page chrome.

## Backend Model

Add three persistent concepts:

- `creative_templates`: reusable Fabric starting points.
- `creative_designs`: organization-owned working designs.
- `creative_design_versions`: append-only snapshots of a design.

Template fields:

- `template_id` stable string ID.
- `organization_id` nullable. `null` means platform template; a value means organization-private template.
- `scope` derived as `platform` or `organization`.
- `name`, `description`, `width`, `height`, `fabric_json`, `snapshot_url`, `tags`, `created_by_user_id`, `created_at`, `updated_at`.

Design fields:

- `design_id` stable string ID.
- `organization_id`, `name`, `width`, `height`, `current_version`, `template_id`, `status`, `created_by_user_id`, `updated_by_user_id`, `created_at`, `updated_at`.

Version fields:

- `version_id` stable string ID.
- `design_id`, `version_number`, `fabric_json`, `snapshot_url`, `change_summary`, `created_by_user_id`, `created_at`.
- `(design_id, version_number)` is unique. Versions are append-only.

## Backend API

All endpoints use the existing `/api/v1` envelope `{ data, error, meta, request_id }`.

- `GET /api/v1/creative/templates?organization_id=101&scope=all|platform|organization`
  - Requires `creative.template.read.own`.
  - Returns platform templates plus templates owned by the requested organization when `scope=all`.

- `POST /api/v1/creative/templates`
  - Organization templates require `creative.template.write.own`.
  - Platform templates require `creative.template.manage.platform`.
  - Writes an audit log event `creative.template.created`.

- `POST /api/v1/creative/designs`
  - Requires `creative.design.write.own`.
  - Can initialize from `template_id`.
  - Creates the design and version `1` in one transaction.
  - Writes audit log event `creative.design.created`.

- `GET /api/v1/creative/designs/{design_id}/versions?organization_id=101`
  - Requires `creative.design.read.own`.
  - Returns current design metadata and ordered versions.

- `POST /api/v1/creative/designs/{design_id}/versions`
  - Requires `creative.design.write.own`.
  - Appends the next version number transactionally.
  - Writes audit log event `creative.design.version_created`.

Cross-organization access returns `404 not_found` rather than leaking design or template existence.

## Frontend Contract

Add `frontend/src/api/creative.ts` as the typed API client. It validates envelopes and backend payloads like the existing `support`, `operations`, and `assets` clients.

`CreativeDesignerPanel` receives an optional `creativeApi` prop for tests and default runtime wiring. The component:

- Loads templates when `accessToken` and `organizationId` are present.
- Displays localized loading, ready, empty, and error states.
- Applies a template through the existing Fabric adapter `loadFromJson`.
- Saves a version with the current `fabric_json` and snapshot.
- Displays backend version history and local autosave history distinctly.
- Keeps existing upload-and-AI-review workflow intact.

All visible strings live under `creativeDesigner` dictionary keys in `zh-CN` and `en-US`.

## Testing

Backend tests must cover:

- Service validation and organization scoping.
- Repository persistence and version-number increments.
- Route envelopes, request IDs, audit events, and validation errors.
- Permission inventory additions.
- OpenAPI route/schema coverage.

Frontend tests must cover:

- API client URL construction, envelope handling, response validation, and error handling.
- Template list rendering and apply-template behavior.
- Save-version behavior and missing session/organization guards.
- i18n parity for new dictionary branches.
- Existing Fabric interaction and review submission behavior remains stable.

Full completion requires:

- `cd backend && composer test:coverage`
- `cd backend && composer test`
- `cd backend && composer openapi:check`
- `cd frontend && pnpm test:coverage`
- `cd frontend && pnpm typecheck`
- `cd frontend && pnpm build`

## Documentation

Update `goal.md`, `docs/implementation-roadmap.md`, backend README/OpenAPI, and frontend API tests so the implemented behavior is reflected as the current contract.
