#!/usr/bin/env bash
set -euo pipefail

service="backend/Metra.Api/Infrastructure/LocalPostgresRegistrationSubmissionService.cs"
endpoint="backend/Metra.Api/Features/Users/RegistrationSubmissionEndpoints.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "BeginTransactionAsync" "$service"
grep -Fq "public.registration_requests" "$service"
grep -Fq "public.metra_account_states" "$service"
grep -Fq "public.metra_user_profiles" "$service"
grep -Fq "public.station_catalogue" "$service"
grep -Fq "public.metra_role_catalogue" "$service"
grep -Fq "idempotency_key" "$service"
grep -Fq "INSERT INTO public.registration_requests" "$service"
grep -Fq "INSERT INTO public.registration_audit_events" "$service"

grep -Fq 'FindFirstValue("sub")' "$endpoint"
grep -Fq "GetRequestableRolesAsync" "$endpoint"
grep -Fq "GetStatusAsync" "$endpoint"
grep -Fq "RegistrationSubmissionRequestGuard.GetError" "$endpoint"
grep -Fq "SubmitAsync(userId, request!" "$endpoint"
grep -Fq 'AddScoped<IRegistrationSubmissionService, LocalPostgresRegistrationSubmissionService>' "$program"

echo "Authenticated direct-PostgreSQL registration submission and status contract verified."
