# METRA OLD → METRA 2027 Flutter parity register

**Baseline:** legacy repository `gfa437926-tech/metra-old`, default branch `main`, tree `cd96e9e3ce68b0c109b4e47815a03ac68748afad`.
**Flutter comparison:** `gfa437926-tech/metra2027`, commit `9587929e77f9921db312abab3b58414de83fef18`, app path `mobile/metra_mobile/`.
**Purpose:** prevent loss of any required legacy observation, review, reporting, or operations workflow during the Flutter rebuild.

This is a source inventory and initial parity assessment, **not** a claim that every legacy workflow has been fully inspected or migrated. The legacy repository is read-only and must not be changed.

## Product boundary

METRA is an observation-data collection, validation, review, management, and archive system. Weather forecasting is not part of the required product scope. Forecast-centre screens or menu entries must not be counted as legacy parity or as a substitute for observation/reporting workflows.

## Legacy inventory

The legacy tree contains 111 files, including 27 HTML documents (23 business entry pages plus shell/navigation and a sidebar fragment):

| Legacy area | Legacy entry pages | Flutter status at comparison commit |
|---|---|---|
| Authentication and main shell | `index.html`, `main.html`, `sidebar.html` | Authentication gate and Flutter shell exist; role-specific navigation parity still needs verification |
| Manager dashboard | `managers/manager-dashboard.html` | **Missing/partial:** Flutter home is a simple landing page, not the full manager dashboard |
| Network management | `managers/manag-net.html` | **Missing:** no equivalent complete network-management workspace identified |
| IT management | `managers/it-maneger.html` | **Missing:** no equivalent complete IT-management workspace identified |
| Telecom management | `managers/telecom-manager.html` | **Missing:** no equivalent complete telecom-management workspace identified |
| Workshop management | `managers/workshop-manager.html` | **Missing:** no equivalent complete workshop/maintenance workspace identified |
| Agricultural observations and reports | `pages/arg/send-argicultural/agricultural_reports.html` | **Partial:** agricultural catalog form exists in local-only catalog; server submission, report review, statistics, export and share parity not established |
| Daily observations | `pages/daily/daily_send/daily.html` | **Partial:** Flutter daily form and draft/submit flow exist; full field/rule/report parity still requires comparison |
| Equipment/telecom/IT fault reporting | `pages/fix/fix.html`, `pages/fix/fix-tel.html`, `pages/fix/it.html` | **Partial:** fault equipment, telecom and IT catalog forms exist locally; operational assignment, dispatch, lifecycle and reports are not equivalent yet |
| Hourly climate observations | `pages/h_climate/h_climate_send/h_climate_send.html` | **Partial:** hourly-climate catalog form exists locally; server lifecycle and report parity not established |
| Hourly observations | `pages/hourly/hourly_send/hourly_reports.html` | **Partial:** Flutter hourly form and draft/submit flow exist; full field/rule/report parity still requires comparison |
| Rainfall observations | `pages/rain/rain_send/rainfall_reports.html` | **Partial:** rainfall catalog form exists locally; server submission/review/report lifecycle not established |
| Soil observations | `pages/soil/soil_send/soil-send.html` | **Partial:** soil catalog form exists locally; server submission/review/report lifecycle not established |
| Data review shell | `view-data/rec-main.html` | **Partial:** Flutter observation review screen exists for the server queue; complete reviewer dashboard parity not established |
| Hourly report viewing | `view-data/pages/hourly_reports.html` | **Missing/partial:** Flutter reports tab currently states that operational reports are not enabled |
| Daily report viewing | `view-data/pages/daily_reports.html` | **Missing/partial:** no equivalent operational report page confirmed |
| Climate-hourly report viewing | `view-data/pages/climate_hourly_reports.html` | **Missing:** no equivalent report page confirmed |
| Agricultural report viewing | `view-data/pages/agricultural_reports.html` | **Missing:** no equivalent report page confirmed |
| Soil-temperature report viewing | `view-data/pages/soil_temperature.html` | **Missing:** no equivalent report page confirmed |
| Rainfall report viewing | `view-data/pages/rainfall_reports.html` | **Missing:** no equivalent report page confirmed |
| Phenomena report viewing | `view-data/pages/phenomena.html` | **Partial:** phenomenon capture/review exists; complete report/search/export parity not established |
| Weather analytics | `view-data/pages/weather_analytics.html` | **Missing:** no equivalent observation analytics workspace confirmed |

