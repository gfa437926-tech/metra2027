# METRA 2027 — Local PostgreSQL development

Identity lifecycle contract: see [LOCAL_IDENTITY_LIFECYCLE.md](LOCAL_IDENTITY_LIFECYCLE.md). The current identity SQL is storage only; login, token issuance, refresh rotation, logout, and secure first-admin provisioning remain unimplemented.

## Target

The local development target is a PostgreSQL database named `metra_local` on the Windows development machine. The ASP.NET Core API is the only application component allowed to connect to PostgreSQL. Flutter and Angular must call the METRA API and must never receive a PostgreSQL connection string or database credentials.

The API now registers PostgreSQL-backed station catalogue, station authorization, observation submission/review/queue, station audit, station-user directory, station assignment, authority access, registration submission/review, and station catalogue review services. Standalone multi-user authentication remains unimplemented; API readiness stays fail-closed.

## Server-side configuration

Set the connection string in the API process environment. Do not place credentials in Flutter assets, Angular runtime configuration, source control, or client-visible app settings.

PowerShell (current terminal only):

```powershell
$env:METRA_POSTGRES_CONNECTION_STRING = "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=<YOUR_LOCAL_PASSWORD>"
```

Alternatively use the .NET configuration key `ConnectionStrings:MetraLocal` in a private, untracked local configuration source.

The current development connection guard intentionally accepts only:
- loopback hosts (`127.0.0.1`, `::1`, or `localhost`);
- database name exactly `metra_local`;
- a non-empty username and password.

It applies bounded connection and command timeouts and a small connection pool. Remote PostgreSQL endpoints are rejected by this local-only guard; a future NITC deployment requires a separately reviewed production connection policy and secret management.

## Authentication migration status

The API no longer uses a remote Supabase JWT authority. Its JWT validation boundary now expects the METRA-local issuer `metra-local`, audience `metra-api` by default, and a server-only HMAC signing secret supplied through `METRA_AUTH_SIGNING_KEY` or `Authentication:SigningKey`. The secret must contain at least 32 UTF-8 bytes.

This is validation configuration only. The local schema now defines credential, refresh-session, and append-only authentication-audit storage, but the API does not yet wire it to login. METRA-owned account provisioning, password hashing/verification, access-token issuance, refresh-token rotation, session revocation, lockout/rate limiting, and account-state enforcement remain unimplemented. Until that lifecycle exists and is tested, `/api/v1/ready` intentionally returns unavailable. Do not configure a signing secret as a substitute for a completed identity provider.

## Local machine prerequisites

1. Install and start PostgreSQL for Windows, or verify the existing PostgreSQL Windows service is running.
2. Confirm the installed server version and listening port with the local administrator.
3. Follow `database/local/README.md` to create the local schema, apply the reviewed role catalogue and local workflow SQL (including `008_local_identity_schema.sql`), and run the read-only verifiers and transactional smoke test.
4. Create the restricted `metra_local_api` login role with `scripts/local-postgres/setup-runtime-role.ps1`; store its password only in the API process environment or an untracked private configuration file.
5. Run the METRA API from the backend project. The readiness endpoint intentionally remains unavailable until all remaining services and standalone authentication are migrated and verified.

Do not use the PostgreSQL superuser as the normal API login.

## Migration and safety status

- The SQL bootstrap and baseline files are committed but have not been executed against the user's machine or any database.
- Do not run the existing Supabase SQL files against PostgreSQL unchanged. They still contain Supabase-specific assumptions and must be translated and reviewed. The local schema is a separate baseline under `database/local/`.
- Do not remove legacy Supabase services or migrations until matching PostgreSQL implementations and tests exist for identity, account state, station permissions, authorities, registration, assignments, observation submission/review, and append-only audit.
- No production or shared database changes are authorized by this development setup.
