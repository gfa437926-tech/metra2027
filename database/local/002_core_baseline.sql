-- METRA local PostgreSQL core baseline.
-- Applies ONLY to the explicitly local metra_local database.
-- No Supabase auth schema, remote URLs, production data, or legacy DB dependencies.
-- Run as a local database administrator. Runtime access is granted separately.

DO $guard$
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_schema_install_outside_metra_local';
  END IF;
END
$guard$;

CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS public.countries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  country_code text NOT NULL UNIQUE CHECK (country_code ~ '^[A-Z]{2,3}$'),
  name_ar text NOT NULL,
  name_en text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE IF NOT EXISTS public.meteorological_authorities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  country_id uuid NOT NULL REFERENCES public.countries(id) ON DELETE RESTRICT,
  authority_code text NOT NULL UNIQUE,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  is_national boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE (id, country_id)
);

CREATE TABLE IF NOT EXISTS public.metra_account_states (
  user_id uuid PRIMARY KEY,
  account_state text NOT NULL CHECK (account_state IN ('pending','active','suspended','rejected','disabled')),
  state_reason text,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE IF NOT EXISTS public.metra_user_profiles (
  user_id uuid PRIMARY KEY,
  first_name text NOT NULL CHECK (length(btrim(first_name)) BETWEEN 1 AND 120),
  father_name text NOT NULL CHECK (length(btrim(father_name)) BETWEEN 1 AND 120),
  last_name text NOT NULL CHECK (length(btrim(last_name)) BETWEEN 1 AND 120),
  phone text CHECK (phone IS NULL OR length(phone) BETWEEN 1 AND 40),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE IF NOT EXISTS public.metra_role_catalogue (
  role_code text PRIMARY KEY CHECK (length(role_code) BETWEEN 1 AND 128),
  name_ar text NOT NULL,
  name_en text NOT NULL,
  description_ar text NOT NULL DEFAULT '',
  description_en text NOT NULL DEFAULT '',
  is_requestable boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  display_order integer NOT NULL DEFAULT 100,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE IF NOT EXISTS public.metra_role_permissions (
  role_code text NOT NULL REFERENCES public.metra_role_catalogue(role_code) ON DELETE RESTRICT,
  permission_code text NOT NULL CHECK (length(permission_code) BETWEEN 1 AND 128),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (role_code, permission_code)
);

CREATE TABLE IF NOT EXISTS public.station_catalogue (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_authority_id uuid NOT NULL,
  country_id uuid NOT NULL,
  local_station_code text NOT NULL,
  wmo_station_id text,
  name_ar text NOT NULL,
  name_en text NOT NULL,
  station_type text NOT NULL CHECK (station_type IN ('classic','automatic','synoptic')),
  operational_status text NOT NULL DEFAULT 'inactive' CHECK (operational_status IN ('active','inactive','maintenance','decommissioned')),
  approval_status text NOT NULL DEFAULT 'pending' CHECK (approval_status IN ('pending','approved','rejected','changes_requested')),
  is_demo boolean NOT NULL DEFAULT false,
  elevation_m numeric(8,2),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT station_authority_country_fk FOREIGN KEY (owner_authority_id,country_id)
    REFERENCES public.meteorological_authorities(id,country_id) ON DELETE RESTRICT,
  UNIQUE (owner_authority_id, local_station_code)
);

CREATE TABLE IF NOT EXISTS public.station_coordinates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id uuid NOT NULL REFERENCES public.station_catalogue(id) ON DELETE RESTRICT,
  latitude numeric(9,6) NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude numeric(9,6) NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  coordinate_source text NOT NULL CHECK (length(btrim(coordinate_source)) BETWEEN 1 AND 128),
  accuracy_m numeric(10,2) CHECK (accuracy_m IS NULL OR accuracy_m >= 0),
  valid_from timestamptz NOT NULL DEFAULT clock_timestamp(),
  valid_to timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (valid_to IS NULL OR valid_to > valid_from)
);
CREATE INDEX IF NOT EXISTS station_coordinates_current_idx
  ON public.station_coordinates(station_id) WHERE valid_to IS NULL;

CREATE TABLE IF NOT EXISTS public.authority_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  authority_id uuid NOT NULL REFERENCES public.meteorological_authorities(id) ON DELETE RESTRICT,
  membership_role_code text NOT NULL REFERENCES public.metra_role_catalogue(role_code) ON DELETE RESTRICT,
  approval_status text NOT NULL CHECK (approval_status IN ('pending','approved','rejected','revoked')),
  valid_from timestamptz NOT NULL,
  valid_to timestamptz,
  requested_by uuid NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 5 AND 2000),
  approved_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (valid_to IS NULL OR valid_to > valid_from)
);
CREATE INDEX IF NOT EXISTS authority_memberships_user_authority_idx
  ON public.authority_memberships(user_id,authority_id,approval_status);

