# METRA API — Deployment status and safe operating guide

## Current implementation status

The ASP.NET Core API currently has one operational backend provider: Supabase. Local PostgreSQL persistence and a NITC provider/authentication adapter are **not implemented**. Selecting `local`, `nitc`, or an unknown provider intentionally leaves readiness unavailable (HTTP 503); do not bypass this fail-closed behavior.

Consequently, this repository does not yet provide a fully operational local-only METRA trial backend. A local PostgreSQL database scaffold or a loopback HTTP URL does not make the API PostgreSQL-backed. Do not enter real operational observations into a setup that has not passed the end-to-end persistence and authorization checks.

## User deployment constraints

- Local Windows trial is the immediate target.
- PostgreSQL is intended to be installed directly on Windows; Docker Desktop is not required for that database setup.
- Supabase is deferred until a later approved stage.
- NITC hosting is a future target.
- Render is not a deployment target for this project.

No cloud host, local PostgreSQL provider, or NITC deployment is created by this document. Do not report deployment as complete until a real environment has been configured and verified.

## Current Supabase provider configuration

For environments explicitly approved to use the currently implemented Supabase provider, set:

| Variable | Purpose |
|---|---|
| `METRA_BACKEND_MODE=supabase` | Selects the only implemented operational provider |
| `Supabase__Url` | HTTPS URL of the approved Supabase project |
| `Supabase__ServiceRoleKey` | Server-only service-role secret |
| `Authentication__Authority` | Optional issuer authority; defaults to Supabase Auth |
| `Authentication__Audience` | JWT audience; defaults to `authenticated` |
| `Cors__AllowedOrigins__0` | Exact browser origin, when browser access is used |
| `ASPNETCORE_HTTP_PORTS` | Optional container port; defaults to `8080` |

Never expose `Supabase__ServiceRoleKey` to Flutter, Angular, browser bundles, end users, or source control. The client publishable/anon key is distinct from the server-only service-role key.

Do not set the provider to Supabase for the immediate local-only trial unless that deployment choice is explicitly changed and approved.

## Local API process (not a complete local backend)

The API process can be launched from the repository root with the .NET 10 SDK:

```powershell
dotnet restore backend/Metra.Api/Metra.Api.csproj
dotnet run --project backend/Metra.Api/Metra.Api.csproj
```

The documented development launch profile listens on `http://localhost:5000`. Check `GET /api/v1/health` for process liveness and `GET /api/v1/ready` for dependency readiness.

A healthy liveness response only proves that the API process responds. Readiness must remain unavailable when the configured provider or required dependency is unavailable. Starting this process does **not** provide local PostgreSQL persistence, local JWT authority, or a working local-only sign-in flow.

## Required work before local trial acceptance

1. Implement and test an explicitly selected PostgreSQL provider using the approved local database design; do not silently fall back to Supabase.
2. Implement the matching local authentication/identity and authorization path, preserving server-side permission checks and fail-closed behavior.
3. Verify persistence, idempotency, account/station isolation, review decisions, and audit behavior against a disposable local test database.
4. Confirm the seven local catalogue capture families that currently lack server submission contracts remain clearly labelled local-only until approved contracts and server workflows exist.
5. Verify reports, exports, and operational fault-ticket lifecycle only after their API contracts, permissions, and persistence behavior are implemented and tested.
6. Run the complete Flutter test suite and clean-checkout Android/Web/iOS build validation. A smoke build is not a signed production release.
7. Document backup/restore and operational recovery for the local PostgreSQL trial before using real data.

These are implementation and acceptance requirements, not claims that the work is already complete. Database schema, migrations, authentication authority, permission grants, RPCs, or remote deployment changes require separate approval.

## Future NITC deployment

NITC is a future hosting target. Before deployment, implement and approve the NITC-compatible provider/authentication configuration, document its actual network and secret-management requirements, and verify HTTPS/TLS, readiness, persistence, backups, monitoring, and restore procedures. Do not assume that selecting `nitc` currently provisions or connects a database.

## Post-implementation verification

Run these checks against the actual target environment:

- `GET /api/v1/health` returns HTTP 200 and a healthy process status.
- `GET /api/v1/ready` returns HTTP 200 only when the selected provider and required dependencies are genuinely available; otherwise it returns HTTP 503.
- Missing or invalid authentication cannot access protected routes.
- Users cannot read, submit, or review data outside their authorized station/account scope.
- Retrying an observation with the same idempotency key does not create a duplicate.
- Review decisions enforce reviewer permissions and create the expected audit record.
- Client artifacts contain no server-only secrets.
- A disposable test database can be backed up and restored successfully.

Use dedicated test accounts, stations, and clearly marked test payloads. Never insert fabricated meteorological observations into operational records.

## Database safety

Keep the legacy database untouched. Review every proposed schema or migration change and obtain approval before applying it. Take a backup/restore point where appropriate. This guide does not create databases, apply migrations, alter permissions, or deploy services.
