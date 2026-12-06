# Local Supabase stack (no Render, no remote by default)

## Goal

Run a **workstation-only** Supabase stack so the existing .NET API and Flutter
client keep their current contracts (JWT + PostgREST/RPC) while all data stays
on **127.0.0.1**.

This path deliberately avoids:

- Render or any cloud host
- Linking the CLI to a remote/production Supabase project
- Touching the legacy database
- Inventing new HTTP API endpoints

## Prerequisites

1. [Docker Desktop](https://docs.docker.com/get-docker/) running (required by Supabase CLI local stack).
2. [Supabase CLI](https://supabase.com/docs/guides/cli) installed (`supabase --version`).
3. Repository checked out on branch `feature/local-postgresql-development`.
4. .NET 10 SDK and Flutter (for clients), optional until the stack is healthy.

## Safety rules (fail closed)

| Action | Allowed? |
|---|---|
| `supabase start` on this machine | Yes |
| Apply SQL to the **local** DB only | Yes, after review |
| `supabase link` to remote/production | **No** unless explicit written approval |
| `supabase db push` to remote | **No** |
| Migrations against legacy DB | **No** |
| Commit service-role keys or JWTs | **No** |

Local API URL shape after start is typically:

- API / Auth / PostgREST: `http://127.0.0.1:54321`
- Postgres: `postgresql://postgres:<local-password>@127.0.0.1:54322/postgres`
- Studio: `http://127.0.0.1:54323`

Exact keys are printed by `supabase status` and must stay on the workstation.

## 1. Start the local stack

From the repository root:

```bash
supabase start
supabase status -o env
```

Save the printed values offline (password manager), especially:

- `API_URL`
- `ANON_KEY` / publishable key (clients only)
- `SERVICE_ROLE_KEY` (**API server only — never Flutter/Angular**)
- `JWT_SECRET` (if needed for diagnostics)

Stop when finished:

```bash
supabase stop
```

## 2. Schema reality check (important)

Two SQL trees exist:

| Path | Contents |
|---|---|
| `supabase/migrations/` | Operational observation submit/review hardening (subset) |
| `database/migrations/` | Permission RPCs, registration, authority lifecycle (assume existing tables) |
| `database/seeds/` | Role catalogue seed (requires `metra_role_catalogue`) |

Most `database/migrations/*.sql` files **assume a pre-existing METRA operational
schema** (`station_catalogue`, `metra_account_states`, authority tables, etc.).
They are **not** a from-zero bootstrap of the full product schema.

Therefore:

1. `supabase start` alone gives Auth + empty/public Postgres + PostgREST.
2. Applying only the files currently in this repository **will fail or be incomplete**
   until a **reviewed baseline schema** for the *new* METRA project is available
   as structure-only SQL (or an approved dump of the new project, never legacy).
3. Do **not** invent baseline `CREATE TABLE` scripts in an ad-hoc way during a
   hurry; that risks diverging from production contracts.

### Allowed migration scope (when baseline exists)

Apply SQL **only** to the database exposed by local `supabase status` (port
`54322` by default). Suggested order after baseline is present:

1. Reviewed baseline structure for the **new** project.
2. `database/migrations/003` … `029` in numeric order (stop on first error).
3. `supabase/migrations/*` in timestamp order.
4. `database/seeds/001_role_catalogue.sql` if roles table exists and is empty.

Record every applied file and the local Postgres version in your notes.

## 3. Point the .NET API at local Supabase

Do **not** put secrets in git. Use environment variables or user-secrets:

```bash
export Supabase__Url="http://127.0.0.1:54321"
export Supabase__ServiceRoleKey="<SERVICE_ROLE_KEY from supabase status>"
export Authentication__Authority="http://127.0.0.1:54321/auth/v1"
export Authentication__Audience="authenticated"
export Cors__AllowedOrigins__0="http://127.0.0.1:4200"

dotnet run --project backend/Metra.Api/Metra.Api.csproj
```

Checks:

```bash
curl -sS http://127.0.0.1:5000/api/v1/health
curl -sS http://127.0.0.1:5000/api/v1/ready
```

`/ready` stays **503** until configuration is present **and** a server-side
catalogue probe succeeds. That is expected on an empty schema.

> Note: local Supabase often serves HTTP on loopback. If the API configuration
> rejects non-HTTPS URLs in a future hardening change, adjust only the local
> development binding after review — do not weaken production checks.

## 4. Point Flutter at the same local stack

```bash
cd mobile/metra_mobile
flutter run \
  --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000 \
  --dart-define=METRA_SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=<ANON_KEY from supabase status>
```

Use the **anon/publishable** key in the app. Never embed the service-role key.

## 5. What “done” means for this option

| Checkpoint | Meaning |
|---|---|
| `supabase start` healthy | Local Auth/DB/API gateway up |
| Baseline schema applied locally | Tables the RPCs expect exist |
| Repo migrations applied locally | Permission/observation RPCs present |
| API `/health` 200 | Process up |
| API `/ready` 200 | Config + catalogue probe OK |
| Flutter login against local Auth | Client wired |
| Submit hourly/daily/phenomenon on test station | Full local loop |

Until the baseline schema is supplied and approved for local use, the stack is
**infrastructure-ready** but not **data-contract-complete**.

## 6. Explicit non-goals

- No Render Blueprint usage in this phase.
- No merge to `main` and no production publish from this guide.
- No modification of legacy or cloud databases.
- No new public API routes.

## Related documents

- `docs/development/LOCAL-POSTGRESQL.md` — native Windows PostgreSQL without Supabase (empty `metra_local` only).
- `docs/development/POSTGRESQL-SCHEMA-BASELINE-INVENTORY.md` — dependency graph of existing contracts.
- `docs/development/POSTGRESQL-VALIDATION-GAP-REGISTER.md` — remaining validation gaps.
- `backend/DEPLOYMENT.md` — production host checklist (out of scope for this local phase).
