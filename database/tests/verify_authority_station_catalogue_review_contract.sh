#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/002_core_baseline.sql"
verification="database/local/003_verify_operational_baseline.sql"
endpoint="backend/Metra.Api/Features/Stations/StationCatalogueReviewEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresStationAuthorizationService.cs"

# Verify the local PostgreSQL permission predicates and transactional review path.
grep -Fq "CREATE OR REPLACE FUNCTION public.metra_user_has_station_permission(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.metra_user_has_authority_permission(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.metra_user_has_station_owner_authority_permission(" "$baseline"
grep -Fq "permission.revoked_at IS NULL" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.decide_station_catalogue_review(" "$baseline"
grep -Fq "FOR UPDATE" "$baseline"
grep -Fq "to_regprocedure('public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamptz)')" "$verification"
grep -Fq '.RequireStationOwnerAuthorityPermission("stations.catalogue.review")' "$endpoint"
grep -Fq 'metra_user_has_station_owner_authority_permission' "$service"

echo "Local PostgreSQL authority-scoped station catalogue review contract verified."
