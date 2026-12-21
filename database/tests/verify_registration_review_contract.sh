#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/005_registration_workflow.sql"
endpoint="backend/Metra.Api/Features/Users/RegistrationReviewEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresRegistrationReviewService.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "CREATE OR REPLACE FUNCTION public.get_station_registration_queue(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.get_station_registration_audit(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.decide_metra_registration_for_station(" "$baseline"
grep -Fq "v_request.requested_station_id IS DISTINCT FROM p_station_id" "$baseline"
grep -Fq "v_request.user_id = p_actor_user_id" "$baseline"
grep -Fq "v_request.station_reviewed_by IS NULL" "$baseline"
grep -Fq "v_request.station_reviewed_by = p_actor_user_id" "$baseline"
grep -Fq "FOR UPDATE" "$baseline"

grep -Fq 'review.GetPendingForStationAsync(stationId, "pending_station_approval"' "$endpoint"
grep -Fq 'review.GetPendingForStationAsync(stationId, "pending_system_approval"' "$endpoint"
grep -Fq 'GetAuditForStationAsync(stationId, take, GetActorUserId(http), false' "$endpoint"
grep -Fq 'GetAuditForStationAsync(stationId, take, GetActorUserId(http), true' "$endpoint"
grep -Fq '.RequireStationPermission("registrations.station.approve")' "$endpoint"
grep -Fq '.RequireStationOwnerAuthorityPermission("registrations.system.approve")' "$endpoint"
grep -Fq 'RegistrationDecisionRequestGuard.GetError(request)' "$endpoint"
grep -Fq 'FROM public.get_station_registration_queue' "$service"
grep -Fq 'FROM public.get_station_registration_audit' "$service"
grep -Fq 'FROM public.decide_metra_registration_for_station' "$service"
grep -Fq 'AddScoped<IRegistrationReviewService, LocalPostgresRegistrationReviewService>' "$program"

echo "Local PostgreSQL station-bound two-stage registration review contract verified."