## Flutter capabilities confirmed at the comparison commit

- Hourly, daily, and phenomenon observation screens are present.
- Draft persistence, account/station scoping, submit identity/idempotency handling, and review queue UI are present.
- The local catalogue selector exposes agricultural, hourly-climate, rainfall, soil, equipment-fault, telecom-fault, and IT-fault form definitions.
- Local catalogue records are explicitly local-only; they are not evidence of server persistence or a completed end-to-end workflow.
- Station directory/map, station administration, authority access, registration, notifications, and settings screens exist.
- The reports destination in `MetraHome` is explicitly a placeholder saying operational reports are not enabled.
- The legacy recovery screen is not a substitute for implementing all legacy screens and workflows.



## Legacy observation form field inventory (HTML source extraction)

A first-pass control extraction was performed directly against the read-only legacy HTML files on 2026-12-07. Counts include form controls and interactive buttons in each page; they are source-control counts, not counts of meteorological data fields. Error/status elements, navigation, statistics and sharing controls are included where present, so these counts must not be interpreted as field counts.

| Legacy form | Source revision | Control elements found | Meteorological field groups confirmed in source |
|---|---|---:|---|
| Hourly | `b5a78f633a3f8456bbf20c57cac7e4889a7bc889` | 51 | UTC observation time; dry/wet temperature; station/sea-level pressure, pressure tendency and characteristic; humidity, vapour pressure, dew point and vapour-pressure difference; wind direction/speed and averages; visibility; present/past weather; precipitation; total and layered cloud amount/type/height; cloud-cover combinations; observer notes; responsibility acknowledgement |
| Daily | `5c4126b6186d9d51f14a224302fa676acdcb4a32` | 54 | report date and 24h/06UTC/18UTC period; minimum/maximum temperature; precipitation, snow depth and trace; weather phenomena checklist; evaporation; sunshine duration/percentage; maximum gust speed/direction/time; maximum/minimum humidity and times; observer notes; responsibility acknowledgement |
| Rainfall | `eca4c78e3ae9b922cd30dbe8b8a6eb83ea2e6be1` | 12 | local observation time and derived UTC; rainfall amount; snow depth; observation date; responsibility acknowledgement |
| Soil temperature | `a2c08acad658522264686c292c558b0a285dc9f2` | 26 | UTC time; soil temperatures at 5, 10, 20 and 50 cm; observer notes; responsibility confirmation |
| Hourly climate | `d86c73be1d61c840229be199d61d4fb2b49c1773` | 40 | UTC time; dry/wet temperature; relative humidity; vapour pressure; dew point; wind direction/speed and averages; total cloud cover; observer notes; responsibility acknowledgement; optional WhatsApp preview/share controls |
| Agricultural | `eef380257ec24a820190470387a3017bea7616c6` | 62 | report date; average/maximum/minimum air temperature; 2m minimum temperature; maximum/minimum soil-surface temperature; average/minimum humidity; average/minimum vapour pressure; sunshine hours; total/low cloud cover; precipitation; maximum wind speed; Class-A evaporation; 2m average wind speed; average soil temperatures at 5/10/20/50 cm; field soil temperatures at 5/10 cm; log evaporation; dew/fog/hail/sandstorm indicators |


### Initial Flutter-to-legacy field-ID comparison findings

The current Flutter catalogue source was also inspected at commit `f25039c67a7134c0e559e36bb523bbd8a9d4b21e`. It contains 36 hourly fields and 32 daily fields, matching the established catalogue counts, and the soil/rainfall arrays contain 7 entries each. However, **count equality is not field parity**. In particular, the agricultural Flutter catalogue currently has 31 entries but uses IDs such as `avgTemp` and `soilTemp`, while the legacy form uses a richer set including `avgAirTemp`, `minTemp2m`, `maxSoilSurfaceTemp`, `minSoilSurfaceTemp`, `avgSoilTemp5cm/10cm/20cm/50cm`, `fieldSoilTemp5cm/10cm`, and other distinct measurements. These are not safely interchangeable by label or count. The current hourly-climate catalogue also differs from the legacy HTML's visible control set and must be reconciled against the actual source scripts and approved server contract before it can be considered equivalent.

