# METRA 2027 — Flutter screen and workflow traceability baseline

Last reviewed: 2026-11-11T15:02:47.370Z
Repository: `gfa437926-tech/metra2027`
Branch: `main`
Review type: static source/document inspection only; no Flutter or API test execution is claimed.

## Status vocabulary

- **Implemented (partial)**: a real screen or client flow exists, but acceptance criteria, API coverage, or end-to-end verification remain incomplete.
- **Placeholder**: the route or visible screen exists but does not deliver the operational workflow.
- **Not found in reviewed Flutter source**: no corresponding feature screen was found in the inspected Flutter files; this is not a claim that no related backend or legacy source exists.
- **Blocked on requirements**: exact fields, states, scientific rules, or acceptance criteria cannot be finalized until authoritative source files are reviewed.

## Verified Flutter baseline

| Area | Current source evidence | Current status | Remaining work / acceptance gate |
|---|---|---|---|
| App bootstrap and configuration | `lib/main.dart`, `lib/api_config.dart` | Implemented (partial) | Verify all build flavors, configuration validation, platform builds and release setup. |
| Secure auth session | `lib/core/auth/metra_auth.dart` | Implemented (partial) | Complete account lifecycle, recovery, registration and approval states; verify refresh/revocation and platform storage behavior. |
| Login | `MetraLoginScreen` in `metra_auth.dart` | Implemented (partial) | Match authoritative design and requirements; add recovery and user-facing account-state handling. |
| Registration / approval | API and policy references exist; no corresponding Flutter workflow in reviewed auth screen | Not found in reviewed Flutter source | Build registration request, pending status, two-stage approval visibility and station assignment journey after requirement mapping. |
| Main navigation shell | `lib/features/home/metra_home.dart` | Implemented (partial) | Replace limited five-destination shell with role-aware navigation driven by server access context; keep one shell and no duplicate sidebar. |
| Home dashboard | `_HomeOverview` in `metra_home.dart` | Implemented (partial) | Add only source-backed operational KPIs, status, alerts and role-specific actions. |
| Station catalogue | `lib/features/stations/station_directory_screen.dart` | Implemented (partial) | Verify full catalogue metadata, search, pagination, detail, elevation, coordinate provenance/history, approvals and station-scoped actions. |
| Station map | `StationDirectoryScreen._map` | Implemented (partial) | Verify map UX, clustering/performance, tile policy, coordinate quality and accessibility. |
| Observation review | `lib/features/observations/observation_review_screen.dart` | Implemented (partial) | Confirm full detail/field differences, lifecycle, review permissions, decision history and immutable audit evidence. |
| Hourly observation entry | No entry screen found in reviewed Flutter feature files | Not found in reviewed Flutter source; blocked on requirements | Extract every field, unit, precision, missing marker, UTC/local mapping, psychrometric rules, validation and submission lifecycle from authoritative sources. |
| Daily observation entry/reports | No dedicated Flutter feature screen found | Not found in reviewed Flutter source; blocked on requirements | Extract field map, date/time rules, aggregation definitions, filters and exports. |
| Weather phenomena | No dedicated Flutter feature screen found | Not found in reviewed Flutter source; blocked on requirements | Identify phenomenon codes, severity, timing, location, validation and approval rules. |
| Rainfall / precipitation | No dedicated Flutter feature screen found | Not found in reviewed Flutter source; blocked on requirements | Identify gauge/manual/automatic sources, units, accumulation periods, quality rules and reporting. |
| Climate hourly / climate reports | No dedicated Flutter feature screen found | Not found in reviewed Flutter source; blocked on requirements | Extract variables, period definitions, climatological calculations, quality rules and exports. |
| Agricultural observations | No dedicated Flutter feature screen found | Not found in reviewed Flutter source; blocked on requirements | Map all agricultural variables, units, precision, validation and source workflows. |
| Soil temperature | No dedicated Flutter feature screen found | Not found in reviewed Flutter source; blocked on requirements | Map depths, sensor/manual sources, time series, validation and reports. |
| Forecast-centre workspace | No dedicated Flutter feature screen found | Not found in reviewed Flutter source | Design station/region comparisons by verified coordinates/elevation; show live values only with source, timestamp, quality and stale status; bulletin details/revisions. |
| Electronic meteorological audit | No dedicated Flutter feature screen found; existing station audit is a distinct backend capability | Not found in reviewed Flutter source | Build audit work queue, record detail, field-level differences, evidence and server-authorized decisions; preserve append-only history. |
| AI intelligence workspace | No dedicated Flutter feature screen found | Not found in reviewed Flutter source | Define approved data scope, provenance, model identity, uncertainty, redaction, human review and backend AI gateway before UI integration. |
| Climatol homogenization | No dedicated Flutter feature screen found | Not found in reviewed Flutter source | Build job configuration/status/results/diagnostics/report UI around isolated server-side jobs; preserve raw series unchanged. |
| Reports and analytics | Placeholder `_InformationPage` in `metra_home.dart` | Placeholder | Implement role-scoped filters, reconciled aggregations, PDF/Excel and export tests against approved data contracts. |
| Account settings | Basic account identity and sign-out in `metra_home.dart` | Implemented (partial) | Profile, security/session controls and approved account lifecycle features. |
| Offline / sync experience | Not established by reviewed screen code | Blocked on requirements and architecture | Define safe draft persistence, conflict resolution, idempotent retries and device data protection before adding offline writes. |

