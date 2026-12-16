# METRA 2027 — Local PostgreSQL development

## Target

The local development target is a PostgreSQL database named `metra_local` on the Windows development machine. The ASP.NET Core API is the only application component allowed to connect to PostgreSQL. Flutter and Angular must call the METRA API and must never receive a PostgreSQL connection string or database credentials.

The API currently has a validated connection-options boundary and a pinned Npgsql provider. This is foundation work only: the existing Supabase-backed feature services have not yet all been replaced, and the API is not yet an end-to-end local PostgreSQL deployment.

## Server-side configuration

Set the connection string in the API process environment. Do not place credentials in Flutter assets, Angular runtime configuration, source control, or client-visible app settings.

PowerShell (current terminal only):

```powershell
$env:METRA_POSTGRES_CONNECTION_STRING = "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_app;Password=<YOUR_LOCAL_PASSWORD>"
```

Alternatively use the .NET configuration key `ConnectionStrings:MetraLocal` in a private, untracked local configuration source.

The current development connection guard intentionally accepts only:
- loopback hosts (`127.0.0.1`, `::1`, or `localhost`);
- database name exactly `metra_local`;
- a non-empty username and password.

It applies bounded connection and command timeouts and a small connection pool. Remote PostgreSQL endpoints are rejected by this local-only guard; a future NITC deployment requires a separately reviewed production connection policy and secret management.

## Local machine prerequisites

1. Install and start PostgreSQL for Windows, or verify the existing PostgreSQL Windows service is running.
2. Confirm the installed server version and listening port with the local administrator.
3. Create a dedicated least-privilege login role and the `metra_local` database using a local administrator account.
4. Store the application password only in the API process environment or an untracked private configuration file.
5. Run the METRA API from the backend project and verify its database readiness endpoint after all PostgreSQL repositories and migrations are implemented.

Do not use the PostgreSQL superuser as the normal API login.

## Migration and safety status

- No database was created, modified, migrated, or seeded by this repository change.
- Do not run the existing Supabase SQL files against PostgreSQL unchanged. They still contain Supabase-specific assumptions and must be translated and reviewed.
- Do not remove legacy Supabase services or migrations until matching PostgreSQL implementations and tests exist for identity, account state, station permissions, authorities, registration, assignments, observation submission/review, and append-only audit.
- No production or shared database changes are authorized by this development setup.