**Action:** keep agricultural, hourly-climate, rainfall, soil and fault catalogue entries explicitly local-only until a reviewed ID/unit/validation mapping is completed. Do not silently rename or collapse fields in a way that could lose observations. Do not submit these local-only payloads to the .NET API unless an existing approved contract explicitly supports that exact shape.

This extraction confirms important legacy behavior that must be preserved in a field-by-field migration: UTC/report-period choices, signed and missing-value encodings (including `#` and trace `T`), multi-layer cloud coding, phenomenon checklists, observation-time conversion, fixed soil depths, and responsibility acknowledgements. It does **not** yet establish every unit, validation edge case, JavaScript-derived rule, loaded external script behavior, report query, or server persistence behavior. Those require script and backend tracing before parity can be signed off.

## Current implementation checkpoint (2026-12-07)

The comparison table above is intentionally retained as the original source assessment at commit `9587929e77f9921db312abab3b58414de83fef18`; it must not be mistaken for a current completion score. Subsequent Flutter work has added account/station-scoped workspace keys, server-backed hourly/daily/phenomenon submission and review flows, secure draft/idempotency lifecycle handling, local-only catalog capture for the additional legacy form families, and removal of forecast destinations from the main navigation. The local catalogue remains explicitly non-server-persisted.

The remaining report, analytics, manager, workshop, telecom/IT operations and fault-dispatch gaps are still open until matching legacy fields, transitions, permissions, server contracts and acceptance tests are demonstrated. The current reports destination is a truthful disabled-state message, not a completed report workspace. Do not mark a legacy workflow complete based only on a landing page, local form, or placeholder.

The station/account pending-validation regression test was added to prevent a delayed local validation from writing into a changed workspace. On the latest checkpoint, Flutter static analysis passed; the serial Flutter test job and Web/Android smoke build were still running. These CI checks must finish successfully on the exact head before this checkpoint is treated as verified. An Android smoke APK built with template signing is diagnostic only and is not a production release.


### Loaded-script and operational-control trace (2026-12-07)

The HTML comparison was extended beyond static markup by resolving the scripts actually loaded by the two legacy pages. The legacy repository remains read-only.

| Workflow | Loaded first-party scripts inspected | Confirmed behavior/functions from source |
|---|---|---|
| Agricultural | `agricultural_reports.js` (`0350030f23fe0582dcdd374cc9fb1051e527cba2`), `agricultural_send.js` (`9b4b8f43c556fb5add4c1bbc6d42c876edf2f7ee`), `agricultural_validation_fix.js` (`4c13b17caf2f514249d3400d774d93fcbe446e30`), `whatsapp-share.js` (`c5bbc608d72a5694bf2f222c52d2643f72335c16`), `agricultural_stats.js` (`f4ee4f7ebb884e24e59e48b7c8513323ad08dbf4`) | User/auth and station display; input auto-formatting and field validation; local draft save/load and local backup; test-data fill; report collection and submit/retry; station/all/my report views; station search; report detail; Excel export; WhatsApp sharing; station statistics. The page's table references include `agricultural_reports` and `user_profiles`. |
| Hourly climate | `h_climate_send.js` (`d48242badb0ee48944f10c0ccdef27e9fd85f878`), `submit-handler.js` (`5dd150bbaf8c0bb46db54b77311b085ba79db595`), `h_climate_stats.js` (`ca78ad0a1f0b923b019236527752e9ef0cc8d731`) | Authentication/user display, UTC-only time handling, temperature relationship validation, numeric sanitization, submit/reset/test-data actions, WhatsApp preview/share controls, station statistics. The submit handler references `climate_reports`. |

