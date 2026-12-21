#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/005_registration_workflow.sql"
verification="database/local/003_verify_operational_baseline.sql"
endpoint="backend/Metra.Api/Features/Users/RegistrationReviewEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresRegistrationReviewService.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "CREATE OR REPLACE FUNCTION public.get_station_system_registration_queue(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.get_station_system_registration_audit(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.decide_metra_registration_for_station(" "$baseline"
grep -Fq "v_request.requested_station_id IS DISTINCT FROM p_station_id" "$baseline"
grep -Fq "v_request.user_id = p_actor_user_id" "$baseline"
grep -Fq "v_request.station_reviewed_by IS NULL" "$baseline"
grep -Fq "v_request.station_reviewed_by = p_actor_user_id" "$baseline"
grep -Fq "registrations.system.approve" "$baseline"
grep -Fq "permission.revoked_at IS NULL" "$baseline"
grep -Fq "FOR UPDATE" "$baseline"
grep -Fq "FOR SHARE OF membership,role,role_permission" "$baseline"
grep -Fq "local two-stage registration workflow functions" "$verification"

grep -Fq '.RequireStationOwnerAuthorityPermission("registrations.system.approve")' "$endpoint"
grep -Fq 'GetPendingForStationAsync(stationId, "pending_system_approval"' "$endpoint"
grep -Fq 'GetAuditForStationAsync(stationId, take, GetActorUserId(http), true' "$endpoint"
grep -Fq 'FROM public.get_station_system_registration_queue' "$service"
grep -Fq 'FROM public.get_station_system_registration_audit' "$service"
grep -Fq 'FROM public.decide_metra_registration_for_station' "$service"
grep -Fq 'AddScoped<IRegistrationReviewService, LocalPostgresRegistrationReviewService>' "$program"

if grep -Fq "SupabaseRegistrationReviewService" "$program"; then
  echo "Legacy Supabase registration provider is still registered." >&2
  exit 1
fi

echo "Local PostgreSQL authority-scoped system registration review contract verified."
