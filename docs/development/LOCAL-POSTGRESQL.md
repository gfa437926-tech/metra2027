# Local PostgreSQL development database

## Scope and safety

This setup provisions an isolated PostgreSQL 17 database for local development.
It does not connect the METRA API to PostgreSQL yet, does not create application
tables, and does not import, copy, or modify any Supabase or legacy database data.

The current ASP.NET API is implemented against Supabase/PostgREST services.
A PostgreSQL provider/adapter and an explicitly reviewed schema are still required
before API operations can use this database. Until that work is completed, the
existing API integration remains unchanged.

## Requirements

- Docker Desktop with Docker Compose v2 (Windows/macOS/Linux).
- TCP port 5432 available on the local machine.

## Start

1. Copy `.env.local.example` to `.env.local` in the repository root.
2. Replace the example password with a unique, strong local password.
3. Start PostgreSQL:

```bash
docker compose --env-file .env.local up -d postgres
```

The port is bound to `127.0.0.1` only; it is not exposed to the LAN or internet.

## Connection details

- Host: `127.0.0.1`
- Port: `5432`
- Database: `metra_local`
- User: `metra_local_app`
- Password: the value of `METRA_POSTGRES_PASSWORD` in `.env.local`

Do not put the password in source control, screenshots, logs, or client/mobile
configuration. This database is intended for local development only.

## Check status and stop

```bash
docker compose --env-file .env.local ps
docker compose --env-file .env.local logs postgres
docker compose --env-file .env.local down
```

Stopping the service does not delete its data. To intentionally destroy the
local database volume, use `docker compose --env-file .env.local down -v`.
That command permanently deletes this local PostgreSQL data; do not run it
unless you explicitly intend to reset the database.

## Next implementation gate

Before connecting the API, review and approve:
1. PostgreSQL schema and constraints matching the existing API contracts.
2. Authentication and station/authority authorization strategy.
3. Transaction boundaries and idempotent observation submission.
4. Migration and rollback plan isolated from all legacy/Supabase databases.
5. Integration and concurrency/security tests against a disposable local DB.

No migration or schema is included in this initial infrastructure-only step.
