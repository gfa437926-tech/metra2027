# Flutter-only / PostgreSQL migration and cleanup audit

Audit date: 2026-12-21  
Reviewed application source checkpoint: `f80306906835431a9f74898d4de15b412cfc8545`  
Working branch: `feature/restore-scientific-workspaces-2026-12-21`  
Legacy reference repository: `gfa437926-tech/metra-old` (read-only)

## Confirmed target structure

- Flutter owns Android, iOS, desktop and Web application surfaces at `mobile/metra_mobile/`.
- ASP.NET Core 10 owns the API at `backend/Metra.Api/`.
- PostgreSQL is the target database. The Windows local trial uses direct Npgsql and a local PostgreSQL baseline.
- The separate .NET connection manager is retained because it is an independent utility requested for future host/connection switching.

## Root legacy source comparison

A Git blob SHA comparison was performed between root-level HTML/JavaScript/CSS/JSON files in `metra2027` and all tracked files in `metra-old`.

- Root legacy-format assets inspected: **84**.
- Exact byte-for-byte copies found in `metra-old`: **79**.
- Additional outdated root Supabase connection configuration: `supabase-config.js`.
- Unique/unmatched assets preserved for further review: **4** — soil-send.js, soil-validation.js, user-data.js, weather_phenomena.html.
- The exact duplicate root copies and the obsolete root Supabase configuration are removed in this cleanup commit. The `metra-old` source repository is unchanged.

## HTML files retained because they are part of the target tools

1. `mobile/metra_mobile/web/index.html` — Flutter Web host document required by Flutter's Web build.
2. `backend/Metra.ConnectionManager/wwwroot/index.html` — UI of the standalone .NET connection manager.

These are not remnants of the old Angular or static HTML application.

## Angular and GitHub Pages

- `angular-app/` has separate Angular build scripts and Supabase client authentication. It is not included in the Flutter Web, Android, iOS or Windows trial bundles.
- `.github/workflows/deploy-pages.yml` built and deployed Angular to GitHub Pages and injected `METRA_SUPABASE_URL` / `METRA_SUPABASE_ANON_KEY`. This conflicts with the chosen Flutter-only product target. The workflow is removed.
- Angular source remains temporarily as a migration reference because its registration, user, authority and report workflows need field/permission parity review. It must not be treated as a supported product app or deployed target. Delete it only after its unique workflow requirements have been mapped to Flutter or preserved in the parity register.
- The older HTML sources remain in `metra-old`; they are not changed.

## Supabase status

- Flutter `pubspec.yaml` contains no Supabase package.
- The Windows local trial selects `METRA_BACKEND_MODE=local`, removes Supabase credentials from configuration, and routes operational data services to direct PostgreSQL/Npgsql implementations.
- The .NET source still contains Supabase provider implementations and the explicit hosted mode, including legacy JWT authority behavior. It has **not** yet been removed. Removing those adapters before replacing remote identity/session validation with a reviewed PostgreSQL-backed identity provider would break hosted authentication and several endpoints.
- The `supabase/` directory contains historical migrations, while the current Windows PostgreSQL setup uses `database/local/` scripts. Historical migrations are retained for contract/data-model review and must not be applied to the local baseline.
- The root-level Supabase config file was removed. Do not copy public keys or server credentials back into source or client builds.

## Four unmatched root files

These files did not have an exact basename+blob match in `metra-old`, so they were preserved:
- `soil-send.js`
- `soil-validation.js`
- `user-data.js`
- `weather_phenomena.html`

They have now been compared with the old source and the current Flutter screens. Their distinct findings and remaining gaps are recorded below. No unsupported claim of full parity is made.

## Explicitly not changed

- No database, schema, migration, RLS, RPC, role, permission, identity or production-data changes.
- No changes to the `metra-old` repository.
- No removal of Flutter Web or Connection Manager host HTML.
- No removal of Angular feature source until unique workflows are traced and preserved in the Flutter parity register.
- PR #99 is not merged.


