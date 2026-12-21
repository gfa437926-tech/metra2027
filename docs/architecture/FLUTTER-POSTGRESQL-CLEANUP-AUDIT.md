# Flutter-only / PostgreSQL migration and cleanup audit

Audit date: 2026-12-21  
Reviewed application source checkpoint: `df7117d0128ff8d7f0b7708a481d0e92b5919823`  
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

They require comparison against the Flutter soil and phenomena workspaces before deletion. No unsupported claim of migration parity is made.

## Explicitly not changed

- No database, schema, migration, RLS, RPC, role, permission, identity or production-data changes.
- No changes to the `metra-old` repository.
- No removal of Flutter Web or Connection Manager host HTML.
- No removal of Angular feature source until unique workflows are traced and preserved in the Flutter parity register.
- PR #99 is not merged.
