-- Transactional integration smoke test for local two-stage registration review.
-- All fixture rows are rolled back; no sample data remains in metra_local.
DO $guard$
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_registration_smoke_test_outside_metra_local';
  END IF;
END
$guard$;

BEGIN;

INSERT INTO public.countries(id,country_code,name_ar,name_en,is_active)
VALUES ('10000000-0000-0000-0000-000000000001','ZZ','اختبار','CI test',true);

INSERT INTO public.meteorological_authorities(
  id,country_id,authority_code,name_ar,name_en,is_national,is_active
) VALUES (
  '20000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'CI-TEST','جهة اختبار','CI test authority',true,true
);

INSERT INTO public.station_catalogue(
  id,owner_authority_id,country_id,local_station_code,name_ar,name_en,
  station_type,operational_status,approval_status,is_demo
) VALUES (
  '30000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'CI-001','محطة اختبار','CI test station',
  'automatic','active','approved',false
);

INSERT INTO public.station_catalogue(
  id,owner_authority_id,country_id,local_station_code,name_ar,name_en,
  station_type,operational_status,approval_status,is_demo
) VALUES (
  '30000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'CI-002','محطة مراجعة','CI review station',
  'automatic','inactive','pending',false
);

INSERT INTO public.metra_account_states(user_id,account_state) VALUES
  ('40000000-0000-0000-0000-000000000001','active'),
  ('40000000-0000-0000-0000-000000000002','active'),
  ('40000000-0000-0000-0000-000000000003','pending'),
  ('40000000-0000-0000-0000-000000000004','active'),
  ('40000000-0000-0000-0000-000000000005','active'),
  ('40000000-0000-0000-0000-000000000006','active'),
  ('40000000-0000-0000-0000-000000000007','active');

INSERT INTO public.metra_user_profiles(user_id,first_name,father_name,last_name) VALUES
  ('40000000-0000-0000-0000-000000000001','Station','Review','User'),
  ('40000000-0000-0000-0000-000000000002','System','Review','User'),
  ('40000000-0000-0000-0000-000000000003','New','Observer','User'),
  ('40000000-0000-0000-0000-000000000004','Second','Observer','User'),
  ('40000000-0000-0000-0000-000000000005','Authority','Reviewer','User'),
  ('40000000-0000-0000-0000-000000000006','Membership','Applicant','User'),
  ('40000000-0000-0000-0000-000000000007','Catalogue','Reviewer','User');

INSERT INTO public.authority_memberships(
  user_id,authority_id,membership_role_code,approval_status,valid_from,
  requested_by,reason,approved_by,reviewed_at
) VALUES
  ('40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
   'station_head','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000001','CI fixture membership',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',
   'system_admin','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000002','CI fixture membership',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000004','20000000-0000-0000-0000-000000000001',
   'observer','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000004','CI fixture membership',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000001',
   'system_admin','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000005','CI fixture membership',
   '40000000-0000-0000-0000-000000000002',statement_timestamp());

INSERT INTO public.authority_memberships(
  user_id,authority_id,membership_role_code,approval_status,valid_from,
  requested_by,reason,approved_by,reviewed_at
) VALUES (
  '40000000-0000-0000-0000-000000000007',
  '20000000-0000-0000-0000-000000000001',
  'network_director','approved',statement_timestamp()-interval '1 day',
  '40000000-0000-0000-0000-000000000007','CI catalogue reviewer membership',
  '40000000-0000-0000-0000-000000000002',statement_timestamp()
);

INSERT INTO public.permission_grants(
  user_id,authority_id,permission_code,approval_status,valid_from,
  requested_by,reason,approved_by,reviewed_at
) VALUES (
  '40000000-0000-0000-0000-000000000007',
  '20000000-0000-0000-0000-000000000001',
  'stations.catalogue.review','approved',statement_timestamp()-interval '1 day',
  '40000000-0000-0000-0000-000000000007','CI catalogue review permission',
  '40000000-0000-0000-0000-000000000002',statement_timestamp()
);

INSERT INTO public.station_assignments(
  user_id,station_id,authority_id,assignment_role_code,approval_status,
  valid_from,requested_by,reason,approved_by,reviewed_at
) VALUES (
  '40000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000001',
  'station_head','approved',statement_timestamp()-interval '1 day',
  '40000000-0000-0000-0000-000000000001','CI fixture assignment',
  '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000001',
   'system_admin','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000002','CI fixture assignment',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()
  );

