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

INSERT INTO public.metra_account_states(user_id,account_state) VALUES
  ('40000000-0000-0000-0000-000000000001','active'),
  ('40000000-0000-0000-0000-000000000002','active'),
  ('40000000-0000-0000-0000-000000000003','pending');

INSERT INTO public.metra_user_profiles(user_id,first_name,father_name,last_name) VALUES
  ('40000000-0000-0000-0000-000000000001','Station','Review','User'),
  ('40000000-0000-0000-0000-000000000002','System','Review','User'),
  ('40000000-0000-0000-0000-000000000003','New','Observer','User');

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
   '40000000-0000-0000-0000-000000000002',statement_timestamp());

INSERT INTO public.station_assignments(
  user_id,station_id,authority_id,assignment_role_code,approval_status,
  valid_from,requested_by,reason,approved_by,reviewed_at
) VALUES (
  '40000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000001',
  'station_head','approved',statement_timestamp()-interval '1 day',
  '40000000-0000-0000-0000-000000000001','CI fixture assignment',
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
BEGIN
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

  SELECT count(*) INTO v_count
  FROM public.get_station_audit_log('30000000-0000-0000-0000-000000000001',100);
  IF v_count <> 1 THEN RAISE EXCEPTION 'station assignment audit projection failed'; END IF;
END
$test$;

ROLLBACK;
SELECT 'metra_local_registration_review_smoke_passed' AS result;