CREATE TABLE IF NOT EXISTS public.station_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  station_id uuid NOT NULL REFERENCES public.station_catalogue(id) ON DELETE RESTRICT,
  authority_id uuid NOT NULL REFERENCES public.meteorological_authorities(id) ON DELETE RESTRICT,
  assignment_role_code text NOT NULL REFERENCES public.metra_role_catalogue(role_code) ON DELETE RESTRICT,
  approval_status text NOT NULL CHECK (approval_status IN ('pending','approved','rejected','revoked')),
  valid_from timestamptz NOT NULL,
  valid_to timestamptz,
  requested_by uuid NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 5 AND 2000),
  approved_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (valid_to IS NULL OR valid_to > valid_from)
);
CREATE INDEX IF NOT EXISTS station_assignments_user_station_idx
  ON public.station_assignments(user_id,station_id,approval_status);

CREATE TABLE IF NOT EXISTS public.permission_grants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  authority_id uuid NOT NULL REFERENCES public.meteorological_authorities(id) ON DELETE RESTRICT,
  permission_code text NOT NULL CHECK (length(permission_code) BETWEEN 1 AND 128),
  approval_status text NOT NULL CHECK (approval_status IN ('pending','approved','rejected','revoked')),
  revoked_at timestamptz,
  valid_from timestamptz NOT NULL,
  valid_to timestamptz,
  requested_by uuid NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 5 AND 2000),
  approved_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (valid_to IS NULL OR valid_to > valid_from)
);
CREATE INDEX IF NOT EXISTS permission_grants_user_authority_permission_idx
  ON public.permission_grants(user_id,authority_id,permission_code,approval_status);

CREATE TABLE IF NOT EXISTS public.station_audit_log (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  entity_type text NOT NULL CHECK (entity_type IN ('station','station_assignment')),
  entity_id uuid NOT NULL,
  action text NOT NULL,
  actor_id uuid NOT NULL,
  reason text,
  before_data jsonb,
  after_data jsonb,
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS station_audit_station_time_idx
  ON public.station_audit_log(entity_type,entity_id,occurred_at DESC,id DESC);

CREATE TABLE IF NOT EXISTS public.authority_access_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  target_kind text NOT NULL CHECK (target_kind IN ('membership','permission_grant')),
  target_id uuid NOT NULL,
  authority_id uuid NOT NULL REFERENCES public.meteorological_authorities(id) ON DELETE RESTRICT,
  subject_user_id uuid NOT NULL,
  actor_user_id uuid NOT NULL,
  action_code text NOT NULL CHECK (action_code IN ('requested','approved','rejected','revoked')),
  from_status text,
  to_status text NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 5 AND 2000),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata)='object'),
  occurred_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS authority_access_audit_authority_time_idx
  ON public.authority_access_audit_events(authority_id,occurred_at DESC,id DESC);

CREATE TABLE IF NOT EXISTS public.registration_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  requested_station_id uuid NOT NULL REFERENCES public.station_catalogue(id) ON DELETE RESTRICT,
  requested_role_code text NOT NULL REFERENCES public.metra_role_catalogue(role_code) ON DELETE RESTRICT,
  status text NOT NULL CHECK (status IN ('pending_station_approval','pending_system_approval','approved','rejected')),
  phone_snapshot text,
  terms_version text NOT NULL,
  submitted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  review_note text,
  reviewed_by uuid,
  reviewed_at timestamptz,
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 1 AND 128),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE(user_id,idempotency_key)
);
CREATE INDEX IF NOT EXISTS registration_requests_station_status_idx
  ON public.registration_requests(requested_station_id,status,submitted_at);