## API capabilities observed in the reviewed client

The current `MetraApiClient` exposes:
- Station directory reads with pagination and optional station-type filtering.
- Station directory pagination helper.
- Station observation review queue read.
- Observation approve / return-for-correction decision.
- Observation submission with an idempotency key and UTC timestamp conversion.

These methods do **not** establish complete coverage for every METRA workflow. API contracts, domain rules, permissions and database support must be traced per screen before a feature is marked complete.

## Cross-cutting requirements for every operational screen

1. Arabic RTL labels and consistent design tokens; one shared application shell.
2. Explicit loading, empty, error, offline, validation, forbidden and stale-data states.
3. Server-authoritative user identity, roles, station scope and permissions.
4. No direct client writes to privileged operational tables; use the ASP.NET Core API.
5. No service-role secret in mobile source, build artifacts or client logs.
6. Every weather value must identify source, station/region, observation/valid time, unit and quality where applicable.
7. Distinguish observations, numerical forecasts, derived calculations and AI interpretations.
8. No fabricated measurements, coordinates, elevations, approval states or bulletin content.
9. Preserve immutable audit history and source observations.
10. Tests must cover widget behavior, API contract, permission boundaries, validation and end-to-end workflow.

## Requirements-source blocker

The repository contains `10-5-2026 برنامج ادارة البيانات الجوية مع الربط على.rar` (629,492 bytes). The available GitHub file retrieval path cannot decode this binary RAR archive as UTF-8; the archive contents have not been inspected. The complete requirements traceability matrix remains provisional until the archive is extracted and its documents/screenshots are indexed. No requirements are inferred from the archive filename.

## Work log

- Task: **FLT-001** — requirements and Flutter screen traceability baseline.
- Status: **In progress / blocked** on binary archive inspection and full legacy source indexing.
- Review timestamp (UTC): `2026-11-11T15:02:47.370Z`.
- Evidence reviewed: current Flutter bootstrap, auth, home shell, station directory, observation review, API client, Flutter test source, workflow inventory, role-permission matrix and API deployment guide.
- Tests executed in this round: **none**. This was a static inspection; no `flutter analyze`, `flutter test`, .NET tests or live API checks are claimed.
- Database changes: **none**.
- Flutter implementation changes: **none in this inventory-only round**.
- Next: complete authoritative requirements extraction, then implement the Flutter shared navigation/access context and one complete observation workflow end-to-end with tests before expanding to the remaining modules.


---

