DO $role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'metra_local_api') THEN
    EXECUTE 'CREATE ROLE metra_local_api NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE';
  END IF;
END
$role$;

-- Local two-stage registration review. These functions replace only the
-- missing Supabase RPC execution layer for the explicitly local metra_local DB.
DO $guard$
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_registration_workflow_outside_metra_local';
  END IF;
END
$guard$;

ALTER TABLE public.registration_requests
  ADD COLUMN IF NOT EXISTS station_reviewed_by uuid,
  ADD COLUMN IF NOT EXISTS station_reviewed_at timestamptz,
  ADD COLUMN IF NOT EXISTS system_reviewed_by uuid,
  ADD COLUMN IF NOT EXISTS system_reviewed_at timestamptz;

CREATE INDEX IF NOT EXISTS registration_requests_system_queue_idx
  ON public.registration_requests(requested_station_id, submitted_at, id)
  WHERE status = 'pending_system_approval';

CREATE OR REPLACE FUNCTION public.get_station_registration_queue(
  p_station_id uuid, p_expected_status text, p_limit integer DEFAULT 50
) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  IF p_station_id IS NULL OR p_expected_status IS NULL
     OR p_expected_status NOT IN ('pending_station_approval','pending_system_approval')
     OR p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'invalid_registration_queue_query' USING ERRCODE='22023';
  END IF;

  RETURN QUERY
  SELECT jsonb_build_object(
    'id', r.id,
    'user_id', r.user_id,
    'requested_station_id', r.requested_station_id,
    'requested_role_code', r.requested_role_code,
    'status', r.status,
    'phone_snapshot', r.phone_snapshot,
    'terms_version', r.terms_version,
    'submitted_at', r.submitted_at,
    'metra_user_profiles', CASE WHEN p.user_id IS NULL THEN NULL ELSE jsonb_build_object(
      'first_name', p.first_name, 'father_name', p.father_name, 'last_name', p.last_name
    ) END,
    'metra_role_catalogue', jsonb_build_object(
      'name_ar', role.name_ar, 'name_en', role.name_en
    ),
    'station_catalogue', jsonb_build_object(
      'name_ar', station.name_ar, 'name_en', station.name_en,
      'local_station_code', station.local_station_code
    )
  )
  FROM public.registration_requests r
  LEFT JOIN public.metra_user_profiles p ON p.user_id = r.user_id
  JOIN public.metra_role_catalogue role ON role.role_code = r.requested_role_code
  JOIN public.station_catalogue station ON station.id = r.requested_station_id
  WHERE r.requested_station_id = p_station_id AND r.status = p_expected_status
  ORDER BY r.submitted_at ASC, r.id ASC
  LIMIT p_limit;
END
$function$;

CREATE OR REPLACE FUNCTION public.get_station_registration_audit(
  p_station_id uuid, p_limit integer DEFAULT 100
) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  IF p_station_id IS NULL OR p_limit IS NULL OR p_limit < 1 OR p_limit > 200 THEN
    RAISE EXCEPTION 'invalid_registration_audit_query' USING ERRCODE='22023';
  END IF;

  RETURN QUERY
  SELECT jsonb_build_object(
    'id', e.id, 'request_id', e.request_id, 'user_id', e.user_id,
    'actor_user_id', e.actor_user_id, 'event_type', e.event_type,
    'terms_version', e.terms_version, 'decision_note', e.decision_note,
    'occurred_at', e.occurred_at
  )
  FROM public.registration_audit_events e
  JOIN public.registration_requests r ON r.id = e.request_id
  WHERE r.requested_station_id = p_station_id
  ORDER BY e.occurred_at DESC, e.id DESC
  LIMIT p_limit;
END
$function$;

CREATE OR REPLACE FUNCTION public.get_station_system_registration_queue(
  p_station_id uuid, p_expected_status text, p_limit integer DEFAULT 50,
  p_actor_user_id uuid DEFAULT NULL
) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  IF p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_expected_status IS DISTINCT FROM 'pending_system_approval'
     OR p_limit IS NULL OR p_limit < 1 OR p_limit > 100
     OR NOT public.metra_user_has_station_owner_authority_permission(
       p_actor_user_id, p_station_id, 'registrations.system.approve'
     ) THEN
    RAISE EXCEPTION 'system_registration_queue_forbidden_or_invalid' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT item FROM public.get_station_registration_queue(
    p_station_id, 'pending_system_approval', p_limit
  ) item;
END
$function$;

CREATE OR REPLACE FUNCTION public.get_station_system_registration_audit(
  p_station_id uuid, p_limit integer DEFAULT 100,
  p_actor_user_id uuid DEFAULT NULL
) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  IF p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_limit IS NULL OR p_limit < 1 OR p_limit > 200
     OR NOT public.metra_user_has_station_owner_authority_permission(
       p_actor_user_id, p_station_id, 'registrations.system.approve'
     ) THEN
    RAISE EXCEPTION 'system_registration_audit_forbidden_or_invalid' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT item FROM public.get_station_registration_audit(p_station_id, p_limit) item;
END
$function$;