CREATE TABLE IF NOT EXISTS public.registration_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  request_id uuid NOT NULL REFERENCES public.registration_requests(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL,
  actor_user_id uuid NOT NULL,
  event_type text NOT NULL,
  terms_version text,
  decision_note text,
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS registration_audit_request_time_idx
  ON public.registration_audit_events(request_id,occurred_at DESC,id DESC);

CREATE TABLE IF NOT EXISTS public.metra_observations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id uuid NOT NULL REFERENCES public.station_catalogue(id) ON DELETE RESTRICT,
  created_by uuid NOT NULL,
  observation_type text NOT NULL CHECK (observation_type IN ('daily','hourly','phenomenon')),
  observed_at timestamptz NOT NULL,
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload)='object' AND pg_column_size(payload)<=65536),
  status text NOT NULL CHECK (status IN ('draft','submitted','returned','approved')),
  initial_status text NOT NULL CHECK (initial_status IN ('draft','submitted')),
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 1 AND 128),
  submitted_at timestamptz,
  reviewed_by uuid,
  reviewed_at timestamptz,
  review_note text CHECK (review_note IS NULL OR length(review_note)<=2000),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE(station_id,created_by,idempotency_key)
);
CREATE INDEX IF NOT EXISTS metra_observations_station_status_observed_idx
  ON public.metra_observations(station_id,status,observed_at DESC);
CREATE INDEX IF NOT EXISTS metra_observations_creator_created_idx
  ON public.metra_observations(created_by,created_at DESC);

CREATE TABLE IF NOT EXISTS public.metra_observation_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  observation_id uuid NOT NULL REFERENCES public.metra_observations(id) ON DELETE RESTRICT,
  station_id uuid NOT NULL REFERENCES public.station_catalogue(id) ON DELETE RESTRICT,
  actor_user_id uuid NOT NULL,
  event_type text NOT NULL CHECK (event_type IN ('created_draft','submitted','returned','approved','resubmitted')),
  from_status text CHECK (from_status IS NULL OR from_status IN ('draft','submitted','returned','approved')),
  to_status text NOT NULL CHECK (to_status IN ('draft','submitted','returned','approved')),
  note text CHECK (note IS NULL OR length(note)<=2000),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS metra_observation_audit_observation_time_idx
  ON public.metra_observation_audit_events(observation_id,occurred_at DESC);

CREATE OR REPLACE FUNCTION private.reject_audit_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
BEGIN
  RAISE EXCEPTION 'METRA audit records are append-only' USING ERRCODE='55000';
END
$function$;

DROP TRIGGER IF EXISTS station_audit_append_only ON public.station_audit_log;
CREATE TRIGGER station_audit_append_only
BEFORE UPDATE OR DELETE ON public.station_audit_log
FOR EACH ROW EXECUTE FUNCTION private.reject_audit_mutation();
DROP TRIGGER IF EXISTS authority_access_audit_append_only ON public.authority_access_audit_events;
CREATE TRIGGER authority_access_audit_append_only
BEFORE UPDATE OR DELETE ON public.authority_access_audit_events
FOR EACH ROW EXECUTE FUNCTION private.reject_audit_mutation();
DROP TRIGGER IF EXISTS observation_audit_append_only ON public.metra_observation_audit_events;
CREATE TRIGGER observation_audit_append_only
BEFORE UPDATE OR DELETE ON public.metra_observation_audit_events
FOR EACH ROW EXECUTE FUNCTION private.reject_audit_mutation();
DROP TRIGGER IF EXISTS registration_audit_append_only ON public.registration_audit_events;
CREATE TRIGGER registration_audit_append_only
BEFORE UPDATE OR DELETE ON public.registration_audit_events
FOR EACH ROW EXECUTE FUNCTION private.reject_audit_mutation();

