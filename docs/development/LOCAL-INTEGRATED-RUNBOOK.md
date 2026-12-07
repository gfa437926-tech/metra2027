# METRA 2027 — Local integrated runbook (Flutter + API + DB)

**Branch:** `feature/local-postgresql-development`  
**Scope:** local development only. No Render, no production deploy, no legacy DB changes.

## Prerequisites

- Docker Desktop running
- [Supabase CLI](https://supabase.com/docs/guides/cli)
- .NET SDK (project targets current Metra.Api TFM)
- Flutter SDK matching CI (`mobile/metra_mobile`)

## 1. Database + Auth (local Supabase)

```bash
cd /path/to/metra2027
supabase start
supabase db reset   # applies supabase/migrations including core baseline + observations
```

Optional geography/roles seed (does **not** create Auth users):

```bash
# Obtain DB URL from: supabase status
psql "$DATABASE_URL" -f database/baseline/002_local_dev_seed.sql
```

Create a user in Supabase Auth (Studio or signup API). Then bind the user:

```sql
-- replace :user_id with auth.users.id
insert into public.metra_account_states(user_id, account_state)
  values (:user_id, 'active');
insert into public.authority_memberships(user_id, authority_id, role_code, approval_status)
  values (:user_id, '11111111-1111-4111-8111-111111111102', 'observer', 'approved');
insert into public.station_assignments(
  user_id, station_id, authority_id, assignment_role_code, approval_status)
  values (
    :user_id,
    '11111111-1111-4111-8111-111111111111',
    '11111111-1111-4111-8111-111111111102',
    'observer',
    'approved');
insert into public.permission_grants(user_id, permission_code, approval_status)
  values
    (:user_id, 'observation.create', 'approved'),
    (:user_id, 'observation.submit', 'approved');
```

## 2. .NET API

From `supabase status`, set:

```bash
export Supabase__Url="http://127.0.0.1:54321"
export Supabase__ServiceRoleKey="<service_role key>"
export Authentication__Authority="http://127.0.0.1:54321/auth/v1"
# plus JWT audience / signing settings already documented for the API
dotnet run --project backend/Metra.Api/Metra.Api.csproj --urls http://127.0.0.1:5000
```

API services accept **HTTPS cloud URLs** or **HTTP loopback only** (`127.0.0.1` / `localhost`). Other HTTP hosts are rejected (fail closed).

## 3. Flutter mobile

```bash
cd mobile/metra_mobile
flutter pub get
flutter run \
  --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000 \
  --dart-define=METRA_SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY="<anon key>"
```

Use the same Auth user bound in step 1. Core server-backed forms: **hourly / daily / phenomenon**. Other mobile form catalogues remain local/offline until server contracts exist.

## 4. Verification checklist

| Check | Expected |
|---|---|
| Login | Session established via local Auth |
| Stations | Seed station visible for bound user |
| Draft hourly | Status draft; row in `metra_observations` |
| Submit hourly | Status submitted; audit event |
| Idempotent replay | Same key + body → replayed |
| Wrong station | Forbidden / no leak |
| Account switch | Pending submits cancelled; drafts isolated |

## 5. CI signal

Client CI on this branch validates Flutter analyze/build, Angular build, and .NET unit/integration tests (mocked Supabase). It does **not** prove a live local Supabase stack on the runner.

## 6. Explicit non-goals

- Merging PR #56 without approval
- Publishing APK/IPA or API to production
- Applying baseline SQL to legacy or cloud production databases
- Inventing observation types beyond daily/hourly/phenomenon on the server
