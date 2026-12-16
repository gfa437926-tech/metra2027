#!/usr/bin/env bash
set -euo pipefail
identity_sql="database/local/008_local_identity_schema.sql"
verifier="database/local/003_verify_operational_baseline.sql"
setup="database/local/README.md"
runtime_role="scripts/local-postgres/setup-runtime-role.ps1"
program="backend/Metra.Api/Program.cs"
jwt_options="backend/Metra.Api/Infrastructure/LocalJwtValidationOptions.cs"
grep -Fq "current_database() <> 'metra_local'" "$identity_sql"
grep -Fq "pbkdf2-sha256" "$identity_sql"
grep -Fq "refresh_token_hash bytea NOT NULL UNIQUE" "$identity_sql"
grep -Fq "octet_length(refresh_token_hash) = 32" "$identity_sql"
grep -Fq "metra_auth_audit_no_update" "$identity_sql"
grep -Fq "BEFORE UPDATE OR DELETE" "$identity_sql"
grep -Fq "008_local_identity_schema.sql" "$setup"
grep -Fq "metra_auth_credentials" "$verifier"
grep -Fq "metra_auth_sessions" "$verifier"
grep -Fq "metra_auth_audit_no_update" "$verifier"
grep -Fq "public.metra_auth_credentials" "$runtime_role"
grep -Fq "public.metra_auth_sessions" "$runtime_role"
grep -Fq "public.metra_auth_audit_events" "$runtime_role"
grep -Fq "LocalPostgresRegistrationReviewService" "$program"
grep -Fq "LocalPostgresRegistrationSubmissionService" "$program"
grep -Fq "LocalPostgresStationAssignmentService" "$program"
grep -Fq "LocalPostgresAuthorityAccessService" "$program"
grep -Fq "LocalPostgresStationUserDirectoryService" "$program"
grep -Fq "LocalPostgresStationCatalogueReviewService" "$program"
if grep -Fq "Supabase" "$program"; then
  echo "Active API startup still references Supabase." >&2
  exit 1
fi
grep -Fq 'public const string Issuer = "metra-local"' "$jwt_options"
grep -Fq 'MinimumSigningKeyBytes = 32' "$jwt_options"
grep -Fq 'LocalPostgresObservationConnection.GetConnectionString(configuration)' backend/Metra.Api/Infrastructure/LocalPostgresObservationServices.cs
grep -Fq 'candidate.Host?.Trim() ?? string.Empty' backend/Metra.Api/Infrastructure/LocalPostgresConnectionOptions.cs
echo "Local PostgreSQL identity persistence and API wiring contract verified."