CREATE OR REPLACE FUNCTION public.metra_user_has_station_permission(
  p_user_id uuid, p_station_id uuid, p_permission_code text
) RETURNS boolean
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public
AS $function$
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.metra_account_states account
    JOIN public.station_catalogue station ON station.id=p_station_id
    JOIN public.meteorological_authorities authority
      ON authority.id=station.owner_authority_id AND authority.country_id=station.country_id
    JOIN public.countries country ON country.id=station.country_id
    JOIN public.authority_memberships membership
      ON membership.user_id=account.user_id AND membership.authority_id=station.owner_authority_id
    JOIN public.station_assignments assignment
      ON assignment.user_id=account.user_id AND assignment.station_id=station.id
     AND assignment.authority_id=station.owner_authority_id
    JOIN public.metra_role_catalogue role
      ON role.role_code=assignment.assignment_role_code AND role.is_active
    JOIN public.metra_role_permissions role_permission
      ON role_permission.role_code=role.role_code AND role_permission.permission_code=p_permission_code
    JOIN public.permission_grants permission
      ON permission.user_id=account.user_id AND permission.authority_id=station.owner_authority_id
     AND permission.permission_code=p_permission_code
    WHERE account.user_id=p_user_id AND account.account_state='active'
      AND station.approval_status='approved' AND station.operational_status='active'
      AND station.is_demo=false AND authority.is_active AND country.is_active
      AND membership.approval_status='approved' AND membership.valid_from<=statement_timestamp()
      AND (membership.valid_to IS NULL OR membership.valid_to>statement_timestamp())
      AND assignment.approval_status='approved' AND assignment.valid_from<=statement_timestamp()
      AND (assignment.valid_to IS NULL OR assignment.valid_to>statement_timestamp())
      AND permission.approval_status='approved' AND permission.revoked_at IS NULL
      AND permission.valid_from<=statement_timestamp()
      AND (permission.valid_to IS NULL OR permission.valid_to>statement_timestamp())
  ),false);
$function$;

CREATE OR REPLACE FUNCTION public.metra_user_has_authority_permission(
  p_user_id uuid, p_authority_id uuid, p_permission_code text
) RETURNS boolean
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public
AS $function$
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.metra_account_states account
    JOIN public.meteorological_authorities authority ON authority.id=p_authority_id
    JOIN public.countries country ON country.id=authority.country_id
    JOIN public.authority_memberships membership
      ON membership.user_id=account.user_id AND membership.authority_id=authority.id
    JOIN public.metra_role_catalogue role
      ON role.role_code=membership.membership_role_code AND role.is_active
    JOIN public.metra_role_permissions role_permission
      ON role_permission.role_code=role.role_code AND role_permission.permission_code=p_permission_code
    JOIN public.permission_grants permission
      ON permission.user_id=account.user_id AND permission.authority_id=authority.id
     AND permission.permission_code=p_permission_code
    WHERE account.user_id=p_user_id AND account.account_state='active'
      AND authority.is_active AND country.is_active
      AND membership.approval_status='approved' AND membership.valid_from<=statement_timestamp()
      AND (membership.valid_to IS NULL OR membership.valid_to>statement_timestamp())
      AND permission.approval_status='approved' AND permission.revoked_at IS NULL
      AND permission.valid_from<=statement_timestamp()
      AND (permission.valid_to IS NULL OR permission.valid_to>statement_timestamp())
  ),false);
$function$;

CREATE OR REPLACE FUNCTION public.metra_user_has_station_owner_authority_permission(
  p_user_id uuid, p_station_id uuid, p_permission_code text
) RETURNS boolean
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, public
AS $function$
  SELECT COALESCE(EXISTS (
    SELECT 1 FROM public.station_catalogue station
    WHERE station.id=p_station_id AND station.is_demo=false
      AND public.metra_user_has_authority_permission(
        p_user_id,station.owner_authority_id,p_permission_code
      )
  ),false);
$function$;


