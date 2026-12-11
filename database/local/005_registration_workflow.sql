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

COMMENT ON FUNCTION public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz)
IS 'Local two-stage registration decision. Enforces station binding, self-review prohibition, distinct reviewers, active scoped permissions, transactional account transition, assignment creation, and append-only audit.';