The source HTML's concrete agricultural data input IDs are `reportDate`, `avgAirTemp`, `maxAirTemp`, `minAirTemp`, `minTemp2m`, `maxSoilSurfaceTemp`, `minSoilSurfaceTemp`, `avgHumidity`, `minHumidity`, `avgEsE`, `minEsE`, `sunshineHours`, `totalCloudCover`, `lowCloudCover`, `precipitation`, `maxWindSpeed`, `classAEvaporation`, `avgWindSpeed2m`, `avgSoilTemp5cm`, `avgSoilTemp10cm`, `avgSoilTemp20cm`, `avgSoilTemp50cm`, `fieldSoilTemp5cm`, `fieldSoilTemp10cm`, `logEvaporation`, `dew`, `fog`, `hail`, `sandstorm`, `observerNotes`, and `responsibilityAgreement`. The current Flutter agricultural catalogue uses a different naming/shape (including `currentDate`, `avgTemp` and `soilTemp`); it is not a safe one-to-one mapping.

The hourly-climate page's data IDs are `utcTime`, `dryTemp`, `wetTemp`, `relativeHumidity`, `vaporPressure`, `dewPoint`, `windDirection`, `windSpeed`, `avgWindDirection`, `avgWindSpeed`, `totalCloudCover`, `observerNotes`, and `responsibilityAgreement`. The current Flutter hourly-climate catalogue instead contains station/sea-level pressure, visibility, weather code and an observation date, and does not currently contain all of the legacy visible data controls above. This confirms a substantive parity gap, not merely a naming difference.

The legacy agricultural page exposes operational actions beyond its entry form (report browsing, station filtering, detail views, Excel export and statistics). The current Flutter local catalogue form is not equivalent to those workflows. The hourly-climate page likewise has submit, draft, preview/share and station-statistics behaviors which need explicit parity decisions and approved server contracts.

**Migration boundary:** legacy scripts directly reference legacy Supabase tables and include client-side configuration. Those table names and legacy client configuration are evidence for source tracing only; they are not approval to copy credentials, query the old database, reuse old tables, or introduce a new Flutter API contract. Do not migrate any of these writes/reads until a reviewed .NET contract and authorization model exist. No secret or key material is copied into this register.

## Required parity acceptance for each legacy workflow

A workflow is not complete merely because a similarly named screen exists. Before marking a row complete, verify:

1. Every legacy field, label, unit, code list, missing-value marker, default and conditional requirement.
2. Validation rules, cross-field constraints, date/time basis, UTC handling and reporting periods.
3. Station, observer, account and role attribution.
4. Draft, submit, retry, duplicate protection, correction, review, approval/rejection and archive transitions.
5. Search, filters, pagination, historical views, statistics, print and export outputs where present in the legacy workflow.
6. Server-side authorization and validation. Client UI visibility is not authorization.
7. Automated Flutter widget/unit tests and backend contract/integration tests for the actual workflow.
8. A staging acceptance test against a provisioned account and station, without touching legacy production data.

## Work order

- [x] Inventory the legacy repository tree and identify all 27 HTML documents and distinguish 23 business entry pages from shell/navigation and sidebar fragments.
- [x] Compare the inventory against the Flutter source tree and current navigation.
- [ ] Extract each legacy page's actual visible controls and all loaded scripts.
- [ ] Build a field-by-field mapping for hourly, daily, rainfall, soil, agricultural and hourly-climate observations.
- [ ] Build fault-management lifecycle mappings for equipment, telecom and IT.
- [ ] Implement the missing Flutter report/reviewer workspaces using existing approved server contracts only.
- [ ] Implement missing manager workspaces and role-scoped actions using existing approved contracts only.
- [ ] Add parity tests and staging acceptance evidence for every workflow.
- [x] Remove or exclude forecasting-only navigation from the METRA product scope (forecast-only destinations are excluded from the main Flutter navigation; residual source files are not counted as product parity).
- [ ] Sign off each row only after the acceptance criteria above pass.

## Safety boundaries

- Do not modify `metra-old`, its database, or its production records.
- Do not introduce schema, RLS, RPC, migration, or API contract changes without explicit approval.
- Do not invent endpoints, permission rules, data, or sample operational records.
- Keep server authorization and validation authoritative; fail closed when identity or permission context is missing.
- Keep local-only catalog storage clearly labelled until a real approved server workflow exists.


