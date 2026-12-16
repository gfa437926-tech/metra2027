-- Read-only verification of the minimum schema contract required by
-- LocalPostgresReadiness and LocalPostgresStationAuthorizationService.
-- This does NOT prove that every operational workflow is installed.
DO $verify$
DECLARE
    missing text[] := ARRAY[]::text[];
    item record;
BEGIN
    FOR item IN
        SELECT * FROM (VALUES
            ('public.metra_account_states','user_id'),
            ('public.metra_account_states','account_state'),
            ('public.countries','id'),
            ('public.countries','is_active'),
            ('public.meteorological_authorities','id'),
            ('public.meteorological_authorities','country_id'),
            ('public.meteorological_authorities','is_active'),
            ('public.station_catalogue','id'),
            ('public.station_catalogue','owner_authority_id'),
            ('public.station_catalogue','country_id'),
            ('public.station_catalogue','approval_status'),
            ('public.station_catalogue','operational_status'),
            ('public.station_catalogue','is_demo'),
            ('public.authority_memberships','user_id'),
            ('public.authority_memberships','authority_id'),
            ('public.authority_memberships','approval_status'),
            ('public.authority_memberships','valid_from'),
            ('public.authority_memberships','valid_to'),
            ('public.station_assignments','user_id'),
            ('public.station_assignments','station_id'),
            ('public.station_assignments','authority_id'),
            ('public.station_assignments','assignment_role_code'),
            ('public.station_assignments','approval_status'),
            ('public.station_assignments','valid_from'),
            ('public.station_assignments','valid_to'),
            ('public.metra_role_catalogue','role_code'),
            ('public.metra_role_catalogue','is_active'),
            ('public.metra_role_permissions','role_code'),
            ('public.metra_role_permissions','permission_code'),
            ('public.permission_grants','user_id'),
            ('public.permission_grants','authority_id'),
            ('public.permission_grants','permission_code'),
            ('public.permission_grants','approval_status'),
            ('public.permission_grants','revoked_at'),
            ('public.permission_grants','valid_from'),
            ('public.permission_grants','valid_to')
        ) AS required(relation_name, column_name)
    LOOP
        IF to_regclass(item.relation_name) IS NULL OR NOT EXISTS (
            SELECT 1
            FROM information_schema.columns c
            WHERE c.table_schema = split_part(item.relation_name, '.', 1)
              AND c.table_name = split_part(item.relation_name, '.', 2)
              AND c.column_name = item.column_name
        ) THEN
            missing := array_append(missing, item.relation_name || '.' || item.column_name);
        END IF;
    END LOOP;

    IF to_regprocedure('public.metra_user_has_station_permission(uuid,uuid,text)') IS NULL THEN
        missing := array_append(missing, 'function public.metra_user_has_station_permission(uuid,uuid,text)');
    END IF;

    IF cardinality(missing) > 0 THEN
        RAISE EXCEPTION 'METRA local authorization schema is incomplete. Missing: %',
            array_to_string(missing, ', ')
            USING ERRCODE = '55000';
    END IF;
END
$verify$;

SELECT 'minimum_local_authorization_contract_verified' AS result,
       current_database() AS database_name;