## 2026-12-13 implementation addendum — Flutter legacy and department workspaces

This addendum supersedes older "not found" statements above where current source now contains the named Flutter screens. It is a source-level inventory; it does not claim that every screen is backed by a live operational API.

### Current Flutter interface inventory

The operations directory in `mobile/metra_mobile/lib/features/legacy/legacy_operations_hub_screen.dart` currently registers **36 modules**:

| Area | Flutter interfaces |
|---|---|
| Core observations | Hourly observation, daily observation, phenomenon registration, incoming-observation review |
| Local observation catalogues | Agricultural, hourly climate, rainfall, soil temperature, local record archive |
| Fault reporting | Observation equipment faults, telecom faults, IT faults |
| Department and management | General manager, network/stations administration, IT manager, telecom manager, workshop/maintenance manager |
| Requested role workspaces | General auditor, station chief, observation division manager, climate division manager, system/permissions manager, communications/FTN manager, network division chief, observation-equipment fault management |
| Reports and analysis | Hourly, daily, climate-hourly, agricultural, soil temperature, rainfall, phenomena reports, climate analytics |
| Other workspaces | Forecast-centre/station comparison, authority access review |

### Implementation evidence and limits

- Department workspaces use `features/workspaces/department_workspace_screen.dart` and provide overview, workflow, and governance tabs.
- The directory supports text search and category filters; the displayed count is derived from the module inventory.
- Department screens intentionally show a contract/permission gate. Their workflow descriptions are UI structure, not live queue data, role grants, or executable operations.
- Existing station administration, authority access, station directory, forecast comparison, observation review, and observation entry screens are distinct feature screens; their real API coverage must be assessed individually.
- The local agricultural, climate-hourly, rainfall, soil and equipment/telecom/IT fault catalogue forms are device-local where their current source says so. They must not be described as centrally submitted or synchronized.
- CLIMATOL screens prepare and inspect job drafts; they do not by themselves prove that the R homogenization engine is executing.
- No new API endpoint, database table, migration, RLS policy, RPC, role grant, or seeded identity/station was introduced by the role-workspace UI additions.

### Current verification gate

The latest source revision in this addendum adds the network division chief and observation-equipment fault management workspaces. The associated Flutter analyze/test, Web/Android, iOS unsigned, backend and PostgreSQL workflow results must be taken from the Actions run for the exact commit under review. Do not carry forward a result from a previous commit. Windows PostgreSQL setup-script CI is not equivalent to running the local PostgreSQL/API/Flutter acceptance flow on the user's workstation.

- PR: `#78` (draft/open; not merged).
- Branch: `fix/flutter-ci-regressions-2026-12-12`.
- Database and authorization changes: none.
- Operational acceptance: pending local PostgreSQL + API + Flutter trial, with an existing authorized account and approved station.


### Workshop and maintenance manager UI expansion (2026-12-13)

The existing `workshop_manager` workspace has been expanded with maintenance-specific workflow fields:
- Equipment/asset identity and station location.
- Maintenance order/reference.
- Preventive, corrective, emergency, and calibration/inspection maintenance types.
- Spare parts and materials required.
- Post-repair / calibration test result.
- Maintenance lifecycle statuses: request, inspection, waiting for part, repair, post-repair test, returned to service, out of service.
- Priority choices include scheduled, normal, urgent, and critical impact on observations.
- Dashboard labels distinguish completed maintenance work, equipment out of service, spare-part needs, and preventive maintenance.

All controls that would read or change central incident/maintenance records remain disabled until an approved API contract and server-enforced permissions exist. These fields are UI readiness only; no central maintenance records are created, edited, or represented as live.


### FTN fault intake and catalogue coverage (2026-12-13)

The Flutter operations hub now has a dedicated **FTN transfer fault intake** entry in addition to the general communications fault form and the FTN communications manager workspace. Its local form catalogue covers station/link reference, send/receive direction, file/message reference, last successful UTC transfer, delay/rejection description, system error, impact on bulletin delivery, and reporter notes.

