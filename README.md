# METRA 2027

METRA 2027 is organized as three independently runnable applications:

| Application | Technology | Folder | Local development |
|---|---|---|---|
| Web | Angular 20 | `angular-app/` | http://localhost:4200 |
| Mobile | Flutter | `mobile/metra_mobile/` | Android / iOS device or emulator |
| Backend API | ASP.NET Core 10 / C# | `backend/Metra.Api/` | http://localhost:5000 |

## Architecture and current integration

The web, mobile, and API applications have independent build and startup lifecycles. The ASP.NET Core API is the only intended application backend and owns privileged database access.

The repository currently includes:
- Angular authentication and guards for operational routes.
- Angular daily and hourly report submission through the secured API when runtime configuration is present. Local drafts/previews remain local and are not represented as server submissions.
- Flutter API configuration validation and a configuration gate, plus a combined classic/automatic station map.
- ASP.NET Core JWT authentication, station-scoped authorization, a read-only station directory, observation submission, review queue/decision endpoints, validation, and health/readiness endpoints.
- Supabase migrations for the operational observation workflow.

**Current delivery stage: local development only.** Render and other remote application/database hosting are not part of this stage. The API currently uses the Supabase HTTP/PostgREST/RPC integration; it is not yet a direct Npgsql connection to the standalone `metra_local` PostgreSQL database. The supported integration target for preserving the current API contracts is a local Supabase stack. The `metra_local` setup scripts create a protected empty local database; application migrations are not applied automatically. Do not apply migrations or alter any existing/legacy database without explicit approval. Some weather and workflow values in the clients remain demo/sample data and are not live meteorological observations.

## Local-only integration boundary

- The preferred next integration path is a local Supabase stack so the current API/PostgREST/RPC contracts remain unchanged.
- The alternative direct Npgsql integration is a separate design decision and is not implemented by this repository change.
- No local migrations are applied by the setup scripts. Review and explicit approval are required before applying any migration, even to a new local database.
- No Render deployment, remote database connection, or legacy database mutation is authorized in this stage.

## Run only the web application

Requirements: Node.js compatible with Angular 20 and npm.

```bash
cd angular-app
npm install
npm start
```

Open http://localhost:4200. Production build: `npm run build`.

## Run only the mobile application

Requirements: Flutter stable SDK, Android Studio / Android SDK for Android, and Xcode on macOS for iOS.

Generate native platform runner folders once if they are not present:

```bash
cd mobile/metra_mobile
flutter create --platforms=android,ios .
flutter pub get
flutter run
```

On Windows or Linux, generate Android only with `flutter create --platforms=android .`. iOS builds require macOS and Xcode.

Supply the API origin at build/run time (scheme + host, optional port; do not append `/api/v1`). The Flutter client accepts HTTP only for loopback origins (`localhost`, `127.0.0.1`, or `::1`) and requires HTTPS for non-loopback origins. Angular follows the same local-only HTTP policy:

```bash
flutter run --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000
```

Use loopback only when the API is reachable from the same host namespace. `localhost` on a physical phone refers to the phone itself, not the development PC. The API client appends `/api/v1` automatically. Do not weaken HTTPS validation for non-loopback network addresses.

## Run only the backend API

Requirements: .NET 10 SDK.

```bash
cd backend/Metra.Api
dotnet restore
dotnet run
```

The launch profile listens on http://localhost:5000. Health endpoint: `GET http://localhost:5000/api/v1/health`. Readiness endpoint: `GET http://localhost:5000/api/v1/ready`. OpenAPI is available in Development at `/openapi/v1.json`.

For deployment, required environment variables, container details, and verification steps, see [Backend deployment guide](backend/DEPLOYMENT.md).

## Station data quality

A read-only audit of station coordinates is maintained in [Station coordinate completeness audit](docs/data-quality/station-coordinate-audit.md). It identifies catalogue records that remain visible in the directory but cannot yet be plotted because verified coordinates are missing.

## Data protection and configuration

- The current stage must use a locally running Supabase stack; remote Supabase projects are not configured as defaults.
- Never place the Supabase service-role key in Angular, Flutter, browser runtime configuration, source control, or client build arguments. It belongs only in the API host's secret store.
- Browser origins are configured with `Cors:AllowedOrigins` on the API host.
- Angular's checked-in runtime configuration is intentionally empty. Supply local API/Supabase URLs and the public anon/publishable key through local runtime configuration; an empty configuration leaves the client disconnected. Never add remote project credentials to source control.
- Flutter uses `METRA_API_BASE_URL` via `--dart-define`; Supabase client configuration must use a publishable/anon key only. Local HTTP is restricted to loopback origins.
- The legacy database is not a deployment target and must remain unchanged. Do not run destructive migrations or data changes against it.

## Verification status

Latest post-merge checks on 2026-11-04:
- [Backend build #773](https://github.com/gfa437926-tech/metra2027/actions/runs/41928372170) passed on commit `236a5fdbde9894bd39fa2ada1180d582d45d7362`. NuGet security restore, SQL contract checks, API build, domain/API tests, and production container build all passed.
- [Client CI #136](https://github.com/gfa437926-tech/metra2027/actions/runs/41928363331) passed on commit `8ea65082e1c85dde4b77ece039247fb89df44f78`. Angular production build, Flutter analysis, and all 13 Flutter tests passed.
- [GitHub Pages deployment #157](https://github.com/gfa437926-tech/metra2027/actions/runs/41928353967) failed closed because the repository Actions secret `METRA_API_BASE_URL` was empty. This is an environment-configuration blocker, not an Angular build failure. See [multi-environment hosting and Pages secret prerequisites](docs/deployment/MULTI-ENVIRONMENT-HOSTING.md).

A successful CI run or container publish is not the same as a live API deployment. Production readiness requires a deployed HTTPS API, configured server-side Supabase credentials and client runtime secrets, exact CORS, successful `/api/v1/health` and `/api/v1/ready` checks, and authenticated end-to-end tests. Real identity and authority-access tests, administrator onboarding, schema review/approval before applying migrations, and verified missing station coordinates remain outstanding.