## Flutter legacy workspace index checkpoint (2026-12-08)

A new Flutter entry point is available from the app bar in the stacked change set for PR #60. It exposes the following 13 legacy destinations as navigable UI workspaces: manager dashboard, network/station management, IT management, telecom management, workshop/maintenance, hourly reports, daily reports, hourly-climate reports, agricultural reports, soil-temperature reports, rainfall reports, phenomena reports, and weather-observation analytics.

This is **navigation and UI inventory coverage only**. Each destination currently lists its source-derived functional sections and clearly states that data access/actions are disabled until a matching documented .NET contract and server-side permission check are implemented and tested. It must not be counted as completed operational parity, report delivery, or backend integration. The manager dashboards still require actual server-backed metrics and workflows; report pages still require approved query/filter/result/export contracts. No schema, RLS, RPC, migration, or legacy repository changes were made.


### Local capture workspace routing update (2026-12-08)

The Flutter legacy hub now routes the seven existing local catalogue workflows directly to their corresponding forms when a station is selected: agricultural, hourly climate, rainfall, soil temperature, equipment faults, telecom faults, and IT faults. The hub receives the active station selection from `MetraHome`; opening one of these forms without a selected station is blocked. These forms continue to use `LocalCatalogObservationRepository` and the existing station-scoped local draft mechanism. The UI explicitly states that saves are device-local and that no METRA server connection occurs.

This routing does not close field parity: the agricultural and hourly-climate field-ID mismatches described above remain open, and the fault forms do not yet have dispatch, assignment, repair, or closure workflows. No production submission or report browsing is implied.

## Legacy HTML entry-point coverage update (2026-12-08)

The legacy repository tree was enumerated at baseline `cd96e9e3ce68b0c109b4e47815a03ac68748afad`: it contains **27 HTML documents**. Three are application shell/navigation documents (`index.html`, `main.html`, `sidebar.html`); one is a rainfall sidebar fragment (`pages/rain/rain_send/sidebar.html`); the remaining 23 are feature entry pages across capture, management, review and reports. The shell and sidebar documents are not separate business workflows, but their navigation and role visibility still require parity review.

PR #60 now surfaces the seven local catalogue families plus the three existing server-backed observation forms (hourly, daily, and phenomenon) in the legacy operations hub. The two capture forms route to the existing .NET-backed Flutter screens when both a selected station and the API client are supplied; the legacy review entry routes to the existing observation-review screen. If either prerequisite is absent, the screen fails closed. This is navigation reuse of existing workflows, not a claim that every legacy field, validation rule, report, or action has been migrated.

The current hub exposes all 23 legacy business destinations: 2 existing server-backed capture forms, 7 local-only catalogue forms, 1 review workspace, 5 manager/operations workspaces, and 8 report/analysis destinations. **Exposure in the hub is not functional parity.** Manager dashboards, report queries/filters/results/exports, agricultural and hourly-climate field mapping, fault dispatch and repair lifecycle, and legacy shell role-based navigation remain open until source behavior, approved API contracts, permissions, and acceptance tests are matched.

## Flutter legacy routing increment (2026-12-08, follow-up)

The 8 legacy report/analytics destinations now open the existing typed observation-reports workspace with the corresponding category preselected (hourly, daily, hourly climate, agricultural, soil temperature, rainfall, phenomena, or climate analytics). The report workspace supports category and date-range selection but intentionally displays an unavailable state for result retrieval/export because Program.cs currently registers no reporting query endpoints. No local drafts are presented as official archived reports.

Two manager entry points now reuse existing verified .NET-backed Flutter screens:
- `managers/manag-net.html` opens the station directory (station type filters, map/list presentation, API-backed station data).
- `managers/manager-dashboard.html` opens station administration (station users, registration requests, observation review, audit log, and assignment operations) when an API client and selected station are present.

Both manager routes fail closed when required API/station context is absent. These are partial functional reuse paths, not complete parity with legacy KPI dashboards or all manager actions. The IT, telecom, and workshop manager destinations remain non-operational UI scaffolds because the current .NET API has no corresponding ticketing/dispatch/repair lifecycle endpoints. The remaining seven local catalogue forms also remain local-only pending field-ID/unit/validation reconciliation and approved server contracts.

