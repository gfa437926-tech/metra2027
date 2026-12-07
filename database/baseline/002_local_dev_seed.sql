-- METRA 2027 — LOCAL DEVELOPMENT SEED ONLY
-- Apply only to local Supabase after baseline + observation migrations.
-- Does NOT create auth users. After `supabase start` and signup, bind the user.

-- Roles (idempotent with seed 001 shape)
insert into public.metra_role_catalogue
    (role_code, name_ar, name_en, description_ar, description_en,
     is_requestable, is_active, display_order)
values
    ('observer', 'راصد جوي', 'Weather Observer',
     'إدخال الرصد ضمن المحطة المعتمدة.', 'Enters observations for assigned station.',
     true, true, 10),
    ('station_head', 'رئيس محطة', 'Station Manager',
     'إدارة المحطة والمراجعة ضمن النطاق.', 'Manages station and reviews within scope.',
     false, true, 20),
    ('station_auditor', 'مدقق محطة', 'Station Auditor',
     'مراجعة جودة النشرات.', 'Reviews report quality.',
     false, true, 30),
    ('system_admin', 'مدير النظام', 'System Administrator',
     'إعدادات تقنية وحسابات ضمن ضوابط التدقيق.', 'Technical and account administration.',
     false, true, 90)
on conflict (role_code) do nothing;

-- Observer operational permissions
insert into public.metra_role_permissions (role_code, permission_code)
values
  ('observer', 'observation.create'),
  ('observer', 'observation.submit'),
  ('observer', 'observation.edit_own_draft'),
  ('station_head', 'observation.create'),
  ('station_head', 'observation.submit'),
  ('station_head', 'observation.review'),
  ('station_head', 'observation.approve'),
  ('station_head', 'observation.return_for_correction'),
  ('station_head', 'users.station.view'),
  ('station_auditor', 'observation.review'),
  ('station_auditor', 'observation.approve'),
  ('station_auditor', 'observation.return_for_correction'),
  ('system_admin', 'stations.catalogue.review'),
  ('system_admin', 'registrations.system.approve'),
  ('system_admin', 'users.station.manage'),
  ('system_admin', 'stations.audit.read')
on conflict do nothing;

-- Sample geography (fixed UUIDs for local scripts)
insert into public.countries (id, iso2, name_ar, name_en, is_active)
values ('11111111-1111-4111-8111-111111111101', 'SY', 'سورية', 'Syria', true)
on conflict (id) do nothing;

insert into public.meteorological_authorities (id, country_id, code, name_ar, name_en, is_active)
values (
  '11111111-1111-4111-8111-111111111102',
  '11111111-1111-4111-8111-111111111101',
  'DMA',
  'المديرية العامة للأرصاد',
  'Directorate of Meteorology',
  true
)
on conflict (id) do nothing;

insert into public.station_catalogue (
  id, owner_authority_id, country_id, local_station_code, wmo_station_id,
  name_ar, name_en, station_type, operational_status, approval_status, is_demo, elevation_m
) values (
  '11111111-1111-4111-8111-111111111111',
  '11111111-1111-4111-8111-111111111102',
  '11111111-1111-4111-8111-111111111101',
  'DAM-01',
  '40080',
  'محطة اختبار دمشق',
  'Damascus Test Station',
  'classic',
  'active',
  'approved',
  false,
  720
)
on conflict (id) do nothing;

insert into public.station_coordinates (
  station_id, latitude, longitude, coordinate_source, accuracy_m, valid_to
) values (
  '11111111-1111-4111-8111-111111111111',
  33.513800, 36.276500, 'manual', 50, null
)
on conflict do nothing;

-- After creating a user in local Auth Studio / signup, run (replace :user_id):
-- insert into metra_account_states(user_id, account_state) values (:user_id, 'active');
-- insert into authority_memberships(user_id, authority_id, role_code, approval_status)
--   values (:user_id, '11111111-1111-4111-8111-111111111102', 'observer', 'approved');
-- insert into station_assignments(user_id, station_id, authority_id, assignment_role_code, approval_status)
--   values (:user_id, '11111111-1111-4111-8111-111111111111',
--           '11111111-1111-4111-8111-111111111102', 'observer', 'approved');
-- insert into permission_grants(user_id, permission_code, approval_status)
--   values (:user_id, 'observation.create', 'approved'),
--          (:user_id, 'observation.submit', 'approved');