CREATE OR REPLACE FUNCTION public.decide_metra_registration_for_station(
  p_request_id uuid,
  p_station_id uuid,
  p_expected_status text,
  p_actor_user_id uuid,
  p_decision text,
  p_note text,
  p_occurred_at timestamptz
) RETURNS TABLE(result_status text, resulting_status text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public, private
AS $function$
DECLARE
  v_request public.registration_requests%ROWTYPE;
  v_next_status text;
  v_authority_id uuid;
  v_now timestamptz := clock_timestamp();
  v_membership_id uuid;
  v_assignment_id uuid;
  v_rows integer;
BEGIN
  IF p_request_id IS NULL OR p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_actor_user_id = '00000000-0000-0000-0000-000000000000'::uuid
     OR p_expected_status IS NULL
     OR p_expected_status NOT IN ('pending_station_approval','pending_system_approval')
     OR p_decision IS NULL OR p_decision NOT IN ('approve','reject')
     OR p_occurred_at IS NULL
     OR (p_note IS NOT NULL AND (length(p_note) > 2000 OR p_note ~ '[[:cntrl:]]'))
     OR (p_decision = 'reject' AND nullif(btrim(p_note), '') IS NULL) THEN
    RAISE EXCEPTION 'invalid_registration_decision_request' USING ERRCODE='22023';
  END IF;

  SELECT r.* INTO v_request
  FROM public.registration_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'not_found'::text, NULL::text;
    RETURN;
  END IF;

  IF v_request.requested_station_id IS DISTINCT FROM p_station_id
     OR v_request.user_id = p_actor_user_id THEN
    RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
    RETURN;
  END IF;
  IF v_request.status IS DISTINCT FROM p_expected_status THEN
    RETURN QUERY SELECT 'conflict'::text, v_request.status;
    RETURN;
  END IF;

  SELECT s.owner_authority_id INTO v_authority_id
  FROM public.station_catalogue s
  JOIN public.meteorological_authorities a
    ON a.id=s.owner_authority_id AND a.country_id=s.country_id
  JOIN public.countries c ON c.id=s.country_id
  WHERE s.id=p_station_id AND s.is_demo=false
    AND s.approval_status='approved' AND s.operational_status='active'
    AND a.is_active=true AND c.is_active=true
  FOR SHARE OF s,a,c;
  IF v_authority_id IS NULL THEN
    RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
    RETURN;
  END IF;

  PERFORM 1 FROM public.metra_account_states account
  WHERE account.user_id=p_actor_user_id AND account.account_state='active'
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
    RETURN;
  END IF;

  IF p_expected_status = 'pending_station_approval' THEN
    PERFORM 1
    FROM public.authority_memberships membership
    JOIN public.metra_role_catalogue role
      ON role.role_code=membership.membership_role_code AND role.is_active=true
    JOIN public.metra_role_permissions role_permission
      ON role_permission.role_code=role.role_code
     AND role_permission.permission_code='registrations.station.approve'
    WHERE membership.user_id=p_actor_user_id
      AND membership.authority_id=v_authority_id
      AND membership.approval_status='approved'
      AND membership.valid_from<=v_now
      AND (membership.valid_to IS NULL OR membership.valid_to>v_now)
    FOR SHARE OF membership,role,role_permission;
    IF NOT FOUND THEN
      RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
      RETURN;
    END IF;

    PERFORM 1
    FROM public.station_assignments assignment
    JOIN public.metra_role_catalogue assignment_role
      ON assignment_role.role_code=assignment.assignment_role_code
     AND assignment_role.is_active=true
    JOIN public.metra_role_permissions assignment_permission
      ON assignment_permission.role_code=assignment_role.role_code
     AND assignment_permission.permission_code='registrations.station.approve'
    WHERE assignment.user_id=p_actor_user_id
      AND assignment.station_id=p_station_id
      AND assignment.authority_id=v_authority_id
      AND assignment.approval_status='approved'
      AND assignment.valid_from<=v_now
      AND (assignment.valid_to IS NULL OR assignment.valid_to>v_now)
    FOR SHARE OF assignment,assignment_role,assignment_permission;
    IF NOT FOUND THEN
      RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
      RETURN;
    END IF;

    PERFORM 1 FROM public.permission_grants permission
    WHERE permission.user_id=p_actor_user_id
      AND permission.authority_id=v_authority_id
      AND permission.permission_code='registrations.station.approve'
      AND permission.approval_status='approved'
      AND permission.revoked_at IS NULL
      AND permission.valid_from<=v_now
      AND (permission.valid_to IS NULL OR permission.valid_to>v_now)
    FOR SHARE;
    IF NOT FOUND THEN
      RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
      RETURN;
    END IF;
  ELSE
    IF v_request.station_reviewed_by IS NULL
       OR v_request.station_reviewed_by = p_actor_user_id THEN
      RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
      RETURN;
    END IF;

    PERFORM 1
    FROM public.authority_memberships membership
    JOIN public.metra_role_catalogue role
      ON role.role_code=membership.membership_role_code AND role.is_active=true
    JOIN public.metra_role_permissions role_permission
      ON role_permission.role_code=role.role_code
     AND role_permission.permission_code='registrations.system.approve'
    WHERE membership.user_id=p_actor_user_id
      AND membership.authority_id=v_authority_id
      AND membership.approval_status='approved'
      AND membership.valid_from<=v_now
      AND (membership.valid_to IS NULL OR membership.valid_to>v_now)
    FOR SHARE OF membership,role,role_permission;
    IF NOT FOUND THEN
      RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
      RETURN;
    END IF;

    PERFORM 1 FROM public.permission_grants permission
    WHERE permission.user_id=p_actor_user_id
      AND permission.authority_id=v_authority_id
      AND permission.permission_code='registrations.system.approve'
      AND permission.approval_status='approved'
      AND permission.revoked_at IS NULL
      AND permission.valid_from<=v_now
      AND (permission.valid_to IS NULL OR permission.valid_to>v_now)
    FOR SHARE;
    IF NOT FOUND THEN
      RETURN QUERY SELECT 'unauthorized'::text, NULL::text;
      RETURN;
    END IF;
  END IF;

  IF p_decision = 'approve' THEN
    v_next_status := CASE
      WHEN p_expected_status = 'pending_station_approval' THEN 'pending_system_approval'
      ELSE 'approved'
    END;
  ELSE
    v_next_status := 'rejected';
  END IF;

  IF p_expected_status = 'pending_station_approval' THEN
    UPDATE public.registration_requests
    SET status = v_next_status,
        station_reviewed_by = p_actor_user_id,
        station_reviewed_at = v_now,
        reviewed_by = CASE WHEN p_decision='reject' THEN p_actor_user_id ELSE reviewed_by END,
        reviewed_at = CASE WHEN p_decision='reject' THEN v_now ELSE reviewed_at END,
        review_note = NULLIF(btrim(p_note), '')
    WHERE id = p_request_id AND status = p_expected_status;
  ELSE
    UPDATE public.registration_requests
    SET status = v_next_status,
        system_reviewed_by = p_actor_user_id,
        system_reviewed_at = v_now,
        reviewed_by = p_actor_user_id,
        reviewed_at = v_now,
        review_note = NULLIF(btrim(p_note), '')
    WHERE id = p_request_id AND status = p_expected_status;
  END IF;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN
    RETURN QUERY SELECT 'conflict'::text, NULL::text;
    RETURN;
  END IF;

  IF v_next_status = 'rejected' THEN
    UPDATE public.metra_account_states
    SET account_state='rejected', state_reason='registration_rejected', updated_at=v_now
    WHERE user_id=v_request.user_id AND account_state='pending';
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
      RAISE EXCEPTION 'registration_account_state_conflict' USING ERRCODE='40001';
    END IF;
  ELSIF v_next_status = 'approved' THEN
    UPDATE public.metra_account_states
    SET account_state='active', state_reason=NULL, updated_at=v_now
    WHERE user_id=v_request.user_id AND account_state='pending';
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
      RAISE EXCEPTION 'registration_account_state_conflict' USING ERRCODE='40001';
    END IF;

    SELECT id INTO v_membership_id
    FROM public.authority_memberships
    WHERE user_id=v_request.user_id AND authority_id=v_authority_id
      AND membership_role_code=v_request.requested_role_code
      AND approval_status='approved'
      AND valid_from<=v_now AND (valid_to IS NULL OR valid_to>v_now)
    ORDER BY created_at DESC, id DESC
    LIMIT 1
    FOR UPDATE;

    IF v_membership_id IS NULL THEN
      INSERT INTO public.authority_memberships(
        user_id,authority_id,membership_role_code,approval_status,
        valid_from,requested_by,reason,approved_by,reviewed_at
      ) VALUES (
        v_request.user_id,v_authority_id,v_request.requested_role_code,'approved',
        v_now,v_request.user_id,'registration approved',p_actor_user_id,v_now
      ) RETURNING id INTO v_membership_id;

      INSERT INTO public.authority_access_audit_events(
        target_kind,target_id,authority_id,subject_user_id,actor_user_id,
        action_code,from_status,to_status,reason,occurred_at
      ) VALUES (
        'membership',v_membership_id,v_authority_id,v_request.user_id,p_actor_user_id,
        'approved',NULL,'approved','registration approved',p_occurred_at
      );
    END IF;

    INSERT INTO public.station_assignments(
      user_id,station_id,authority_id,assignment_role_code,approval_status,
      valid_from,requested_by,reason,approved_by,reviewed_at
    ) VALUES (
      v_request.user_id,p_station_id,v_authority_id,v_request.requested_role_code,'approved',
      v_now,v_request.user_id,'registration approved',p_actor_user_id,v_now
    ) RETURNING id INTO v_assignment_id;

    INSERT INTO public.station_audit_log(
      entity_type,entity_id,action,actor_id,reason,after_data,occurred_at
    ) VALUES (
      'station_assignment',v_assignment_id,'registration_assignment_approved',
      p_actor_user_id,'registration approved',
      jsonb_build_object(
        'station_id',p_station_id,'user_id',v_request.user_id,
        'authority_id',v_authority_id,'assignment_role_code',v_request.requested_role_code,
        'approval_status','approved'
      ),p_occurred_at
    );
  END IF;

  INSERT INTO public.registration_audit_events(
    request_id,user_id,actor_user_id,event_type,terms_version,decision_note,occurred_at
  ) VALUES (
    p_request_id,v_request.user_id,p_actor_user_id,
    CASE
      WHEN p_expected_status='pending_station_approval' AND p_decision='approve' THEN 'station_approved'
      WHEN p_expected_status='pending_station_approval' THEN 'station_rejected'
      WHEN p_decision='approve' THEN 'system_approved'
      ELSE 'system_rejected'
    END,
    v_request.terms_version,NULLIF(btrim(p_note),''),p_occurred_at
  );

  RETURN QUERY SELECT 'committed'::text,v_next_status;
END
$function$;

REVOKE ALL ON FUNCTION public.get_station_registration_queue(uuid,text,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_station_registration_audit(uuid,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_station_system_registration_queue(uuid,text,integer,uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_station_system_registration_audit(uuid,integer,uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_station_registration_queue(uuid,text,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_registration_audit(uuid,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_system_registration_queue(uuid,text,integer,uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_system_registration_audit(uuid,integer,uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz) TO metra_local_api;


DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname='station_assignments_no_overlapping_active_window'
      AND conrelid='public.station_assignments'::regclass
  ) THEN
    ALTER TABLE public.station_assignments
      ADD CONSTRAINT station_assignments_no_overlapping_active_window
      EXCLUDE USING gist (
        user_id WITH =,
        station_id WITH =,
        (tstzrange(valid_from, COALESCE(valid_to, 'infinity'::timestamptz), '[)')) WITH &&
      )
      WHERE (approval_status IN ('pending','approved'));
  END IF;
END
$constraint$;

CREATE OR REPLACE FUNCTION public.request_station_assignment(
  p_user_id uuid,p_station_id uuid,p_role_code text,p_actor_user_id uuid,
  p_reason text,p_valid_from timestamptz,p_valid_to timestamptz
) RETURNS TABLE(result_status text,assignment_id uuid)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,private
AS $function$
DECLARE
  v_authority_id uuid;
  v_assignment_id uuid;
  v_now timestamptz:=clock_timestamp();
BEGIN
  IF p_user_id IS NULL OR p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_user_id=p_actor_user_id
     OR p_role_code IS NULL OR p_role_code NOT IN ('observer','station_auditor')
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000
     OR p_reason<>btrim(p_reason) OR p_reason ~ '[[:cntrl:]]'
     OR p_valid_from IS NULL
     OR (p_valid_to IS NOT NULL AND p_valid_to<=p_valid_from) THEN
    RAISE EXCEPTION 'invalid_station_assignment_request' USING ERRCODE='22023';
  END IF;

  IF public.metra_user_has_station_permission(
    p_actor_user_id,p_station_id,'users.station.manage'
  ) IS DISTINCT FROM true THEN
    RETURN QUERY SELECT 'unauthorized'::text,NULL::uuid;
    RETURN;
  END IF;

  SELECT s.owner_authority_id INTO v_authority_id
  FROM public.station_catalogue s
  JOIN public.meteorological_authorities authority ON authority.id=s.owner_authority_id
  WHERE s.id=p_station_id AND s.approval_status='approved'
    AND s.operational_status='active' AND s.is_demo=false
    AND authority.is_active=true
  FOR SHARE OF s,authority;
  IF v_authority_id IS NULL THEN
    RETURN QUERY SELECT 'station_not_available'::text,NULL::uuid;
    RETURN;
  END IF;

  PERFORM 1 FROM public.metra_account_states state
  WHERE state.user_id=p_user_id AND state.account_state='active'
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'target_account_not_active'::text,NULL::uuid;
    RETURN;
  END IF;

  PERFORM 1
  FROM public.authority_memberships membership
  JOIN public.metra_role_catalogue membership_role
    ON membership_role.role_code=membership.membership_role_code
  WHERE membership.user_id=p_user_id AND membership.authority_id=v_authority_id
    AND membership.approval_status='approved'
    AND membership.valid_from<=v_now
    AND (membership.valid_to IS NULL OR membership.valid_to>v_now)
    AND membership_role.is_active=true
  FOR SHARE OF membership;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'target_authority_membership_required'::text,NULL::uuid;
    RETURN;
  END IF;

  PERFORM 1 FROM public.metra_role_catalogue role
  WHERE role.role_code=p_role_code AND role.is_active=true;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'assignment_role_unavailable'::text,NULL::uuid;
    RETURN;
  END IF;

  INSERT INTO public.station_assignments(
    user_id,station_id,authority_id,assignment_role_code,
    approval_status,valid_from,valid_to,requested_by,reason
  ) VALUES (
    p_user_id,p_station_id,v_authority_id,p_role_code,
    'pending',p_valid_from,p_valid_to,p_actor_user_id,btrim(p_reason)
  ) RETURNING id INTO v_assignment_id;

  INSERT INTO public.station_audit_log(
    entity_type,entity_id,action,actor_id,reason,before_data,after_data,occurred_at
  ) VALUES (
    'station_assignment',v_assignment_id,'assignment_requested',
    p_actor_user_id,btrim(p_reason),NULL,
    jsonb_build_object(
      'user_id',p_user_id,'station_id',p_station_id,
      'authority_id',v_authority_id,'role_code',p_role_code,
      'approval_status','pending','valid_from',p_valid_from,'valid_to',p_valid_to
    ),v_now
  );
  RETURN QUERY SELECT 'created'::text,v_assignment_id;
EXCEPTION WHEN exclusion_violation THEN
  RETURN QUERY SELECT 'conflict'::text,NULL::uuid;
END
$function$;

CREATE OR REPLACE FUNCTION public.decide_station_assignment(
  p_assignment_id uuid,p_station_id uuid,p_expected_status text,
  p_actor_user_id uuid,p_decision text,p_note text,p_occurred_at timestamptz
) RETURNS TABLE(result_status text,resulting_status text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,private
AS $function$
DECLARE
  v_assignment public.station_assignments%ROWTYPE;
  v_authority_id uuid;
  v_now timestamptz:=clock_timestamp();
  v_next_status text;
BEGIN
  IF p_assignment_id IS NULL OR p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_expected_status IS DISTINCT FROM 'pending'
     OR p_decision IS NULL OR p_decision NOT IN ('approve','reject')
     OR p_occurred_at IS NULL
     OR (p_note IS NOT NULL AND (length(p_note)>2000 OR p_note ~ '[[:cntrl:]]'))
     OR (p_decision='reject' AND nullif(btrim(p_note),'') IS NULL) THEN
    RAISE EXCEPTION 'invalid_station_assignment_decision' USING ERRCODE='22023';
  END IF;

  SELECT assignment.* INTO v_assignment
  FROM public.station_assignments assignment
  WHERE assignment.id=p_assignment_id AND assignment.station_id=p_station_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'not_found'::text,NULL::text;
    RETURN;
  END IF;
  IF v_assignment.approval_status<>p_expected_status THEN
    RETURN QUERY SELECT 'conflict'::text,v_assignment.approval_status;
    RETURN;
  END IF;
  IF v_assignment.user_id=p_actor_user_id OR v_assignment.requested_by=p_actor_user_id THEN
    RETURN QUERY SELECT 'unauthorized'::text,v_assignment.approval_status;
    RETURN;
  END IF;
  IF public.metra_user_has_station_permission(
    p_actor_user_id,p_station_id,'users.station.manage'
  ) IS DISTINCT FROM true THEN
    RETURN QUERY SELECT 'unauthorized'::text,v_assignment.approval_status;
    RETURN;
  END IF;

  SELECT s.owner_authority_id INTO v_authority_id
  FROM public.station_catalogue s
  JOIN public.meteorological_authorities authority ON authority.id=s.owner_authority_id
  WHERE s.id=p_station_id AND s.owner_authority_id=v_assignment.authority_id
    AND s.approval_status='approved' AND s.operational_status='active'
    AND s.is_demo=false AND authority.is_active=true
  FOR SHARE OF s,authority;
  IF v_authority_id IS NULL THEN
    RETURN QUERY SELECT 'conflict'::text,v_assignment.approval_status;
    RETURN;
  END IF;

  PERFORM 1 FROM public.metra_account_states state
  WHERE state.user_id=v_assignment.user_id AND state.account_state='active'
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'conflict'::text,v_assignment.approval_status;
    RETURN;
  END IF;

  PERFORM 1
  FROM public.authority_memberships membership
  JOIN public.metra_role_catalogue membership_role
    ON membership_role.role_code=membership.membership_role_code
  WHERE membership.user_id=v_assignment.user_id
    AND membership.authority_id=v_authority_id
    AND membership.approval_status='approved'
    AND membership.valid_from<=v_now
    AND (membership.valid_to IS NULL OR membership.valid_to>v_now)
    AND membership_role.is_active=true
  FOR SHARE OF membership;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'conflict'::text,v_assignment.approval_status;
    RETURN;
  END IF;

  PERFORM 1 FROM public.metra_role_catalogue role
  WHERE role.role_code=v_assignment.assignment_role_code
    AND role.is_active=true AND role.role_code IN ('observer','station_auditor')
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'conflict'::text,v_assignment.approval_status;
    RETURN;
  END IF;

  v_next_status:=CASE WHEN p_decision='approve' THEN 'approved' ELSE 'rejected' END;
  UPDATE public.station_assignments
  SET approval_status=v_next_status,approved_by=p_actor_user_id,
      reviewed_at=v_now,updated_at=v_now
  WHERE id=p_assignment_id;

  INSERT INTO public.station_audit_log(
    entity_type,entity_id,action,actor_id,reason,before_data,after_data,occurred_at
  ) VALUES (
    'station_assignment',p_assignment_id,
    CASE WHEN p_decision='approve' THEN 'assignment_approved' ELSE 'assignment_rejected' END,
    p_actor_user_id,nullif(btrim(p_note),''),
    to_jsonb(v_assignment),
    jsonb_build_object(
      'id',p_assignment_id,'user_id',v_assignment.user_id,
      'station_id',v_assignment.station_id,'authority_id',v_assignment.authority_id,
      'role_code',v_assignment.assignment_role_code,'approval_status',v_next_status,
      'approved_by',p_actor_user_id,'reviewed_at',v_now
    ),v_now
  );
  RETURN QUERY SELECT 'committed'::text,v_next_status;
END
$function$;

CREATE OR REPLACE FUNCTION public.revoke_station_assignment(
  p_assignment_id uuid,p_station_id uuid,p_actor_user_id uuid,
  p_reason text,p_occurred_at timestamptz
) RETURNS TABLE(result_status text,resulting_status text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public,private
AS $function$
DECLARE
  v_assignment public.station_assignments%ROWTYPE;
  v_now timestamptz:=clock_timestamp();
BEGIN
  IF p_assignment_id IS NULL OR p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000
     OR p_reason<>btrim(p_reason) OR p_reason ~ '[[:cntrl:]]'
     OR p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'invalid_station_assignment_revocation' USING ERRCODE='22023';
  END IF;

  SELECT assignment.* INTO v_assignment
  FROM public.station_assignments assignment
  WHERE assignment.id=p_assignment_id AND assignment.station_id=p_station_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'not_found'::text,NULL::text;
    RETURN;
  END IF;
  IF v_assignment.approval_status<>'approved' THEN
    RETURN QUERY SELECT 'conflict'::text,v_assignment.approval_status;
    RETURN;
  END IF;
  IF v_assignment.user_id=p_actor_user_id THEN
    RETURN QUERY SELECT 'unauthorized'::text,v_assignment.approval_status;
    RETURN;
  END IF;
  IF public.metra_user_has_station_permission(
    p_actor_user_id,p_station_id,'users.station.manage'
  ) IS DISTINCT FROM true THEN
    RETURN QUERY SELECT 'unauthorized'::text,v_assignment.approval_status;
    RETURN;
  END IF;

  UPDATE public.station_assignments
  SET approval_status='revoked',updated_at=v_now
  WHERE id=p_assignment_id;

  INSERT INTO public.station_audit_log(
    entity_type,entity_id,action,actor_id,reason,before_data,after_data,occurred_at
  ) VALUES (
    'station_assignment',p_assignment_id,'assignment_revoked',
    p_actor_user_id,btrim(p_reason),to_jsonb(v_assignment),
    jsonb_build_object(
      'id',p_assignment_id,'user_id',v_assignment.user_id,
      'station_id',v_assignment.station_id,'authority_id',v_assignment.authority_id,
      'role_code',v_assignment.assignment_role_code,'approval_status','revoked'
    ),v_now
  );
  RETURN QUERY SELECT 'committed'::text,'revoked'::text;
END
$function$;

REVOKE ALL ON FUNCTION public.request_station_assignment(uuid,uuid,text,uuid,text,timestamptz,timestamptz) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.decide_station_assignment(uuid,uuid,text,uuid,text,text,timestamptz) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.revoke_station_assignment(uuid,uuid,uuid,text,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.request_station_assignment(uuid,uuid,text,uuid,text,timestamptz,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_station_assignment(uuid,uuid,text,uuid,text,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.revoke_station_assignment(uuid,uuid,uuid,text,timestamptz) TO metra_local_api;




-- Local authority membership and permission-grant lifecycle/read models.
DROP FUNCTION IF EXISTS public.decide_authority_membership(uuid,uuid,text,text,timestamptz);
DROP FUNCTION IF EXISTS public.revoke_authority_membership(uuid,uuid,text,timestamptz);
DROP FUNCTION IF EXISTS public.decide_authority_permission_grant(uuid,uuid,text,text,timestamptz);
DROP FUNCTION IF EXISTS public.revoke_authority_permission_grant(uuid,uuid,text,timestamptz);

CREATE OR REPLACE FUNCTION public.request_authority_membership(p_user_id uuid, p_authority_id uuid, p_role_code text, p_requested_by uuid, p_reason text, p_valid_from timestamp with time zone DEFAULT clock_timestamp(), p_valid_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v_requestable boolean; v_id uuid; v_now timestamptz:=clock_timestamp();
BEGIN
 IF p_user_id IS NULL OR p_authority_id IS NULL OR p_requested_by IS NULL OR p_role_code IS NULL
  OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000 OR p_reason~'[[:cntrl:]]'
  OR p_valid_from IS NULL OR(p_valid_to IS NOT NULL AND p_valid_to<=p_valid_from)
 THEN RAISE EXCEPTION 'invalid_authority_membership_request' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.meteorological_authorities a JOIN public.countries c ON c.id=a.country_id
  WHERE a.id=p_authority_id AND a.is_active AND c.is_active FOR SHARE OF a,c;
 IF NOT FOUND THEN RAISE EXCEPTION 'authority_unavailable' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.metra_account_states s WHERE s.user_id=p_user_id AND s.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'membership_subject_not_active' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.metra_account_states s WHERE s.user_id=p_requested_by AND s.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'membership_requester_not_active' USING ERRCODE='42501'; END IF;
 SELECT is_requestable INTO v_requestable FROM public.metra_role_catalogue WHERE role_code=p_role_code AND is_active FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'membership_role_unavailable' USING ERRCODE='22023'; END IF;
 IF p_user_id=p_requested_by THEN
  IF NOT v_requestable THEN RAISE EXCEPTION 'role_requires_privileged_sponsorship' USING ERRCODE='42501'; END IF;
 ELSE
  IF NOT public.metra_user_has_authority_permission(p_requested_by,p_authority_id,'authority.access.review')
   THEN RAISE EXCEPTION 'membership_sponsorship_forbidden' USING ERRCODE='42501'; END IF;
 END IF;
 INSERT INTO public.authority_memberships(user_id,authority_id,membership_role_code,approval_status,valid_from,valid_to,requested_by,reason)
 VALUES(p_user_id,p_authority_id,p_role_code,'pending',p_valid_from,p_valid_to,p_requested_by,btrim(p_reason)) RETURNING id INTO v_id;
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,occurred_at)
 VALUES('membership',v_id,p_authority_id,p_user_id,p_requested_by,'requested',NULL,'pending',btrim(p_reason),v_now);
 RETURN v_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.decide_authority_membership(p_membership_id uuid, p_authority_id uuid, p_actor_user_id uuid, p_decision text, p_reason text, p_occurred_at timestamp with time zone DEFAULT clock_timestamp())
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v public.authority_memberships%ROWTYPE; n timestamptz:=clock_timestamp();
BEGIN
 IF p_membership_id IS NULL OR p_authority_id IS NULL OR p_actor_user_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approve','reject')
  OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000 OR p_reason~'[[:cntrl:]]' OR p_occurred_at IS NULL
 THEN RAISE EXCEPTION 'invalid_authority_membership_decision' USING ERRCODE='22023'; END IF;
 SELECT * INTO v FROM public.authority_memberships WHERE id=p_membership_id FOR UPDATE;
 IF NOT FOUND THEN RETURN 'not_found'; END IF;
 IF v.authority_id IS DISTINCT FROM p_authority_id THEN RETURN 'unauthorized'; END IF;
 IF v.approval_status<>'pending' THEN RETURN 'conflict'; END IF;
 IF p_actor_user_id=v.requested_by OR p_actor_user_id=v.user_id THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.metra_account_states a WHERE a.user_id=p_actor_user_id AND a.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code AND rp.permission_code='authority.access.review'
  JOIN public.permission_grants g ON g.user_id=m.user_id AND g.authority_id=m.authority_id
   AND g.permission_code='authority.access.review' AND g.approval_status='approved' AND g.revoked_at IS NULL
   AND g.valid_from<=n AND(g.valid_to IS NULL OR g.valid_to>n)
  WHERE m.user_id=p_actor_user_id AND m.authority_id=v.authority_id AND m.approval_status='approved'
   AND m.valid_from<=n AND(m.valid_to IS NULL OR m.valid_to>n) FOR SHARE OF m,r,rp,g;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 UPDATE public.authority_memberships SET approval_status=CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
  approved_by=p_actor_user_id,reviewed_at=p_occurred_at WHERE id=p_membership_id AND approval_status='pending';
 IF NOT FOUND THEN RETURN 'conflict'; END IF;
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,occurred_at)
 VALUES('membership',p_membership_id,v.authority_id,v.user_id,p_actor_user_id,
  CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,'pending',
  CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,btrim(p_reason),p_occurred_at);
 RETURN 'committed';
END $function$
;

CREATE OR REPLACE FUNCTION public.revoke_authority_membership(p_membership_id uuid, p_authority_id uuid, p_actor_user_id uuid, p_reason text, p_occurred_at timestamp with time zone DEFAULT clock_timestamp())
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v public.authority_memberships%ROWTYPE; n timestamptz:=clock_timestamp();
BEGIN
 IF p_membership_id IS NULL OR p_authority_id IS NULL OR p_actor_user_id IS NULL OR p_reason IS NULL
  OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000 OR p_reason~'[[:cntrl:]]' OR p_occurred_at IS NULL
 THEN RAISE EXCEPTION 'invalid_authority_membership_revocation' USING ERRCODE='22023'; END IF;
 SELECT * INTO v FROM public.authority_memberships WHERE id=p_membership_id FOR UPDATE;
 IF NOT FOUND THEN RETURN 'not_found'; END IF;
 IF v.authority_id IS DISTINCT FROM p_authority_id THEN RETURN 'unauthorized'; END IF;
 IF v.approval_status<>'approved' THEN RETURN 'conflict'; END IF;
 IF p_actor_user_id=v.user_id THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.metra_account_states a WHERE a.user_id=p_actor_user_id AND a.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code AND rp.permission_code='authority.access.revoke'
  JOIN public.permission_grants g ON g.user_id=m.user_id AND g.authority_id=m.authority_id
   AND g.permission_code='authority.access.revoke' AND g.approval_status='approved' AND g.revoked_at IS NULL
   AND g.valid_from<=n AND(g.valid_to IS NULL OR g.valid_to>n)
  WHERE m.user_id=p_actor_user_id AND m.authority_id=v.authority_id AND m.approval_status='approved'
   AND m.valid_from<=n AND(m.valid_to IS NULL OR m.valid_to>n) FOR SHARE OF m,r,rp,g;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 UPDATE public.authority_memberships SET approval_status='revoked' WHERE id=p_membership_id AND approval_status='approved';
 WITH revoked AS (
  UPDATE public.permission_grants SET approval_status='revoked',revoked_at=GREATEST(clock_timestamp(),created_at)
   WHERE user_id=v.user_id AND authority_id=v.authority_id AND approval_status='approved' AND revoked_at IS NULL
   RETURNING id,permission_code
 )
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,metadata,occurred_at)
 SELECT 'permission_grant',id,v.authority_id,v.user_id,p_actor_user_id,'revoked','approved','revoked',
  btrim(p_reason),jsonb_build_object('permission_code',permission_code,'cause','membership_revoked'),p_occurred_at FROM revoked;
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,occurred_at)
 VALUES('membership',p_membership_id,v.authority_id,v.user_id,p_actor_user_id,'revoked','approved','revoked',btrim(p_reason),p_occurred_at);
 RETURN 'committed';
END $function$
;

CREATE OR REPLACE FUNCTION public.request_authority_permission_grant(p_user_id uuid, p_authority_id uuid, p_permission_code text, p_reason text, p_valid_from timestamp with time zone DEFAULT clock_timestamp(), p_valid_to timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v_id uuid; n timestamptz:=clock_timestamp();
BEGIN
 IF p_user_id IS NULL OR p_authority_id IS NULL OR p_permission_code IS NULL
  OR length(btrim(p_permission_code)) NOT BETWEEN 1 AND 128 OR p_reason IS NULL
  OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000 OR p_reason~'[[:cntrl:]]'
  OR p_valid_from IS NULL OR(p_valid_to IS NOT NULL AND p_valid_to<=p_valid_from)
 THEN RAISE EXCEPTION 'invalid_authority_permission_request' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.metra_account_states a WHERE a.user_id=p_user_id AND a.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'permission_subject_not_active' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.meteorological_authorities a JOIN public.countries c ON c.id=a.country_id
  WHERE a.id=p_authority_id AND a.is_active AND c.is_active FOR SHARE OF a,c;
 IF NOT FOUND THEN RAISE EXCEPTION 'authority_unavailable' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code AND rp.permission_code=p_permission_code
  WHERE m.user_id=p_user_id AND m.authority_id=p_authority_id AND m.approval_status='approved'
   AND m.valid_from<=n AND(m.valid_to IS NULL OR m.valid_to>n) FOR SHARE OF m,r,rp;
 IF NOT FOUND THEN RAISE EXCEPTION 'permission_not_allowed_for_membership' USING ERRCODE='42501'; END IF;
 INSERT INTO public.permission_grants(user_id,authority_id,permission_code,approval_status,valid_from,valid_to,requested_by,reason)
 VALUES(p_user_id,p_authority_id,btrim(p_permission_code),'pending',p_valid_from,p_valid_to,p_user_id,btrim(p_reason))
 RETURNING id INTO v_id;
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,occurred_at)
 VALUES('permission_grant',v_id,p_authority_id,p_user_id,p_user_id,'requested',NULL,'pending',btrim(p_reason),n);
 RETURN v_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.decide_authority_permission_grant(p_grant_id uuid, p_authority_id uuid, p_actor_user_id uuid, p_decision text, p_reason text, p_occurred_at timestamp with time zone DEFAULT clock_timestamp())
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v public.permission_grants%ROWTYPE; n timestamptz:=clock_timestamp();
BEGIN
 IF p_grant_id IS NULL OR p_authority_id IS NULL OR p_actor_user_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approve','reject')
  OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000 OR p_reason~'[[:cntrl:]]'
  OR p_occurred_at IS NULL THEN RAISE EXCEPTION 'invalid_authority_permission_decision' USING ERRCODE='22023'; END IF;
 SELECT * INTO v FROM public.permission_grants WHERE id=p_grant_id FOR UPDATE;
 IF NOT FOUND THEN RETURN 'not_found'; END IF;
 IF v.authority_id IS DISTINCT FROM p_authority_id THEN RETURN 'unauthorized'; END IF;
 IF v.approval_status<>'pending' THEN RETURN 'conflict'; END IF;
 IF p_actor_user_id=v.requested_by OR p_actor_user_id=v.user_id THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.metra_account_states a WHERE a.user_id=p_actor_user_id AND a.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code AND rp.permission_code='authority.access.review'
  JOIN public.permission_grants g ON g.user_id=m.user_id AND g.authority_id=m.authority_id
   AND g.permission_code='authority.access.review' AND g.approval_status='approved' AND g.revoked_at IS NULL
   AND g.valid_from<=n AND(g.valid_to IS NULL OR g.valid_to>n)
  WHERE m.user_id=p_actor_user_id AND m.authority_id=v.authority_id AND m.approval_status='approved'
   AND m.valid_from<=n AND(m.valid_to IS NULL OR m.valid_to>n) FOR SHARE OF m,r,rp,g;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code AND rp.permission_code=v.permission_code
  WHERE m.user_id=v.user_id AND m.authority_id=v.authority_id AND m.approval_status='approved'
   AND m.valid_from<=n AND(m.valid_to IS NULL OR m.valid_to>n) FOR SHARE OF m,r,rp;
 IF NOT FOUND THEN RETURN 'conflict'; END IF;
 UPDATE public.permission_grants SET approval_status=CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
  approved_by=p_actor_user_id,reviewed_at=p_occurred_at WHERE id=p_grant_id AND approval_status='pending';
 IF NOT FOUND THEN RETURN 'conflict'; END IF;
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,occurred_at)
 VALUES('permission_grant',p_grant_id,v.authority_id,v.user_id,p_actor_user_id,
  CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,'pending',
  CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,btrim(p_reason),p_occurred_at);
 RETURN 'committed';
END $function$
;

CREATE OR REPLACE FUNCTION public.revoke_authority_permission_grant(p_grant_id uuid, p_authority_id uuid, p_actor_user_id uuid, p_reason text, p_occurred_at timestamp with time zone DEFAULT clock_timestamp())
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v public.permission_grants%ROWTYPE; n timestamptz:=clock_timestamp();
BEGIN
 IF p_grant_id IS NULL OR p_authority_id IS NULL OR p_actor_user_id IS NULL OR p_reason IS NULL
  OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000 OR p_reason~'[[:cntrl:]]' OR p_occurred_at IS NULL
 THEN RAISE EXCEPTION 'invalid_authority_permission_revocation' USING ERRCODE='22023'; END IF;
 SELECT * INTO v FROM public.permission_grants WHERE id=p_grant_id FOR UPDATE;
 IF NOT FOUND THEN RETURN 'not_found'; END IF;
 IF v.authority_id IS DISTINCT FROM p_authority_id THEN RETURN 'unauthorized'; END IF;
 IF v.approval_status<>'approved' OR v.revoked_at IS NOT NULL THEN RETURN 'conflict'; END IF;
 IF p_actor_user_id=v.user_id THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.metra_account_states a WHERE a.user_id=p_actor_user_id AND a.account_state='active' FOR SHARE;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 PERFORM 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code AND rp.permission_code='authority.access.revoke'
  JOIN public.permission_grants g ON g.user_id=m.user_id AND g.authority_id=m.authority_id
   AND g.permission_code='authority.access.revoke' AND g.approval_status='approved' AND g.revoked_at IS NULL
   AND g.valid_from<=n AND(g.valid_to IS NULL OR g.valid_to>n)
  WHERE m.user_id=p_actor_user_id AND m.authority_id=v.authority_id AND m.approval_status='approved'
   AND m.valid_from<=n AND(m.valid_to IS NULL OR m.valid_to>n) FOR SHARE OF m,r,rp,g;
 IF NOT FOUND THEN RETURN 'unauthorized'; END IF;
 UPDATE public.permission_grants SET approval_status='revoked',revoked_at=GREATEST(clock_timestamp(),created_at)
  WHERE id=p_grant_id AND approval_status='approved' AND revoked_at IS NULL;
 IF NOT FOUND THEN RETURN 'conflict'; END IF;
 INSERT INTO public.authority_access_audit_events(target_kind,target_id,authority_id,subject_user_id,actor_user_id,action_code,from_status,to_status,reason,metadata,occurred_at)
 VALUES('permission_grant',p_grant_id,v.authority_id,v.user_id,p_actor_user_id,'revoked','approved','revoked',
  btrim(p_reason),jsonb_build_object('permission_code',v.permission_code),p_occurred_at);
 RETURN 'committed';
END $function$
;

CREATE OR REPLACE FUNCTION public.get_authority_catalogue() RETURNS SETOF jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $function$ SELECT jsonb_build_object('id',a.id,'authority_code',a.authority_code,'name_ar',a.name_ar,'name_en',a.name_en,'is_national',a.is_national,'country_id',c.id,'country_name_ar',c.name_ar,'country_name_en',c.name_en) FROM public.meteorological_authorities a JOIN public.countries c ON c.id=a.country_id WHERE a.is_active AND c.is_active ORDER BY a.is_national DESC,a.name_ar,a.authority_code; $function$;

CREATE OR REPLACE FUNCTION public.get_authority_membership_roles(p_authority_id uuid)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
 IF p_authority_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.meteorological_authorities a
  JOIN public.countries c ON c.id=a.country_id
  WHERE a.id=p_authority_id AND a.is_active AND c.is_active
 ) THEN RAISE EXCEPTION 'authority_unavailable' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT jsonb_build_object(
  'role_code',r.role_code,'name_ar',r.name_ar,'name_en',r.name_en,
  'description_ar',r.description_ar,'description_en',r.description_en,
  'is_requestable',r.is_requestable,'display_order',r.display_order)
 FROM public.metra_role_catalogue r WHERE r.is_active ORDER BY r.display_order,r.role_code;
END $function$
;

CREATE OR REPLACE FUNCTION public.get_authority_permission_options(p_authority_id uuid, p_actor_user_id uuid)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
 IF p_authority_id IS NULL OR p_actor_user_id IS NULL THEN
  RAISE EXCEPTION 'authority_permission_options_invalid' USING ERRCODE='22023';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.metra_account_states a
  WHERE a.user_id=p_actor_user_id AND a.account_state='active') THEN
  RAISE EXCEPTION 'account_not_active' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.meteorological_authorities a
  JOIN public.countries c ON c.id=a.country_id
  WHERE a.id=p_authority_id AND a.is_active AND c.is_active) THEN
  RAISE EXCEPTION 'authority_unavailable' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.authority_memberships m
  JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
  WHERE m.user_id=p_actor_user_id AND m.authority_id=p_authority_id
   AND m.approval_status='approved' AND m.valid_from<=statement_timestamp()
   AND(m.valid_to IS NULL OR m.valid_to>statement_timestamp())) THEN
  RAISE EXCEPTION 'authority_membership_required' USING ERRCODE='42501';
 END IF;
 RETURN QUERY SELECT DISTINCT jsonb_build_object('permission_code',rp.permission_code)
 FROM public.authority_memberships m
 JOIN public.metra_role_catalogue r ON r.role_code=m.membership_role_code AND r.is_active
 JOIN public.metra_role_permissions rp ON rp.role_code=r.role_code
 WHERE m.user_id=p_actor_user_id AND m.authority_id=p_authority_id
  AND m.approval_status='approved' AND m.valid_from<=statement_timestamp()
  AND(m.valid_to IS NULL OR m.valid_to>statement_timestamp())
 ORDER BY 1;
END $function$
;

CREATE OR REPLACE FUNCTION public.get_authority_access_audit(p_authority_id uuid, p_actor_user_id uuid, p_limit integer DEFAULT 100)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
 IF p_authority_id IS NULL OR p_actor_user_id IS NULL OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200
  OR NOT public.metra_user_has_authority_permission(p_actor_user_id,p_authority_id,'authority.access.review')
 THEN RAISE EXCEPTION 'authority_access_audit_forbidden_or_invalid' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT to_jsonb(e) FROM public.authority_access_audit_events e
  WHERE e.authority_id=p_authority_id ORDER BY e.occurred_at DESC,e.id DESC LIMIT p_limit;
END $function$
;

CREATE OR REPLACE FUNCTION public.get_authority_access_queue(p_authority_id uuid,p_target_kind text,p_actor_user_id uuid,p_limit integer DEFAULT 50)
RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $function$
BEGIN
 IF p_authority_id IS NULL OR p_actor_user_id IS NULL OR p_target_kind NOT IN('membership','permission_grant','membership_active','permission_grant_active') OR p_target_kind IS NULL OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'authority_access_queue_invalid' USING ERRCODE='22023'; END IF;
 IF p_target_kind IN('membership_active','permission_grant_active') THEN
  IF NOT public.metra_user_has_authority_permission(p_actor_user_id,p_authority_id,'authority.access.revoke') THEN RAISE EXCEPTION 'authority_access_directory_forbidden' USING ERRCODE='42501'; END IF;
 ELSE
  IF NOT public.metra_user_has_authority_permission(p_actor_user_id,p_authority_id,'authority.access.review') THEN RAISE EXCEPTION 'authority_access_queue_forbidden' USING ERRCODE='42501'; END IF;
 END IF;
 IF p_target_kind IN('membership','membership_active') THEN
  RETURN QUERY SELECT jsonb_build_object('id',m.id,'user_id',m.user_id,'authority_id',m.authority_id,'role_code',m.membership_role_code,'status',m.approval_status,'reason',m.reason,'requested_by',m.requested_by,'created_at',m.created_at,'valid_from',m.valid_from,'valid_to',m.valid_to)
   FROM public.authority_memberships m WHERE m.authority_id=p_authority_id AND m.approval_status=CASE WHEN p_target_kind='membership' THEN 'pending' ELSE 'approved' END
    AND (p_target_kind='membership' OR (m.valid_to IS NULL OR m.valid_to>statement_timestamp()))
   ORDER BY m.created_at,m.id LIMIT p_limit;
 ELSE
  RETURN QUERY SELECT jsonb_build_object('id',g.id,'user_id',g.user_id,'authority_id',g.authority_id,'permission_code',g.permission_code,'status',g.approval_status,'reason',g.reason,'requested_by',g.requested_by,'created_at',g.created_at,'valid_from',g.valid_from,'valid_to',g.valid_to)
   FROM public.permission_grants g WHERE g.authority_id=p_authority_id AND g.approval_status=CASE WHEN p_target_kind='permission_grant' THEN 'pending' ELSE 'approved' END
    AND (p_target_kind='permission_grant' OR (g.revoked_at IS NULL AND(g.valid_to IS NULL OR g.valid_to>statement_timestamp())))
   ORDER BY g.created_at,g.id LIMIT p_limit;
 END IF;
END $function$;

REVOKE ALL ON FUNCTION public.request_authority_membership(uuid,uuid,text,uuid,text,timestamptz,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.request_authority_membership(uuid,uuid,text,uuid,text,timestamptz,timestamptz) TO metra_local_api;
REVOKE ALL ON FUNCTION public.decide_authority_membership(uuid,uuid,uuid,text,text,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decide_authority_membership(uuid,uuid,uuid,text,text,timestamptz) TO metra_local_api;
REVOKE ALL ON FUNCTION public.revoke_authority_membership(uuid,uuid,uuid,text,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_authority_membership(uuid,uuid,uuid,text,timestamptz) TO metra_local_api;
REVOKE ALL ON FUNCTION public.request_authority_permission_grant(uuid,uuid,text,text,timestamptz,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.request_authority_permission_grant(uuid,uuid,text,text,timestamptz,timestamptz) TO metra_local_api;
REVOKE ALL ON FUNCTION public.decide_authority_permission_grant(uuid,uuid,uuid,text,text,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decide_authority_permission_grant(uuid,uuid,uuid,text,text,timestamptz) TO metra_local_api;
REVOKE ALL ON FUNCTION public.revoke_authority_permission_grant(uuid,uuid,uuid,text,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_authority_permission_grant(uuid,uuid,uuid,text,timestamptz) TO metra_local_api;
REVOKE ALL ON FUNCTION public.get_authority_catalogue() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_authority_catalogue() TO metra_local_api;
REVOKE ALL ON FUNCTION public.get_authority_membership_roles(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_authority_membership_roles(uuid) TO metra_local_api;
REVOKE ALL ON FUNCTION public.get_authority_permission_options(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_authority_permission_options(uuid,uuid) TO metra_local_api;
REVOKE ALL ON FUNCTION public.get_authority_access_audit(uuid,uuid,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_authority_access_audit(uuid,uuid,integer) TO metra_local_api;
REVOKE ALL ON FUNCTION public.get_authority_access_queue(uuid,text,uuid,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_authority_access_queue(uuid,text,uuid,integer) TO metra_local_api;

COMMENT ON FUNCTION public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz)
IS 'Local two-stage registration decision. Enforces station binding, self-review prohibition, distinct reviewers, active scoped permissions, transactional account transition, assignment creation, and append-only audit.';
