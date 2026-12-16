-- Read-only smoke verification for the local METRA operational baseline.
DO $verify$
DECLARE missing text[] := ARRAY[]::text[];
  item record;
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_verification_outside_metra_local';
  END IF;
  FOR item IN SELECT * FROM (VALUES
    ('countries','id'),('countries','country_code'),
    ('meteorological_authorities','id'),('meteorological_authorities','country_id'),
    ('metra_account_states','user_id'),('metra_account_states','account_state'),
    ('metra_auth_credentials','normalized_email'),('metra_auth_credentials','password_hash'),
    ('metra_auth_sessions','refresh_token_hash'),('metra_auth_sessions','expires_at'),
    ('metra_auth_audit_events','event_code'),
    ('metra_user_profiles','user_id'),('metra_role_catalogue','role_code'),
    ('metra_role_permissions','permission_code'),
    ('station_catalogue','id'),('station_catalogue','owner_authority_id'),
    ('station_catalogue','country_id'),('station_catalogue','station_type'),
    ('station_coordinates','station_id'),
    ('authority_memberships','user_id'),('authority_memberships','authority_id'),
    ('station_assignments','user_id'),('station_assignments','station_id'),
    ('permission_grants','user_id'),('permission_grants','authority_id'),
    ('station_audit_log','entity_id'),
    ('authority_access_audit_events','authority_id'),
    ('registration_requests','requested_station_id'),('registration_requests','station_reviewed_by'),('registration_requests','system_reviewed_by'),
    ('registration_audit_events','request_id'),
    ('metra_observations','payload'),('metra_observation_audit_events','observation_id')
  ) AS required(table_name,column_name)
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name=item.table_name
        AND c.column_name=item.column_name
    ) THEN
      missing := array_append(missing,'public.'||item.table_name||'.'||item.column_name);
    END IF;
  END LOOP;
  IF to_regprocedure('public.metra_user_has_station_permission(uuid,uuid,text)') IS NULL THEN
    missing := array_append(missing,'public.metra_user_has_station_permission(uuid,uuid,text)');
  END IF;
  IF to_regprocedure('public.metra_user_has_authority_permission(uuid,uuid,text)') IS NULL THEN
    missing := array_append(missing,'public.metra_user_has_authority_permission(uuid,uuid,text)');
  END IF;
  IF (SELECT count(*) FROM public.metra_role_permissions WHERE (role_code,permission_code) IN (
      ('network_director','stations.catalogue.review'),
      ('station_head','registrations.station.approve'),
      ('system_admin','registrations.system.approve'),
      ('station_head','users.station.view'),
      ('system_admin','users.station.view'),
      ('station_head','users.station.manage'),
      ('system_admin','users.station.manage'),
      ('system_admin','authority.access.review'),
      ('system_admin','authority.access.revoke')
    )) < 9 THEN
    missing := array_append(missing,'reviewed local role-to-permission mappings');
  END IF;
  IF to_regprocedure('public.get_station_registration_queue(uuid,text,integer)') IS NULL
     OR to_regprocedure('public.get_station_registration_audit(uuid,integer)') IS NULL
     OR to_regprocedure('public.get_station_system_registration_queue(uuid,text,integer,uuid)') IS NULL
     OR to_regprocedure('public.get_station_system_registration_audit(uuid,integer,uuid)') IS NULL
     OR to_regprocedure('public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz)') IS NULL THEN
    missing := array_append(missing,'local two-stage registration workflow functions');
  END IF;
  IF to_regprocedure('public.request_station_assignment(uuid,uuid,text,uuid,text,timestamptz,timestamptz)') IS NULL
     OR to_regprocedure('public.decide_station_assignment(uuid,uuid,text,uuid,text,text,timestamptz)') IS NULL
     OR to_regprocedure('public.revoke_station_assignment(uuid,uuid,uuid,text,timestamptz)') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='station_assignments_no_overlapping_active_window') THEN
    missing := array_append(missing,'local station assignment workflow and overlap constraint');
  END IF;
  IF to_regprocedure('public.request_authority_membership(uuid,uuid,text,uuid,text,timestamptz,timestamptz)') IS NULL
     OR to_regprocedure('public.decide_authority_membership(uuid,uuid,uuid,text,text,timestamptz)') IS NULL
     OR to_regprocedure('public.revoke_authority_membership(uuid,uuid,uuid,text,timestamptz)') IS NULL
     OR to_regprocedure('public.request_authority_permission_grant(uuid,uuid,text,text,timestamptz,timestamptz)') IS NULL
     OR to_regprocedure('public.decide_authority_permission_grant(uuid,uuid,uuid,text,text,timestamptz)') IS NULL
     OR to_regprocedure('public.revoke_authority_permission_grant(uuid,uuid,uuid,text,timestamptz)') IS NULL
     OR to_regprocedure('public.get_authority_catalogue()') IS NULL
     OR to_regprocedure('public.get_authority_membership_roles(uuid)') IS NULL
     OR to_regprocedure('public.get_authority_permission_options(uuid,uuid)') IS NULL
     OR to_regprocedure('public.get_authority_access_audit(uuid,uuid,integer)') IS NULL
     OR to_regprocedure('public.get_authority_access_queue(uuid,text,uuid,integer)') IS NULL THEN
    missing := array_append(missing,'local authority access lifecycle and read-model functions');
  END IF;
  IF to_regprocedure('public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamptz)') IS NULL THEN
    missing := array_append(missing,'public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamptz)');
  END IF;
  IF to_regprocedure('public.get_station_audit_log(uuid,integer)') IS NULL THEN
    missing := array_append(missing,'public.get_station_audit_log(uuid,integer)');
  END IF;
  IF to_regprocedure('public.get_metra_account_access_context(uuid)') IS NULL THEN
    missing := array_append(missing,'public.get_metra_account_access_context(uuid)');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid=to_regclass('public.metra_auth_audit_events')
      AND tgname='metra_auth_audit_no_update'
      AND NOT tgisinternal
  ) THEN
    missing := array_append(missing,'append-only authentication audit trigger');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid=to_regclass('public.metra_auth_credentials')
      AND conname='metra_auth_credentials_normalized_email_check'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid=to_regclass('public.metra_auth_sessions')
      AND conname='metra_auth_sessions_refresh_token_hash_check'
  ) THEN
    missing := array_append(missing,'local authentication credential/session constraints');
  END IF;
  IF cardinality(missing)>0 THEN
    RAISE EXCEPTION 'METRA local baseline incomplete: %',array_to_string(missing,', ')
      USING ERRCODE='55000';
  END IF;
END
$verify$;
SELECT 'metra_local_operational_baseline_verified' AS result;
