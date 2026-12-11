-- Local-only role-to-permission catalogue entries.
-- Every mapping below is copied from the repository's reviewed migrations
-- 004, 005, 007, 011, 012, and 020. This does not grant any permission to a user.
DO $guard$
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_role_permission_seed_outside_metra_local';
  END IF;
END
$guard$;

INSERT INTO public.metra_role_permissions (role_code, permission_code)
VALUES
  ('network_director', 'stations.catalogue.review'),
  ('station_head', 'registrations.station.approve'),
  ('system_admin', 'registrations.system.approve'),
  ('station_head', 'users.station.view'),
  ('system_admin', 'users.station.view'),
  ('station_head', 'users.station.manage'),
  ('system_admin', 'users.station.manage'),
  ('system_admin', 'authority.access.review'),
  ('system_admin', 'authority.access.revoke')
ON CONFLICT (role_code, permission_code) DO NOTHING;

-- Observation permission mappings are intentionally not seeded: no approved
-- role-to-observation permission mapping exists in the checked-in source.
-- The authorization functions therefore deny observation operations until an
-- administrator adds a reviewed mapping and an approved individual grant.
