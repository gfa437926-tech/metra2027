# METRA 2027

METRA 2027 is an observation and monitoring platform. It records, validates, reviews, manages and archives meteorological observations; it is not a forecasting product.

## Target architecture

| Layer | Technology | Source |
|---|---|---|
| Mobile | Flutter | `mobile/metra_mobile/` |
| Desktop | Flutter | `mobile/metra_mobile/` |
| Web | Flutter Web | `mobile/metra_mobile/web/` |
| iOS | Flutter | `mobile/metra_mobile/` |
| Backend API | ASP.NET Core 10 / .NET | `backend/Metra.Api/` |
| Database | PostgreSQL | `database/local/` and Windows trial setup |
| Connection manager | .NET 10 standalone utility | `backend/Metra.ConnectionManager/` |

The supported local technical-trial path installs an isolated PostgreSQL 17.12 instance and the .NET API on Windows. An Android 5+ Debug APK can connect to the PC API over an explicitly authorized USB ADB reverse tunnel. PostgreSQL and database credentials stay on the PC; the API remains loopback-only.

## Build and validation

The main Flutter application is under `mobile/metra_mobile/`. CI validates Flutter analysis/tests, Android API 24+ builds, Android 5.0/API 21 compatibility, Flutter Web, iOS unsigned validation, Windows desktop validation, and the Windows PostgreSQL/.NET trial package.

Latest full validation checkpoint: `2a56f71f83f3028acf9091f472bc9e44cd99fe2c` — 434 Flutter tests passed and all Client CI jobs passed. See [Client CI](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459).

Latest unified Windows local-trial bundle: [download from GitHub Actions](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459/artifacts/17456624064). It contains the Flutter Windows desktop output, self-contained Windows x64 .NET API, PostgreSQL installer/bootstrap payload, and Android 5+ USB Debug APK with integrity manifest. It is unsigned and for controlled technical evaluation only; artifact expiry is 2027-01-04.

## Local architecture notes

- Flutter has no Supabase runtime package. Its operational data access is through the .NET API.
- The Windows trial selects `METRA_BACKEND_MODE=local` and direct Npgsql/PostgreSQL services. The database setup path uses the checked-in local baseline; it does not apply the historical Supabase migration directory.
- The .NET solution still contains legacy Supabase provider/authentication adapters behind an explicit non-local backend mode. They are not selected by the current local PostgreSQL trial. A full PostgreSQL-only remote identity/session and hosting path remains unfinished; do not describe the whole backend as fully Supabase-free yet.
- `supabase/` migration files are retained as historical review material only. They are not applied by the Windows local PostgreSQL installer.
- `angular-app/` is retained temporarily as migration/reference material for unique workflow behavior. It is not a target application, is not included in the Flutter/Windows release bundles, and its GitHub Pages deployment workflow has been removed. Its remaining workflows must be reconciled with Flutter parity before this reference source is deleted.
- Original legacy HTML/JavaScript/CSS assets remain in the separate read-only `gfa437926-tech/metra-old` repository. Byte-for-byte duplicate root copies were removed from this repository after comparison. Four unmatched root files are retained pending field/workflow review.
- The two HTML entry files required by actual tools are retained: Flutter Web's `mobile/metra_mobile/web/index.html` and the standalone connection manager's `backend/Metra.ConnectionManager/wwwroot/index.html`.

## First-run and production readiness

The Windows local trial initializes PostgreSQL and registers the .NET API service, but the first METRA administrator lifecycle is deliberately gated: setup reports `administrator_setup_required` and `canCreateAdministrator=false`. It does not create a global administrator or grant permissions automatically.

Outstanding before a production release:
- an approved, authority-scoped first-administrator provisioning and full multi-user authentication/session/recovery lifecycle;
- removal/replacement of legacy Supabase backend identity/provider adapters with a reviewed PostgreSQL-only remote-hosting path;
- server contracts and persistence for the seven legacy local-only catalogue families and operational reports;
- recorder-image protected storage/scanning/OCR/digitization, production AI services, and end-to-end CLIMATOL job/result/review integration;
- physical Android device acceptance, production signing, final Windows installer signing, hosted Flutter Web deployment, and release publication.

No database schema, migration, RLS, RPC, role mapping, permission grant, or production data change is authorized by this README. Do not merge PR #99 without explicit approval.
