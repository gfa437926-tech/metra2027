[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$HostName = '127.0.0.1',
    [ValidateRange(1, 65535)][int]$Port = 5432,
    [string]$AdminUser = 'postgres'
)
$ErrorActionPreference = 'Stop'
if ($HostName -notin @('127.0.0.1', 'localhost', '::1')) {
    throw 'Refusing non-loopback PostgreSQL host.'
}
$psql = Get-Command psql -ErrorAction SilentlyContinue
if (-not $psql) { throw 'psql was not found. Install PostgreSQL for Windows and add its bin directory to PATH.' }
$env:PGHOST = $HostName
$env:PGPORT = [string]$Port
$env:PGUSER = $AdminUser
$env:PGDATABASE = 'metra_local'
$env:PGCONNECT_TIMEOUT = '5'
$env:PGSSLMODE = 'disable'
try {
    $sql = @'
DO $role$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'metra_local_api') THEN
        EXECUTE 'CREATE ROLE metra_local_api NOLOGIN';
    END IF;
END
$role$;
ALTER ROLE metra_local_api LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;
GRANT CONNECT ON DATABASE metra_local TO metra_local_api;
GRANT USAGE ON SCHEMA public TO metra_local_api;
GRANT SELECT, INSERT, UPDATE ON public.metra_auth_credentials TO metra_local_api;
GRANT SELECT, INSERT, UPDATE ON public.metra_auth_sessions TO metra_local_api;
GRANT SELECT, INSERT ON public.metra_auth_audit_events TO metra_local_api;
GRANT USAGE, SELECT ON SEQUENCE public.metra_auth_audit_events_id_seq TO metra_local_api;
GRANT SELECT ON TABLE
    public.countries,
    public.meteorological_authorities,
    public.metra_account_states,
    public.metra_user_profiles,
    public.registration_requests,
    public.metra_role_catalogue,
    public.metra_role_permissions,
    public.station_catalogue,
    public.station_coordinates,
    public.authority_memberships,
    public.station_assignments,
    public.permission_grants,
    public.metra_observations
TO metra_local_api;
GRANT INSERT ON public.metra_user_profiles TO metra_local_api;
GRANT INSERT ON public.metra_account_states TO metra_local_api;
GRANT INSERT ON public.registration_requests TO metra_local_api;
GRANT INSERT ON public.registration_audit_events TO metra_local_api;
GRANT USAGE, SELECT ON SEQUENCE public.registration_audit_events_id_seq TO metra_local_api;
GRANT INSERT (
    station_id, created_by, observation_type, observed_at, payload,
    status, initial_status, idempotency_key, submitted_at
) ON public.metra_observations TO metra_local_api;
GRANT UPDATE (status, reviewed_by, reviewed_at, review_note, updated_at)
    ON public.metra_observations TO metra_local_api;
GRANT INSERT (
    observation_id, station_id, actor_user_id, event_type,
    from_status, to_status, note
) ON public.metra_observation_audit_events TO metra_local_api;
GRANT USAGE, SELECT ON SEQUENCE public.metra_observation_audit_events_id_seq TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.metra_user_has_station_permission(uuid,uuid,text) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.metra_user_has_authority_permission(uuid,uuid,text) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.metra_user_has_station_owner_authority_permission(uuid,uuid,text) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_audit_log(uuid,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_metra_account_access_context(uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_registration_queue(uuid,text,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_registration_audit(uuid,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_system_registration_queue(uuid,text,integer,uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_station_system_registration_audit(uuid,integer,uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.request_station_assignment(uuid,uuid,text,uuid,text,timestamptz,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_station_assignment(uuid,uuid,text,uuid,text,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.revoke_station_assignment(uuid,uuid,uuid,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_authority_access_queue(uuid,text,uuid,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_authority_access_audit(uuid,uuid,integer) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_authority_permission_options(uuid,uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_authority_membership_roles(uuid) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.get_authority_catalogue() TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.revoke_authority_permission_grant(uuid,uuid,uuid,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_authority_permission_grant(uuid,uuid,uuid,text,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.request_authority_permission_grant(uuid,uuid,text,text,timestamptz,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.revoke_authority_membership(uuid,uuid,uuid,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.decide_authority_membership(uuid,uuid,uuid,text,text,timestamptz) TO metra_local_api;
GRANT EXECUTE ON FUNCTION public.request_authority_membership(uuid,uuid,text,uuid,text,timestamptz,timestamptz) TO metra_local_api;
'@
    if ($PSCmdlet.ShouldProcess(($HostName + ':' + $Port + '/metra_local'), 'Create restricted METRA API role and set its password')) {
        & $psql.Source -X -v ON_ERROR_STOP=1 -d metra_local -c $sql
        if ($LASTEXITCODE -ne 0) { throw 'Could not create or grant the restricted local API role.' }
        & $psql.Source -X -v ON_ERROR_STOP=1 -d metra_local -c '\password metra_local_api'
        if ($LASTEXITCODE -ne 0) { throw 'Could not set the local API role password.' }
        Write-Host 'Restricted local API role configured. Keep its password outside source control.' -ForegroundColor Green
    }
}
finally {
    Remove-Item Env:PGHOST, Env:PGPORT, Env:PGUSER, Env:PGDATABASE, Env:PGCONNECT_TIMEOUT, Env:PGSSLMODE -ErrorAction SilentlyContinue
}
