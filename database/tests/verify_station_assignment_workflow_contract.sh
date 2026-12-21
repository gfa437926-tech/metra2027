#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/005_registration_workflow.sql"
verification="database/local/003_verify_operational_baseline.sql"
endpoint="backend/Metra.Api/Features/Users/StationAssignmentEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresStationAssignmentService.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "CREATE OR REPLACE FUNCTION public.request_station_assignment(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.decide_station_assignment(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.revoke_station_assignment(" "$baseline"
grep -Fq "users.station.manage" "$baseline"
grep -Fq "target_authority_membership_required" "$baseline"
grep -Fq "FOR UPDATE" "$baseline"
grep -Fq "assignment_approved" "$baseline"
grep -Fq "assignment_rejected" "$baseline"
grep -Fq "assignment_revoked" "$baseline"
grep -Fq "station_assignments_no_overlapping_active_window" "$baseline"
grep -Fq "local station assignment workflow and overlap constraint" "$verification"

grep -Fq '.RequireStationPermission("users.station.manage")' "$endpoint"
grep -Fq "StationAssignmentRequestGuard.GetError" "$endpoint"
grep -Fq "service.RequestAsync" "$endpoint"
grep -Fq "service.DecideAsync" "$endpoint"
grep -Fq "service.RevokeAsync" "$endpoint"
grep -Fq "public.request_station_assignment(" "$service"
grep -Fq "public.decide_station_assignment(" "$service"
grep -Fq "public.revoke_station_assignment(" "$service"
grep -Fq 'AddScoped<IStationAssignmentService, LocalPostgresStationAssignmentService>' "$program"

echo "Local PostgreSQL station assignment workflow security contract verified."