CREATE OR REPLACE FUNCTION public.decide_station_catalogue_review(
  p_station_id uuid,
  p_expected_status text,
  p_actor_user_id uuid,
  p_decision text,
  p_reason text,
  p_occurred_at timestamptz
) RETURNS TABLE(result_status text, resulting_status text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, private
AS $function$
DECLARE
  v_station public.station_catalogue%ROWTYPE;
  v_next_status text;
BEGIN
  IF p_station_id IS NULL OR p_station_id = '00000000-0000-0000-0000-000000000000'::uuid
     OR p_actor_user_id IS NULL OR p_actor_user_id = '00000000-0000-0000-0000-000000000000'::uuid THEN
    RAISE EXCEPTION 'invalid_station_catalogue_review_identity' USING ERRCODE='22023';
  END IF;
  IF p_expected_status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'invalid_station_catalogue_review_expected_status: %',COALESCE(p_expected_status,'<null>') USING ERRCODE='22023';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approved','rejected','changes_requested') THEN
    RAISE EXCEPTION 'invalid_station_catalogue_review_decision' USING ERRCODE='22023';
  END IF;
  IF p_reason IS NULL OR length(p_reason) < 5 OR length(p_reason) > 2000
     OR p_reason <> btrim(p_reason) THEN
    RAISE EXCEPTION 'invalid_station_catalogue_review_reason' USING ERRCODE='22023';
  END IF;
  IF p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'invalid_station_catalogue_review_timestamp' USING ERRCODE='22023';
  END IF;

  SELECT station.* INTO v_station
  FROM public.station_catalogue station
  WHERE station.id=p_station_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN QUERY SELECT 'not_found'::text, 'not_found'::text;
    RETURN;
  END IF;

  IF v_station.approval_status IS DISTINCT FROM p_expected_status THEN
    RETURN QUERY SELECT 'conflict'::text, v_station.approval_status;
    RETURN;
  END IF;

  IF NOT public.metra_user_has_station_owner_authority_permission(
      p_actor_user_id,p_station_id,'stations.catalogue.review') THEN
    RAISE EXCEPTION 'station_catalogue_review_forbidden' USING ERRCODE='42501';
  END IF;

  v_next_status := p_decision;
  UPDATE public.station_catalogue
  SET approval_status=v_next_status, updated_at=p_occurred_at
  WHERE id=p_station_id;

  INSERT INTO public.station_audit_log(
    entity_type,entity_id,action,actor_id,reason,before_data,after_data,occurred_at
  ) VALUES (
    'station',p_station_id,'catalogue_review_'||v_next_status,p_actor_user_id,p_reason,
    jsonb_build_object(
      'approval_status',v_station.approval_status,
      'operational_status',v_station.operational_status
    ),
    jsonb_build_object(
      'approval_status',v_next_status,
      'operational_status',v_station.operational_status
    ),
    p_occurred_at
  );

  RETURN QUERY SELECT 'success'::text, v_next_status;
END
$function$;

REVOKE ALL ON FUNCTION public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamptz) FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.get_station_audit_log(
  p_station_id uuid, p_limit integer DEFAULT 100
) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  IF p_station_id IS NULL OR p_station_id = '00000000-0000-0000-0000-000000000000'::uuid
     OR p_limit IS NULL OR p_limit < 1 OR p_limit > 250 THEN
    RAISE EXCEPTION 'invalid_station_audit_query' USING ERRCODE='22023';
  END IF;

  RETURN QUERY
  SELECT jsonb_build_object(
    'id', log.id,
    'entity_type', log.entity_type,
    'entity_id', log.entity_id,
    'action', log.action,
    'actor_id', log.actor_id,
    'reason', log.reason,
    'occurred_at', log.occurred_at,
    'target_user_id', COALESCE(log.after_data ->> 'user_id', log.before_data ->> 'user_id'),
    'role_code', COALESCE(
      log.after_data ->> 'assignment_role_code',
      log.after_data ->> 'role_code',
      log.before_data ->> 'assignment_role_code',
      log.before_data ->> 'role_code'
    ),
    'previous_status', log.before_data ->> 'approval_status',
    'resulting_status', log.after_data ->> 'approval_status',
    'valid_from', COALESCE(log.after_data ->> 'valid_from', log.before_data ->> 'valid_from'),
    'valid_to', COALESCE(log.after_data ->> 'valid_to', log.before_data ->> 'valid_to')
  )
  FROM public.station_audit_log log
  WHERE (log.entity_type = 'station' AND log.entity_id = p_station_id)
     OR (log.entity_type = 'station_assignment'
         AND COALESCE(log.after_data ->> 'station_id', log.before_data ->> 'station_id') = p_station_id::text)
  ORDER BY log.occurred_at DESC, log.id DESC
  LIMIT p_limit;
END
$function$;

REVOKE ALL ON FUNCTION public.get_station_audit_log(uuid,integer) FROM PUBLIC;

COMMENT ON SCHEMA public IS 'METRA local operational baseline. Install only in metra_local.';
