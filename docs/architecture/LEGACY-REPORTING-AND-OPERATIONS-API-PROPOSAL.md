# Legacy reporting and operations API contract proposal

Status: **design proposal only — not implemented or approved**  
Scope: Flutter parity for legacy manager dashboards, report search/results/export, and the seven additional capture families.  
Safety: this document does not authorize API, database, RLS, RPC, migration, Supabase, or production changes.

## 1. Verified current server boundary

The current `.NET` API registers these relevant capabilities:

| Existing capability | Current route / permission | Notes |
|---|---|---|
| Submit observation | `POST /api/v1/stations/{stationId}/observations` / `observation.create` | Guard accepts only `hourly`, `daily`, `phenomenon`; idempotency key required |
| Review queue | `GET /api/v1/stations/{stationId}/observations` / `observation.review`, `observation.approve`, or `observation.return_for_correction` | Submitted records only |
| Decide observation | `POST /api/v1/stations/{stationId}/observations/{observationId}/decision` / decision-specific permission | Approve or return for correction |
| Station directory | `GET /api/v1/stations` | Read-only directory; excludes demo records |
| Station users | `GET /api/v1/stations/{stationId}/users` / `users.station.view` | Station-scoped |
| Station audit | `GET /api/v1/stations/{stationId}/audit-log` / `users.station.view` | Station-scoped |
| Station assignments | `/api/v1/stations/{stationId}/assignments...` / `users.station.manage` | Existing assignment lifecycle |

The API applies authenticated-user fallback authorization. Station permission checks are performed server-side through the authorization service and fail closed if the authorization provider is unavailable. The UI must never infer a user's permissions from a role label or hide/show a button as a substitute for server authorization.

**Not currently registered:** report search/results, report aggregates, report export jobs, fault/incident create/list/detail/update/assign/resolve/close, attachment upload/download, IT asset ticketing, telecom incident workflows, and workshop repair workflows.

## 2. Permission model — proposed codes, not active grants

Use the existing station-scoped permission evaluator. The following codes are candidates for review by the METRA product/security owner and database authorization owner; they are not asserted to exist in the permission catalogue:

| Candidate permission | Intended scope |
|---|---|
| `report.view` | Read reports for a station the actor is authorized to inspect |
| `report.export` | Generate/download report exports |
| `report.analytics.view` | Read station/network aggregates, subject to explicit scope |
| `fault.report.create` | Submit a fault/incident report |
| `fault.report.view` | Read permitted fault reports |
| `fault.report.assign` | Assign/reassign an authorized technician or workgroup |
| `fault.report.update` | Add progress notes and update permitted fields |
| `fault.report.resolve` | Mark work completed with resolution evidence |
| `fault.report.close` | Close/reopen a report under the approved transition policy |
| `fault.report.manage` | Manage configuration/queues only if a distinct admin workflow is approved |

Do not assume “general manager”, “IT manager”, “telecom manager”, “workshop manager”, “station supervisor”, or “observer” automatically maps to any candidate permission. The authority owner must approve role-to-permission grants, scope (station vs authority/network), delegation, validity windows, separation of duties, and audit requirements. Network-wide access must be an explicit authority-scope decision, not achieved by omitting `stationId`.

## 3. Proposed report query contract

Suggested read-only resource:

`GET /api/v1/stations/{stationId}/reports`

Proposed query parameters:
- `type`: allow-listed observation/report type, never arbitrary table name.
- `from`, `to`: ISO-8601 instants; server validates order and maximum range.
- `status`: allow-listed lifecycle status.
- `search`: bounded text search over explicitly approved station code, report ID and notes fields.
- `cursor` and `limit`: stable cursor pagination; bounded page size.
- Type-specific filters: UTC hour, rainfall band, soil depth, phenomenon type/severity, agricultural variable, or comparison station IDs only when the selected type supports them.

Proposed response envelope:
- `items`: records with stable ID, station identity, type, observed/submitted/decided timestamps, status, observer identity projection, and approved type-specific payload.
- `nextCursor`: opaque cursor or null.
- `appliedFilters`: normalized server-applied filters.
- `total`: omitted unless the server can provide a bounded, authorized exact count.

The response must not leak private user fields, internal service credentials, hidden station membership, or records outside the actor's authorized scope. Sorting must be deterministic (timestamp plus stable ID). The server must validate type/filter combinations and reject unknown filters instead of silently ignoring them.

### Proposed aggregate contract

`GET /api/v1/stations/{stationId}/reports/summary`

Only expose aggregates with a documented definition, time zone, missing-data policy, units, station scope, and minimum sample threshold. The network/authority variant must use an explicit authority identifier and an authority-scope permission check. Never calculate or label a station-only response as a network KPI.

### Proposed export contract

`POST /api/v1/stations/{stationId}/report-exports` creates an export job; `GET /api/v1/stations/{stationId}/report-exports/{jobId}` reads job status; a separate authorized download action returns a short-lived download stream/URL.

Export jobs must bind the normalized filters, actor, station/authority scope, format, creation time and expiry. Export must re-run authorization at job creation and download. No export endpoint should return arbitrary storage paths or permanent public URLs.

## 4. Proposed fault / incident lifecycle contract