The module reuses the existing `CatalogFormType.faultTelecom` local catalogue path. This is not a newly invented server endpoint and does not create a central FTN incident. Central submission, FTN queue reads, retry/reprocess actions, and delivery acknowledgements remain unavailable until approved server contracts and permissions are implemented.

The operations hub inventory is now **36 modules**. The widget inventory test asserts the dedicated FTN entry and updated total. This count is navigation inventory only, not a claim that all modules have live backend integrations.


### Dedicated FTN communications workspace (2026-12-13)

The FTN manager route now opens a dedicated four-tab workspace rather than the generic department shell:
- Overview and transfer lifecycle.
- Send/receive queues and file-reference filters.
- Link readiness and diagnostic fields.
- Authorization, retry/reprocess safeguards, and audit requirements.

All queue values are explicitly unavailable and all operational actions remain absent/disabled until a reviewed API contract, monitoring source, and server-side authorization checks exist. The screen does not run network probes, resend files, or fabricate transfer states.


### FTN-specific fault form fields (2026-12-13)

The local communications fault catalogue now includes a conditional **FTN / نقل ملفات** category with dedicated fields for station/link code, transfer direction, file/bulletin type, message/file reference, last successful transfer UTC, failure type, system error code/message, and operational impact on bulletin delivery. The existing Wi-Fi brand field is retained. The catalogue integrity test continues to enforce unique field IDs and valid conditional dependencies.

These values are stored only through the existing device-local catalogue workflow. This does not add or imply a central incident endpoint, FTN queue API, or remote retry operation.


### Requested interface coverage matrix (2026-12-13)

| Requested area | Flutter entry / screen | Current execution boundary |
|---|---|---|
| Hourly and daily observations | HourlyObservationScreen / DailyObservationScreen | Existing server API path; server validation remains authoritative |
| Phenomena | PhenomenonObservationScreen | Existing server observation path |
| Rainfall, soil, agriculture, hourly climate | CatalogObservationScreen via local catalog | Device-local drafts/records; no central submit claim |
| Observation equipment faults | Equipment fault catalogue + equipment-fault department workspace | Local fault capture; central incident workflow unavailable |
| Communications faults | Telecom fault catalogue | Device-local capture |
| FTN transfer faults | Dedicated FTN category in telecom fault catalogue | Device-local capture with FTN-specific conditional fields |
| IT faults | IT fault catalogue | Device-local capture |
| General manager | StationAdministrationScreen (users, registration requests, observation queue, audit) | Uses existing API methods and server authorization |
| Station chief / general auditor | RoleDepartmentWorkspaceScreen with role-specific responsibilities, workflow and governance | UI workflow shell; central data/actions gated |
| Network division chief | RoleDepartmentWorkspaceScreen with network-specific workflow and governance | UI workflow shell; no invented monitoring source |
| Observation manager / climate manager / system manager | RoleDepartmentWorkspaceScreen with role-specific responsibilities, workflow and governance | UI workflow shell; central data/actions gated |
| FTN manager | FtnCommunicationsWorkspaceScreen (overview, queues, links, governance) | Dedicated UI; queue/diagnostics/retry remain gated |
| Network department | Existing station directory/network manager | Existing station-directory API |
| Communications / IT / workshop | SpecializedDepartmentWorkspaceScreen with four department tabs | Department-specific workflow shells; central incident API unavailable |
| Observation, climate, agriculture, rainfall, soil, phenomena, climate analysis reports | ObservationReportsScreen | Device-local reports for rainfall/soil/agriculture/hourly climate; central report queries remain unavailable where no approved contract exists |
| Station directory | Station directory screen | Existing station-directory API |
| Forecast-centre comparison | ForecastCentreScreen | Existing forecast-centre catalogue/distance source |
| Authority access review | AuthorityAccessScreen | Existing authority API and server-side permission checks |
| Local records | LocalCatalogRecordsScreen | Account- and station-scoped device-local records |

