#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/005_registration_workflow.sql"
verification="database/local/003_verify_operational_baseline.sql"
endpoint="backend/Metra.Api/Features/Users/AuthorityAccessEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresAuthorityAccessService.cs"
program="backend/Metra.Api/Program.cs"

for function in \
  request_authority_membership decide_authority_membership revoke_authority_membership \
  request_authority_permission_grant decide_authority_permission_grant revoke_authority_permission_grant \
  get_authority_catalogue get_authority_membership_roles get_authority_permission_options \
  get_authority_access_audit get_authority_access_queue; do
  grep -Fq "CREATE OR REPLACE FUNCTION public.${function}(" "$baseline"
  grep -Fq "${function}" "$service"
done

grep -Fq "authority.access.review" "$baseline"
grep -Fq "authority.access.revoke" "$baseline"
grep -Fq "FOR UPDATE" "$baseline"
grep -Fq "FOR SHARE" "$baseline"
grep -Fq "local authority access lifecycle and read-model functions" "$verification"
grep -Fq 'MapPost("/api/v1/authorities/{authorityId:guid}/memberships"' "$endpoint"
grep -Fq 'MapPost("/api/v1/authorities/{authorityId:guid}/permission-grants"' "$endpoint"
grep -Fq 'MapGet("/api/v1/authorities/{authorityId:guid}/access-queue"' "$endpoint"
grep -Fq 'MapGet("/api/v1/authorities/{authorityId:guid}/access-audit"' "$endpoint"
grep -Fq 'FindFirstValue("sub")' "$endpoint"
grep -Fq 'AddScoped<IAuthorityAccessService, LocalPostgresAuthorityAccessService>' "$program"
grep -Fq "MapAuthorityAccessEndpoints" "$program"

if grep -Fq "SupabaseAuthorityAccessService" "$program"; then
  echo "Legacy Supabase authority provider is still registered." >&2
  exit 1
fi

echo "Local PostgreSQL authority access lifecycle contract verified."