Suggested resources (all pending review):
- `POST /api/v1/stations/{stationId}/fault-reports`
- `GET /api/v1/stations/{stationId}/fault-reports`
- `GET /api/v1/stations/{stationId}/fault-reports/{reportId}`
- `PATCH /api/v1/stations/{stationId}/fault-reports/{reportId}`
- `POST /api/v1/stations/{stationId}/fault-reports/{reportId}/assignments`
- `POST /api/v1/stations/{stationId}/fault-reports/{reportId}/transitions`
- `POST /api/v1/stations/{stationId}/fault-reports/{reportId}/attachments`

The exact route shape is a proposal, not an implementation instruction.

Minimum lifecycle states to validate with operations owners: `submitted`, `triaged`, `assigned`, `in_progress`, `waiting_for_parts`, `resolved`, `closed`, `reopened`, `rejected`. Do not implement this list as final until the legacy JavaScript transitions and current operational policy are fully traced.

Every state transition must be an explicit command with expected current state/version, actor, timestamp, reason/note where required, and server-side permission check. Reject invalid transitions with conflict responses. Preserve append-only event history for assignment, reassignment, progress, attachment, resolution, closure and reopening. Submission and retry must be idempotent. A technician assignment must verify active account, eligible membership, station/authority scope and assignment validity on the server.

### Legacy capture families

The seven additional local forms are not one interchangeable payload. The proposed server contract must use a reviewed discriminator and versioned field schema for each:
1. agricultural observation;
2. hourly climate observation;
3. rainfall observation;
4. soil-temperature observation;
5. equipment fault / manual-measurement fault;
6. telecom/device fault;
7. IT fault.

Agricultural and hourly-climate field-ID/unit mappings are known to differ from the current Flutter catalog and must be reconciled against legacy loaded scripts before any request schema is frozen. Do not accept arbitrary JSON and treat it as validated domain data. Each family needs server validation, attribution, idempotency, draft/submit semantics, correction/review/approval rules, and tests.

## 5. Search, review and audit requirements

- Search results are always station/authority scoped on the server; client-provided station IDs are not proof of access.
- Require bounded date ranges, bounded search strings, bounded page sizes and allow-listed filters.
- Use stable cursor pagination; do not fetch the full historical dataset into Flutter.
- Return normalized lifecycle state and server timestamps; do not derive approval from a local flag.
- Record who submitted, reviewed, approved, returned, assigned, changed, resolved and closed each record.
- For corrections, retain the original submitted version and a version/change trail; do not overwrite the audit history.
- Exports and aggregate queries must apply the same row-level scope and permission rules as interactive search.
- Fail closed on authorization timeout, malformed authorization response, missing identity, unavailable persistence or unsupported filter combinations.

## 6. Approval gates before implementation

1. Product owner approves the workflows and exact parity scope against the 23 legacy business pages.
2. Operations owners validate fault categories, fields, statuses, transition graph, technician eligibility and closure evidence.
3. Security/authority owner approves permission codes, role grants, station/authority scope and separation of duties.
4. Data owner approves canonical field IDs, units, missing-value encoding, retention and data ownership for all seven capture families.
5. Backend owner approves request/response schemas, pagination, idempotency, error semantics and versioning.
6. Database owner separately approves any required schema/RLS/RPC/migration work.
7. Backend and Flutter contract tests, negative authorization tests, staging workflow acceptance and export checks pass.
8. Only then can local-only forms be replaced by real server submission and manager/report controls be enabled.

## 7. Explicitly not implemented by this document

No API routes, DTOs, service registrations, permission grants, database objects, RLS policies, RPCs, migrations, storage buckets, fake rows, or Flutter network calls are added by this proposal. The seven local catalogue forms remain local-only. The report search/results/export controls and incident actions remain disabled until the approval gates are satisfied.
## 8. Confirmed daily report-mode contract gap

A read-only comparison against gfa437926-tech/metra-old confirms that the legacy daily form has **one mutually exclusive report-mode control**, not three independent select fields:
- `24h` — daily summary for the previous day;
- `06utc` — 06 UTC report;
- `18utc` — 18 UTC report.

The legacy `pages/daily/daily_send/daily_fields_control.js` hides the weather-phenomena, evaporation/sunshine, wind and humidity sections for the 06/18 UTC modes, disables those controls, and marks them not required. Its informational text states that 06/18 UTC reports enter temperatures and precipitation only.

The current Flutter daily catalogue instead contains three separate choice fields (`report24h`, `report06UTC`, `report18UTC`) with no verified options. The current `.NET` `DailyObservationValidator.RequiredFields` is a fixed set that includes the 24-hour fields (evaporation, sunshine, wind gust and humidity values) and has no report-mode parameter in its current validation contract. Therefore merely adding the legacy radio values in Flutter would still not make 06/18 UTC submissions valid end-to-end.

**Required before implementation:** backend/product owners must approve a versioned daily report-mode contract, including the canonical payload key/value, per-mode required fields, field visibility/clearing rules, and API validation behavior. Then Flutter can model a single exclusive mode control and add mode-specific widget/API contract tests. Until that approval, keep the unsupported mode selection fail-closed rather than accepting a misleading payload.

Evidence paths in the legacy reference repository (read-only):
- `pages/daily/daily_send/daily.html` — radio group `reportType` with values `24h`, `06utc`, `18utc`.
- `pages/daily/daily_send/daily_fields_control.js` — mode-specific field visibility and required-state behavior.
Current implementation evidence:
- `backend/Metra.Api/Domain/Observations/DailyObservationValidator.cs` — fixed `RequiredFields` set without report mode.
- `mobile/metra_mobile/lib/core/catalog/observation_field_catalogs.dart` — three empty daily choice fields.