INSERT INTO public.permission_grants(
  user_id,authority_id,permission_code,approval_status,valid_from,
  requested_by,reason,approved_by,reviewed_at
) VALUES
  ('40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
   'registrations.station.approve','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000001','CI fixture permission',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',
   'registrations.system.approve','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000002','CI fixture permission',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
   'users.station.manage','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000001','CI fixture permission',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',
   'users.station.manage','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000002','CI fixture permission',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000001',
   'authority.access.review','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000005','CI fixture permission',
   '40000000-0000-0000-0000-000000000002',statement_timestamp()),
  ('40000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000001',
   'authority.access.revoke','approved',statement_timestamp()-interval '1 day',
   '40000000-0000-0000-0000-000000000005','CI fixture permission',
   '40000000-0000-0000-0000-000000000002',statement_timestamp());

INSERT INTO public.registration_requests(
  id,user_id,requested_station_id,requested_role_code,status,
  terms_version,idempotency_key
) VALUES (
  '50000000-0000-0000-0000-000000000001',
  '40000000-0000-0000-0000-000000000003',
  '30000000-0000-0000-0000-000000000001',
  'observer','pending_station_approval','ci-test','ci-registration-1'
);

DO $test$
DECLARE
  v_result text;
  v_status text;
  v_count integer;
  v_assignment_id uuid;
  v_assignment_status text;
  v_membership_id uuid;
  v_grant_id uuid;
  v_review_result text;
  v_review_status text;
