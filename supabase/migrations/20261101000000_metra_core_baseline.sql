-- METRA 2027 core baseline — LOCAL / NEW databases only
-- Derived from authorization RPC joins and API catalogue projections.
-- Must run before operational observation migrations (20261103...).
-- DO NOT apply to legacy INSERT database or production without explicit approval.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Geography and organisation
-- ---------------------------------------------------------------------------
create table if not exists public.countries (
  id uuid primary key default gen_random_uuid(),
  iso2 char(2) not null unique,
  name_ar text not null,
  name_en text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.meteorological_authorities (
  id uuid primary key default gen_random_uuid(),
  country_id uuid not null references public.countries(id),
  code text not null,
  name_ar text not null,
  name_en text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (country_id, code)
);

create table if not exists public.station_catalogue (
  id uuid primary key default gen_random_uuid(),
  owner_authority_id uuid not null references public.meteorological_authorities(id),
  country_id uuid not null references public.countries(id),
  local_station_code text not null,
  wmo_station_id text,
  name_ar text not null,
  name_en text not null,
  station_type text not null check (station_type in ('classic', 'automatic', 'synoptic')),
  operational_status text not null check (operational_status in ('active', 'inactive', 'decommissioned')),
  approval_status text not null check (approval_status in ('pending', 'approved', 'rejected', 'changes_requested')),
  is_demo boolean not null default false,
  elevation_m numeric(8,2),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner_authority_id, local_station_code)
);

create index if not exists station_catalogue_authority_idx
  on public.station_catalogue (owner_authority_id);
create index if not exists station_catalogue_type_status_idx
  on public.station_catalogue (station_type, operational_status, approval_status)
  where is_demo = false;

-- Current coordinates: PostgREST embed station_coordinates(...)
-- Filter used by API: station_coordinates.valid_to is null
create table if not exists public.station_coordinates (
  id uuid primary key default gen_random_uuid(),
  station_id uuid not null references public.station_catalogue(id) on delete cascade,
  latitude numeric(9,6) not null check (latitude between -90 and 90),
  longitude numeric(9,6) not null check (longitude between -180 and 180),
  coordinate_source text not null default 'manual',
  accuracy_m numeric(10,2),
  valid_from timestamptz not null default now(),
  valid_to timestamptz,
  created_at timestamptz not null default now(),
  check (valid_to is null or valid_to > valid_from)
);

create unique index if not exists station_coordinates_one_current_idx
  on public.station_coordinates (station_id)
  where valid_to is null;

-- ---------------------------------------------------------------------------
-- Accounts, roles, grants
-- ---------------------------------------------------------------------------
-- user_id aligns with auth.users(id) provided by local Supabase Auth
create table if not exists public.metra_account_states (
  user_id uuid primary key references auth.users(id) on delete cascade,
  account_state text not null check (account_state in ('active', 'suspended', 'disabled', 'pending')),
  updated_at timestamptz not null default now()
);

create table if not exists public.metra_role_catalogue (
  role_code text primary key,
  name_ar text not null,
  name_en text not null,
  description_ar text,
  description_en text,
  is_requestable boolean not null default false,
  is_active boolean not null default true,
  display_order integer not null default 100
);

create table if not exists public.metra_role_permissions (
  role_code text not null references public.metra_role_catalogue(role_code) on delete cascade,
  permission_code text not null,
  primary key (role_code, permission_code)
);

create table if not exists public.authority_memberships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  authority_id uuid not null references public.meteorological_authorities(id),
  role_code text references public.metra_role_catalogue(role_code),
  approval_status text not null check (approval_status in ('pending', 'approved', 'rejected', 'revoked')),
  valid_from timestamptz not null default now(),
  valid_to timestamptz,
  created_at timestamptz not null default now(),
  check (valid_to is null or valid_to > valid_from)
);

create index if not exists authority_memberships_user_idx
  on public.authority_memberships (user_id, approval_status);

create table if not exists public.station_assignments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  station_id uuid not null references public.station_catalogue(id),
  authority_id uuid not null references public.meteorological_authorities(id),
  assignment_role_code text not null references public.metra_role_catalogue(role_code),
  role_code text generated always as (assignment_role_code) stored,
  approval_status text not null check (approval_status in ('pending', 'approved', 'rejected', 'revoked')),
  valid_from timestamptz not null default now(),
  valid_to timestamptz,
  created_at timestamptz not null default now(),
  check (valid_to is null or valid_to > valid_from)
);

create index if not exists station_assignments_user_idx
  on public.station_assignments (user_id, approval_status);
create index if not exists station_assignments_station_idx
  on public.station_assignments (station_id, approval_status);

create table if not exists public.permission_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  permission_code text not null,
  approval_status text not null check (approval_status in ('pending', 'approved', 'rejected', 'revoked')),
  valid_from timestamptz not null default now(),
  valid_to timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  check (valid_to is null or valid_to > valid_from)
);

create index if not exists permission_grants_user_code_idx
  on public.permission_grants (user_id, permission_code, approval_status);

-- Runtime role referenced by observation migration grants (may already exist)
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'metra_api_runtime') then
    create role metra_api_runtime nologin;
  end if;
end
$$;

comment on table public.station_catalogue is
  'METRA station master. Local baseline for API directory and authorization joins.';
comment on table public.permission_grants is
  'Explicit grants; must combine with metra_role_permissions for station permission RPC.';
