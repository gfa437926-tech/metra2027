#!/usr/bin/env bash
set -euo pipefail

baseline="database/local/002_core_baseline.sql"
seed="database/local/004_seed_role_permissions.sql"
endpoint="backend/Metra.Api/Features/Stations/StationCatalogueReviewEndpoints.cs"
service="backend/Metra.Api/Infrastructure/LocalPostgresStationCatalogueReviewService.cs"
program="backend/Metra.Api/Program.cs"

grep -Fq "('network_director', 'stations.catalogue.review')" "$seed"
grep -Fq "ON CONFLICT (role_code, permission_code) DO NOTHING" "$seed"
grep -Fq "CREATE OR REPLACE FUNCTION public.metra_user_has_station_owner_authority_permission(" "$baseline"
grep -Fq "CREATE OR REPLACE FUNCTION public.decide_station_catalogue_review(" "$baseline"
grep -Fq "permission.revoked_at IS NULL" "$baseline"
grep -Fq "FOR UPDATE" "$baseline"

grep -Fq 'request.ExpectedStatus != "pending"' "$endpoint"
grep -Fq 'request.Decision is not ("approved" or "rejected" or "changes_requested")' "$endpoint"
grep -Fq "StationCatalogueReviewRequestGuard.GetError(request)" "$endpoint"
grep -Fq '.RequireStationOwnerAuthorityPermission("stations.catalogue.review")' "$endpoint"
grep -Fq "public.decide_station_catalogue_review(" "$service"
grep -Fq 'AddScoped<IStationCatalogueReviewService, LocalPostgresStationCatalogueReviewService>' "$program"

echo "Local PostgreSQL station catalogue review authorization contract verified."
