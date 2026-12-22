#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/002_core_baseline.sql"
verification="database/local/003_verify_operational_baseline.sql"
endpoint="backend/Metra.Api/Features/Users/StationAuditEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresUserDirectoryServices.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "CREATE OR REPLACE FUNCTION public.get_station_audit_log(" "$baseline"
grep -Fq "entity_type = 'station_assignment'" "$baseline"
grep -Fq "entity_type = 'station'" "$baseline"
grep -Fq "p_limit > 250" "$baseline"
grep -Fq "REVOKE ALL ON FUNCTION public.get_station_audit_log" "$baseline"
grep -Fq "public.get_station_audit_log(uuid,integer)" "$verification"
grep -Fq "FROM public.get_station_audit_log(@station_id, @limit)" "$service"
grep -Fq "GetAuditAsync" "$endpoint"
grep -Fq '.RequireStationPermission("users.station.view")' "$endpoint"
grep -Fq 'AddScoped<IStationAuditService, LocalPostgresStationAuditService>' "$program"

echo "Local PostgreSQL station audit read-model authorization contract verified."