The operations hub contains 36 navigation modules. This matrix distinguishes screen coverage from operational backend coverage; it must not be interpreted as proof that all listed workflows are centrally connected or production-ready.

### Specialized department workspaces (2026-12-13)

The previous shared manager shell has been replaced for three departments with dedicated four-tab workspaces:

- **Information Technology:** device/workstation support, software and systems, account/access incidents, network/data problems, service continuity, and an explicit incident-resolution lifecycle.
- **Communications:** station links, communication media, bulletin/file transfer, escalation/restoration, and link-quality evidence requirements. FTN transfer management remains in its separate dedicated workspace.
- **Workshop and Maintenance:** maintenance orders, preventive schedules, calibration, spare parts, equipment readiness, and post-repair return-to-service lifecycle.

These screens are department-specific workflow maps, not live incident management. They intentionally do not fabricate queues, assignment, technician identities, stock counts, link status, SLA metrics, or repair progress. Reading central incidents, assigning work, changing statuses, exporting, and closing records remain disabled until reviewed API contracts and server-enforced authorization are available.

### Role-specific leadership and assurance workspaces (2026-12-13)

The auditor, station chief, observation division manager, climate division manager, system/authority manager, network chief, and observation-equipment fault workspaces now have role-specific responsibility areas, workflow stages, and governance controls. Each uses a four-tab layout (home, role responsibilities, workflow, governance) and explicitly distinguishes its target workflow from live server data.

No live review queue, station KPI, climate result, system permission, network health metric, or equipment repair status is fabricated. Central decisions, access changes, assignment, approvals, and exports remain server-authorized operations and are unavailable until the relevant API contract and permission checks are reviewed and implemented.

### Inventory correction and routing verification (2026-12-13)

The current operations hub source registers **36 modules** (not 35). Widget inventory tests assert all 36 module titles. The seven leadership/assurance roles are routed to RoleDepartmentWorkspaceScreen; IT, communications, and workshop managers are routed to SpecializedDepartmentWorkspaceScreen; FTN management uses its dedicated workspace. The general manager route opens StationAdministrationScreen, while the network/stations route opens the API-backed station directory manager.

This is a routing and interface-coverage confirmation only. It does not upgrade any UI-only module into a server-backed workflow or imply local Windows end-to-end acceptance.


### CLIMATOL executable worker foundation (2026-12-13)

The repository now contains `services/climatol-worker/run_climatol.R`, a local command-line worker pinned to CRAN climatol 4.5-0. It validates a constrained manifest, stages native `.dat/.est` files in a separate empty output directory, runs `climatol::homogen(test="snht")`, verifies temporal frequency from engine output metadata, and records SHA-256 provenance for source and generated files. It verifies staged-copy hashes and checks that source files remain unchanged during execution. Results are marked for human review; the worker never publishes corrected observations.

Automated Linux and Windows jobs execute the package's published example fixture and negative frequency-mismatch test. Passing those jobs establishes worker invocation and output-path behavior only; it does not validate METRA station exports, reference-station selection, scientific acceptance, production resource isolation, or a complete job lifecycle.

The worker is not yet registered as a METRA API service and is not called by Flutter. There is no approved job queue, export adapter, durable job/result storage, review/acceptance endpoint, or permission model for this integration. The CLIMATOL UI therefore remains a job-draft/inspection interface, not an end-to-end operational homogenization workflow. No database or authorization changes were made by this worker foundation.

### General director executive workspace (2026-12-13)

The `لوحة المدير العام` module now routes to `GeneralDirectorWorkspaceScreen`, a dedicated cross-sector executive view with four tabs: executive overview, sector responsibilities, indicators/reports, and governance. It is intentionally separate from `StationAdministrationScreen`, which is station-scoped and must not be presented as a national/general director dashboard. Executive totals, alerts, rankings, assignments, approvals, and exports remain gated until an approved multi-station API contract and server authorization are available. The widget test verifies this routing and the honest unavailable state.
