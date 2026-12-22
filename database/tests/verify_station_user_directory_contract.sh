#!/usr/bin/env bash
set -euo pipefail

verification="database/local/003_verify_operational_baseline.sql"
endpoint="backend/Metra.Api/Features/Users/StationUserDirectoryEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresUserDirectoryServices.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "public.station_assignments" "$service"
grep -Fq "public.metra_user_profiles" "$service"
grep -Fq "public.metra_account_states" "$service"
grep -Fq "public.metra_role_catalogue" "$service"
grep -Fq "WHERE assignment.station_id = @station_id" "$service"
grep -Fq "GetUsersAsync" "$endpoint"
grep -Fq '"/api/v1/stations/{stationId:guid}/users"' "$endpoint"
grep -Fq '.RequireStationPermission("users.station.view")' "$endpoint"
grep -Fq "station_assignments" "$verification"
grep -Fq 'AddScoped<IStationUserDirectoryService, LocalPostgresStationUserDirectoryService>' "$program"

echo "Local PostgreSQL station user directory authorization contract verified."
