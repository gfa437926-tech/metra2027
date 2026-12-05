#!/usr/bin/env bash
set -euo pipefail

submission_sql="supabase/migrations/20261103164003_create_operational_observation_submission.sql"
decision_sql="supabase/migrations/20261103220500_harden_observation_decision_null_validation.sql"

test -f "$submission_sql"
test -f "$decision_sql"

require_sql() {
  local file="$1"
  local fragment="$2"
  if ! grep -Fq "$fragment" "$file"; then
    echo "Missing observation lifecycle SQL contract in $file: $fragment" >&2
    exit 1
  fi
}

# Submission: scope, idempotency, conditional submit permission, and atomic audit.
require_sql "$submission_sql" "unique (station_id, created_by, idempotency_key)"
require_sql "$submission_sql" "on conflict (station_id, created_by, idempotency_key) do nothing"
require_sql "$submission_sql" "for update"
require_sql "$submission_sql" "metra_user_has_station_permission(p_user_id, p_station_id, 'observation.create')"
require_sql "$submission_sql" "metra_user_has_station_permission(p_user_id, p_station_id, 'observation.submit')"
require_sql "$submission_sql" "insert into public.metra_observation_audit_events"
require_sql "$submission_sql" "set search_path = pg_catalog, public"
require_sql "$submission_sql" "alter table public.metra_observations force row level security"
require_sql "$submission_sql" "alter table public.metra_observation_audit_events force row level security"
require_sql "$submission_sql" "before update or delete on public.metra_observation_audit_events"

# Review: station-bound row lock, submitted-state guard, decision-specific permission,
# and state/audit mutation in the same RPC transaction.
require_sql "$decision_sql" "p_decision is null or p_decision not in ('approve','return_for_correction')"
require_sql "$decision_sql" "metra_user_has_station_permission(p_user_id,p_station_id,v_permission)"
require_sql "$decision_sql" "where id=p_observation_id and station_id=p_station_id for update"
require_sql "$decision_sql" "if v_row.status <> 'submitted' then"
require_sql "$decision_sql" "update public.metra_observations"
require_sql "$decision_sql" "insert into public.metra_observation_audit_events"
require_sql "$decision_sql" "set search_path = pg_catalog, public"
require_sql "$decision_sql" "to service_role"

echo "Observation lifecycle SQL source contract verified (static check only; no SQL was executed)."