New widget coverage includes report-category deep links and fail-closed manager navigation. CI has not yet run on the latest head; no test or build success is claimed.

## Manager and report presentation completion pass (2026-12-08)

The IT, telecom, and workshop manager destinations now render dedicated three-tab Flutter layouts matching the legacy page structure:
- **IT manager:** KPI slots, period chips, category/status breakdown sections, and a report list/filter workspace.
- **Telecom manager:** total/pending/in-progress/resolved/urgent KPI slots; device type, status, urgency, station and search filters; report detail/editor layout; JSON/device details, update notes, and export/print actions.
- **Workshop manager:** failure list, status/severity/station/date filters, urgent/recent/my-station shortcuts, repair progress, technician assignment, expected repair date, update notes, attachments, and resolve/update actions.

All live metrics are explicitly shown as unavailable placeholders (—), and data-changing or export actions remain disabled. This is a complete presentation of the major legacy manager controls, **not an operational ticket-management implementation**. The current .NET API has no ticket/incident list, create, update, assign, attachment, resolve, or delete contract. No endpoints or storage tables were invented.

The reports workspace now also carries station context, obtains the station directory through the existing approved stations API, and exposes station/date/category/search and export control surfaces. Report search/application/export remain disabled because the API has no approved reporting query contract. It does not use local draft records as report results.

The seven additional catalog forms remain device-local drafts. The operational submission endpoint explicitly accepts only `hourly`, `daily`, and `phenomenon`; server validation rejects other observation types. Therefore these seven forms cannot be safely submitted to the current API. No change was made to that contract or to the database. They must remain clearly labelled local-only until their field mappings and server-side contracts are approved and implemented.

Latest source review confirms the API currently registers observation validation/submission/review, station directory, station user/assignment/audit, registration review, and authority access endpoints only; no reporting or incident-management endpoints are registered. The PR remains unmerged and no CI run is available for this stacked draft branch.

### Additional real-data manager dashboards

The general-manager station workspace now has a station-scoped overview tab using only existing API calls for station users, registration requests, pending observation review, and audit records. Counts are derived from the actual response lengths; errors remain unavailable rather than being coerced to zero. The UI explicitly labels the scope as the selected station and does not claim network-wide totals.

The network manager now has a dedicated three-tab workspace:
- a live station-directory overview counting returned stations, demo stations, valid coordinates, and grouping by the raw station type, operational status, and approval status values returned by the API;
- the existing station directory map/list;
- a clear unavailable list for observation, incident, communications, reminder, and network activity analytics that have no corresponding approved query endpoints.

These live station metrics do not imply that the network's observation or incident dashboards are complete.

### Local fault-capture form usability correction

The equipment-fault catalogue now distinguishes the legacy equipment-failure path from the manual-measurement-fault path and applies required-field validation only to the selected mode. The equipment selector now includes the legacy sensor/instrument families, the failure timestamp and severity fields are represented, and the manual-measurement path has its own problem/date/severity requirements.

The telecom-fault catalogue now starts with a device category and conditionally validates the matching device-type/brand or tower-height fields for phone, tower, satellite, fax, computer, laptop, printer, network, or Wi-Fi. Its device and failure choices were aligned with the legacy page options. IT report filters were removed from the report-submission form because they belong to the manager/query UI, not the reporter form.

These changes improve local form usability and field coverage only. The repository still saves device-local drafts/records; it does not submit faults to the server or create a central repair ticket.

## Reporting and fault API contract design checkpoint (2026-12-09)

Added `docs/architecture/LEGACY-REPORTING-AND-OPERATIONS-API-PROPOSAL.md` as a **proposal only**. It records the currently verified API surface, the existing station permission model, candidate (not active) report/fault permission codes, proposed bounded report search/pagination and export-job contracts, and a proposed fault ticket lifecycle with explicit transition/audit requirements. It also defines the approval gates needed before implementation.

This does not create routes, DTOs, grants, database objects, RLS, RPCs, migrations, storage, or Flutter network calls. The current server remains limited to its existing observation, review, station, user, assignment, audit, registration and authority-access capabilities. All new report/incident actions remain unavailable.