## Detailed review of the four retained unique files

### `soil-send.js` and `soil-validation.js`

- These are old browser-only scripts. The submission path posts directly to the Supabase `soil_temperatures` table and exposes a Supabase connection-health check. They are not imported by the Flutter application and must not be reactivated.
- The JavaScript validator contains a UTC-hour allowlist of `23, 02, 05, 08, 11, 14, 17, 20`. This is inconsistent with the original companion HTML in the read-only `metra-old` repository: `pages/soil/soil_send/soil-send.html` offers only **00, 06, 12, 18 UTC** and labels the page as four daily soil reports.
- The current Flutter `RainfallSoilLocalRules.validateSoil` also accepts only **00, 06, 12, 18**, requires responsibility confirmation, preserves `#` for unavailable measurements, and checks soil temperatures against the documented -20 to +50 range. This is the contract retained; the divergent eight-hour JavaScript list was not imported.
- The old JavaScript also contains signed-value input helpers, a `#` sentinel and temperature formatting. Those visual/input helpers are not permission to reuse its Supabase persistence or its inconsistent UTC schedule. Flutter's current soil form and local validation remain the target; server synchronization remains a separate unfinished API-contract task.

### `user-data.js`

- Loads `currentUser`, `userData`, and station fields from browser `localStorage`, then silently falls back to a guest user and a default station.
- Its fallback includes the hard-coded identity `guest-001` / `guest@weather.gov.sy` and a default Damascus station record `DAM-00`. These values are demonstration placeholders, not authenticated METRA accounts or verified station assignments.
- It must not be copied into Flutter authentication, account state, authorization or station ownership. The live .NET identity and server-authorized station directory remain the sources of truth.

### `weather_phenomena.html`

- The legacy screen creates and updates `public.weather_phenomena` through the Supabase JavaScript client. It queries this table by station, reconstructs the current user's active phenomenon, and subscribes to Supabase Realtime changes.
- Its legacy workflow includes start, stop, UI pause/resume, local-duration display, filters (all/active/ended/my/today), history cards and station-level counters.
- Important distinction: the legacy `togglePause()` handler only switches the pause button style/label and displays a notification. It does not persist a pause timestamp or pause state to the database, and it does not suspend the duration timer. It therefore is not a complete persisted pause/resume contract.
- The current PostgreSQL baseline has no approved equivalent `weather_phenomena` table or start/stop/pause transition API. No table, migration or endpoint was invented to mimic it.
- The Flutter phenomenon workspace now captures UTC start/end values into the existing station- and account-scoped protected local draft, then uses the current .NET validation/submission flow. It also opens the existing approved PostgreSQL observation archive filtered to `observationType=phenomenon`.
- The capture buttons do not submit or claim a central record. The workflow explains that the captured values remain a local draft until the existing submit action is used. Cross-midnight end capture is explicitly rejected because the current observation contract has a single phenomenon date and cannot represent a distinct end date. A sent record cannot be paused or edited later through the current API.
- The approved phenomenon archive returns only records the existing station-scoped .NET archive endpoint permits. It is not a replacement for the old station-wide aggregate counters, Realtime feed, or user-specific historical filters; those still need approved API/permission contracts.

## Validation checkpoint for this review

- Flutter implementation of the UTC draft capture and approved phenomenon archive entry is at `f80306906835431a9f74898d4de15b412cfc8545`.
- Backend build passed on this head: [run 50849803454](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803454).
- CLIMATOL fixture worker CI passed on this head: [run 50849803382](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803382).
- Windows PostgreSQL validation is still running: [run 50849803367](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803367).
- Client CI is queued/pending and has not yet executed Flutter analyze/tests for this enhancement: [run 50849803418](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803418). Do not claim the new phenomenon workflow has passed CI until that job finishes successfully.
- All four unique root files remain preserved for the moment. They are reference/audit sources, not runtime assets of the Flutter release bundle.