BEGIN
  -- An active account without the authority membership and individual grant
  -- must be denied while the station is still pending. Run before the approved
  -- review below so status validation does not mask the authorization result.
  BEGIN
    PERFORM * FROM public.decide_station_catalogue_review(
      '30000000-0000-0000-0000-000000000002','pending',
      '40000000-0000-0000-0000-000000000006',
      'rejected','CI unauthorized review',statement_timestamp()
    );
    RAISE EXCEPTION 'station catalogue review allowed an actor without scoped permission';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  SELECT result_status,resulting_status INTO v_review_result,v_review_status
  FROM public.decide_station_catalogue_review(
    '30000000-0000-0000-0000-000000000002','pending',
    '40000000-0000-0000-0000-000000000007',
    'approved','CI catalogue review approved',statement_timestamp()
  );
  IF v_review_result <> 'success' OR v_review_status <> 'approved' THEN
    RAISE EXCEPTION 'station catalogue review decision failed: %, %',v_review_result,v_review_status;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.station_catalogue
    WHERE id='30000000-0000-0000-0000-000000000002'
      AND approval_status='approved' AND operational_status='inactive'
  ) THEN RAISE EXCEPTION 'catalogue approval must not activate the station operationally'; END IF;
  IF (SELECT count(*) FROM public.station_audit_log
      WHERE entity_type='station' AND entity_id='30000000-0000-0000-0000-000000000002'
        AND action='catalogue_review_approved' AND actor_id='40000000-0000-0000-0000-000000000007') <> 1 THEN
    RAISE EXCEPTION 'station catalogue review audit record was not appended';
  END IF;

  SELECT result_status,resulting_status INTO v_review_result,v_review_status
  FROM public.decide_station_catalogue_review(
    '30000000-0000-0000-0000-000000000002','pending',
    '40000000-0000-0000-0000-000000000007',
    'rejected','CI stale catalogue review',statement_timestamp()
  );
  IF v_review_result <> 'conflict' OR v_review_status <> 'approved' THEN
    RAISE EXCEPTION 'stale station catalogue review was not rejected as a conflict';
  END IF;

  IF NOT public.metra_user_has_station_permission(
    '40000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    'registrations.station.approve'
  ) THEN
    RAISE EXCEPTION 'station reviewer permission fixture did not authorize';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_station_registration_queue(
    '30000000-0000-0000-0000-000000000001','pending_station_approval',50
  ) AS queue_item;
  IF v_count <> 1 THEN RAISE EXCEPTION 'station registration queue projection failed'; END IF;

  SELECT result_status,resulting_status INTO v_result,v_status
  FROM public.decide_metra_registration_for_station(
    '50000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    'pending_station_approval',
    '40000000-0000-0000-0000-000000000001',
    'approve','station approved',statement_timestamp()
  );
  IF v_result <> 'committed' OR v_status <> 'pending_system_approval' THEN
    RAISE EXCEPTION 'station stage failed: %, %',v_result,v_status;
  END IF;

  SELECT result_status INTO v_result
  FROM public.decide_metra_registration_for_station(
    '50000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    'pending_system_approval',
    '40000000-0000-0000-0000-000000000001',
    'approve','self-review attempt',statement_timestamp()
  );
  IF v_result <> 'unauthorized' THEN
    RAISE EXCEPTION 'same-reviewer second-stage decision was not denied';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_station_system_registration_queue(
    '30000000-0000-0000-0000-000000000001',
    'pending_system_approval',50,
    '40000000-0000-0000-0000-000000000002'
  ) AS queue_item;
  IF v_count <> 1 THEN RAISE EXCEPTION 'system registration queue projection failed'; END IF;

  SELECT result_status,resulting_status INTO v_result,v_status
  FROM public.decide_metra_registration_for_station(
    '50000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    'pending_system_approval',
    '40000000-0000-0000-0000-000000000002',
    'approve','system approved',statement_timestamp()
  );
  IF v_result <> 'committed' OR v_status <> 'approved' THEN
    RAISE EXCEPTION 'system stage failed: %, %',v_result,v_status;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.metra_account_states
    WHERE user_id='40000000-0000-0000-0000-000000000003' AND account_state='active'
  ) THEN RAISE EXCEPTION 'account was not activated after final approval'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.authority_memberships
    WHERE user_id='40000000-0000-0000-0000-000000000003'
      AND authority_id='20000000-0000-0000-0000-000000000001'
      AND membership_role_code='observer' AND approval_status='approved'
  ) THEN RAISE EXCEPTION 'authority membership was not created'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.station_assignments
    WHERE user_id='40000000-0000-0000-0000-000000000003'
      AND station_id='30000000-0000-0000-0000-000000000001'
      AND assignment_role_code='observer' AND approval_status='approved'
  ) THEN RAISE EXCEPTION 'station assignment was not created'; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_station_registration_audit('30000000-0000-0000-0000-000000000001',100);
  IF v_count <> 2 THEN RAISE EXCEPTION 'registration audit trail is incomplete'; END IF;

  SELECT result_status,assignment_id INTO v_result,v_assignment_id
  FROM public.request_station_assignment(
    '40000000-0000-0000-0000-000000000004',
    '30000000-0000-0000-0000-000000000001',
    'observer','40000000-0000-0000-0000-000000000001',
    'CI assignment request',statement_timestamp()+interval '1 hour',NULL
  );
  IF v_result <> 'created' OR v_assignment_id IS NULL THEN
    RAISE EXCEPTION 'station assignment request failed: %',v_result;
  END IF;

  SELECT result_status INTO v_result
  FROM public.request_station_assignment(
    '40000000-0000-0000-0000-000000000004',
    '30000000-0000-0000-0000-000000000001',
    'observer','40000000-0000-0000-0000-000000000001',
    'CI overlapping assignment',statement_timestamp()+interval '2 hours',NULL
  );
  IF v_result <> 'conflict' THEN
    RAISE EXCEPTION 'overlapping station assignment was not rejected';
  END IF;

  SELECT result_status INTO v_result
  FROM public.decide_station_assignment(
    v_assignment_id,'30000000-0000-0000-0000-000000000001','pending',
    '40000000-0000-0000-0000-000000000001','approve','self approval attempt',statement_timestamp()
  );
  IF v_result <> 'unauthorized' THEN
    RAISE EXCEPTION 'assignment requester was allowed to approve own request';
  END IF;

  SELECT result_status,resulting_status INTO v_result,v_assignment_status
  FROM public.decide_station_assignment(
    v_assignment_id,'30000000-0000-0000-0000-000000000001','pending',
    '40000000-0000-0000-0000-000000000002','approve','approved by second manager',statement_timestamp()
  );
  IF v_result <> 'committed' OR v_assignment_status <> 'approved' THEN
    RAISE EXCEPTION 'station assignment approval failed: %, %',v_result,v_assignment_status;
  END IF;

  SELECT result_status,resulting_status INTO v_result,v_assignment_status
  FROM public.revoke_station_assignment(
    v_assignment_id,'30000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000002','CI revocation reason',statement_timestamp()
  );
  IF v_result <> 'committed' OR v_assignment_status <> 'revoked' THEN
    RAISE EXCEPTION 'station assignment revocation failed: %, %',v_result,v_assignment_status;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_station_audit_log('30000000-0000-0000-0000-000000000001',100);
  IF v_count <> 4 THEN RAISE EXCEPTION 'station assignment audit projection failed: %',v_count; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.station_assignments
    WHERE id=v_assignment_id AND approval_status='revoked'
  ) THEN RAISE EXCEPTION 'station assignment was not revoked'; END IF;

  -- Authority membership and permission-grant lifecycle.
  SELECT public.request_authority_membership(
    '40000000-0000-0000-0000-000000000006',
    '20000000-0000-0000-0000-000000000001',
    'observer','40000000-0000-0000-0000-000000000006',
    'CI authority membership request',statement_timestamp(),NULL
  ) INTO v_membership_id;

  SELECT count(*) INTO v_count
  FROM public.get_authority_access_queue(
    '20000000-0000-0000-0000-000000000001','membership',
    '40000000-0000-0000-0000-000000000005',100
  ) item
  WHERE item->>'id'=v_membership_id::text;
  IF v_count <> 1 THEN RAISE EXCEPTION 'authority membership queue projection failed'; END IF;

  SELECT public.decide_authority_membership(
    v_membership_id,'20000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000005',
    'approve','CI authority membership approved',statement_timestamp()
  ) INTO v_result;
  IF v_result <> 'committed' THEN RAISE EXCEPTION 'authority membership approval failed: %',v_result; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_authority_access_queue(
    '20000000-0000-0000-0000-000000000001','membership_active',
    '40000000-0000-0000-0000-000000000005',100
  ) item
  WHERE item->>'id'=v_membership_id::text;
  IF v_count <> 1 THEN RAISE EXCEPTION 'active authority membership directory failed'; END IF;

  SELECT public.request_authority_permission_grant(
    '40000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000001',
    'authority.access.revoke','CI authority permission request',
    statement_timestamp(),NULL
  ) INTO v_grant_id;

  SELECT count(*) INTO v_count
  FROM public.get_authority_access_queue(
    '20000000-0000-0000-0000-000000000001','permission_grant',
    '40000000-0000-0000-0000-000000000005',100
  ) item
  WHERE item->>'id'=v_grant_id::text;
  IF v_count <> 1 THEN RAISE EXCEPTION 'authority permission queue projection failed'; END IF;

  SELECT public.decide_authority_permission_grant(
    v_grant_id,'20000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000005',
    'approve','CI authority permission approved',statement_timestamp()
  ) INTO v_result;
  IF v_result <> 'committed' THEN RAISE EXCEPTION 'authority permission approval failed: %',v_result; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_authority_access_queue(
    '20000000-0000-0000-0000-000000000001','permission_grant_active',
    '40000000-0000-0000-0000-000000000005',100
  ) item
  WHERE item->>'id'=v_grant_id::text;
  IF v_count <> 1 THEN RAISE EXCEPTION 'active authority permission directory failed'; END IF;

  SELECT public.revoke_authority_permission_grant(
    v_grant_id,'20000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000005',
    'CI authority permission revocation',statement_timestamp()
  ) INTO v_result;
  IF v_result <> 'committed' THEN RAISE EXCEPTION 'authority permission revocation failed: %',v_result; END IF;

  SELECT public.revoke_authority_membership(
    v_membership_id,'20000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000005',
    'CI authority membership revocation',statement_timestamp()
  ) INTO v_result;
  IF v_result <> 'committed' THEN RAISE EXCEPTION 'authority membership revocation failed: %',v_result; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_authority_access_audit(
    '20000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000005',200
  );
  IF v_count <> 7 THEN RAISE EXCEPTION 'authority access audit trail incomplete: %',v_count; END IF;

  SELECT count(*) INTO v_count FROM public.get_authority_catalogue();
  IF v_count <> 1 THEN RAISE EXCEPTION 'authority catalogue projection failed'; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_authority_membership_roles('20000000-0000-0000-0000-000000000001');
  IF v_count < 3 THEN RAISE EXCEPTION 'authority membership roles projection failed'; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_authority_permission_options(
    '20000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000005'
  );
  IF v_count < 2 THEN RAISE EXCEPTION 'authority permission options projection failed'; END IF;

  SELECT count(*) INTO v_count
  FROM public.get_authority_access_queue(
    '20000000-0000-0000-0000-000000000001','membership_active',
    '40000000-0000-0000-0000-000000000005',100
  ) item
  WHERE item->>'id'=v_membership_id::text;
  IF v_count <> 0 THEN RAISE EXCEPTION 'revoked authority membership remained active'; END IF;

END
$test$;

ROLLBACK;
SELECT 'metra_local_registration_review_smoke_passed' AS result;