### Agricultural and hourly-climate local form field correction

The Flutter agricultural catalogue now uses the 31 legacy data field IDs from the inspected source page rather than the earlier non-equivalent `currentDate`/`avgTemp`/`soilTemp` set. The hourly-climate catalogue now uses the 13 legacy visible data IDs (`utcTime`, dry/wet temperature, relative humidity, vapour pressure, dew point, wind direction/speed and averages, total cloud cover, notes and responsibility acknowledgement) rather than the unrelated station/sea-level pressure, visibility, weather-code and observation-date controls.

Added catalogue tests assert the complete field-ID sets and counts. This is local capture-field parity only: no central submission, report browsing, approval lifecycle or server persistence is implied. Units/validation and any script-derived conditions still require full source-level sign-off before a server contract is frozen.


## Soil form parity correction (2026-12-09)

The soil-temperature Flutter catalogue now follows the legacy form's seven data controls exactly: `utcTime` (00/06/12/18), `soilTemp5cm`, `soilTemp10cm`, `soilTemp20cm`, `soilTemp50cm`, `observerNotes`, and `responsibilityConfirmed`. The previous non-legacy `observationDate` and `depth5/depth10/depth20/depth50` IDs were removed. The four temperature inputs are required, accept the legacy `#` missing-value marker, and enforce the source range -20 to +50 °C. The marker is preserved as a string in local drafts and is not coerced to zero or null.

The rainfall amount and snow-depth controls also explicitly accept the legacy `#` sentinel in the shared form widget. These catalogue forms remain local-only and do not submit to the server.


## Fault form conditional UI parity (2026-12-09)

The reusable Flutter catalogue form now supports conditional field visibility and display labels that preserve underlying option values. The equipment-fault form switches between device-fault and manual-measurement branches; the device branch requires a station class and validates the selected measurement device against that class (automatic, classic, or special). The telecom-fault form displays only the selected device-category fields rather than presenting all nine device forms simultaneously. These are still local-only forms: file attachments and central incident submission/assignment/repair remain unavailable until approved contracts and storage permissions exist.


### Stacked Flutter CI trigger (2026-12-09)

The client workflow's pull-request target-branch filter was extended on the PR #59 base branch to include `feature/flutter-observation-reports-ui`, so the stacked PR #60 can receive the normal Flutter analyze/test and Web/Android/iOS validation when its head is updated. No workflow dispatch or test result is assumed; check the exact PR head's Actions runs before accepting the release candidate.


## IT reporter form legacy field reconciliation (2026-12-09)

The Flutter IT reporter form was reconciled against the checked-in `it-form-handler.js` and `it.html` sources:

- The affected-field selector now changes its options according to the selected bulletin, using the five field lists actually present in the legacy handler (synoptic, daily climate, agricultural, soil temperature, and monthly agricultural).
- The legacy HTML offers a sixth option, `ساعي مناخي`, but the legacy handler contains no corresponding field list. Flutter therefore fails closed for this selection instead of inventing field names or accepting an arbitrary value.
- The eight legacy problem categories now render the exact legacy detail controls: `correctFieldName`; `minValue` + `maxValue`; `correctUnit`; `inputMask`; `missingConditions`; `extraFieldDetails`; `missingFieldDetails`; and `otherProblemDetails`.
- Local validation now checks the legacy phone format (`09XXXXXXXX`), reporter name/position minimum lengths, description minimum length, and the category-specific detail minimum lengths. Numeric minimum/maximum values are parsed as numbers.
- Added widget and repository tests for dependent bulletin options, hidden stale values, unsupported bulletin handling, exact detail-field IDs, minimum lengths, and phone formatting.

This closes a verified Flutter-side field-mapping gap only. The IT form remains a local draft workflow; no WhatsApp automation, server ticket API, central persistence, attachment upload, or manager-side ticket lifecycle is claimed.


The IT affected-field selector also displays the legacy element code alongside each option (including the explicit “without code” entries). The stored selection remains the original field name; the code is presentation metadata and is not substituted into the submitted/draft value.
