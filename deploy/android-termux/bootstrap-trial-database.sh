#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
umask 077

# Creates a NEW isolated METRA trial PostgreSQL cluster.
# It never reads, initializes, resets, or modifies Termux's default PostgreSQL cluster.
readonly SOURCE_REV="83b5d69f011b1950f1733cdb61ff56fed188773a"
readonly SOURCE_ARCHIVE_URL="https://codeload.github.com/gfa437926-tech/metra2027/tar.gz/${SOURCE_REV}"
readonly TRIAL_DATA_DIR="${PREFIX:?Termux PREFIX is required}/var/lib/metra-trial-postgres"
readonly TRIAL_CONFIG_DIR="$PREFIX/etc/metra-trial"
readonly TRIAL_ENV_FILE="$TRIAL_CONFIG_DIR/api.env"
readonly TRIAL_LOG_DIR="$PREFIX/var/log/metra-trial"
readonly TRIAL_LOG_FILE="$TRIAL_LOG_DIR/postgres.log"
readonly TRIAL_PORT="5433"
readonly TRIAL_DB="metra_local"
readonly ADMIN_ROLE="metra_trial_admin"
readonly API_ROLE="metra_local_api"
readonly SOCKET_DIR="$PREFIX/tmp"
readonly LOCK_DIR="$PREFIX/var/run/metra-trial-bootstrap.lock"

fail() { printf 'METRA_SETUP_ERROR:%s\n' "$1" >&2; exit 1; }
info() { printf 'METRA_SETUP:%s\n' "$1"; }

[[ "$(uname -m)" == "aarch64" ]] || fail "unsupported_device_architecture"
[[ -n "${PREFIX:-}" && "$PREFIX" == /data/data/com.termux/files/usr ]] || fail "not_running_inside_termux"

if ! command -v pg_ctl >/dev/null 2>&1 || ! command -v psql >/dev/null 2>&1 || \
   ! command -v curl >/dev/null 2>&1 || ! command -v openssl >/dev/null 2>&1; then
  pkg update -y
  pkg install -y postgresql curl openssl-tool
fi
command -v pg_ctl >/dev/null 2>&1 || fail "postgresql_package_unavailable"
command -v psql >/dev/null 2>&1 || fail "postgresql_client_unavailable"
command -v curl >/dev/null 2>&1 || fail "curl_unavailable"
command -v openssl >/dev/null 2>&1 || fail "secure_random_generator_unavailable"

mkdir -p "$PREFIX/var/run" "$TRIAL_CONFIG_DIR" "$TRIAL_LOG_DIR" "$SOCKET_DIR"
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  fail "setup_already_running"
fi
cleanup() {
  rm -rf "$LOCK_DIR"
  [[ -n "${WORK_DIR:-}" && -d "${WORK_DIR:-}" ]] && rm -rf "$WORK_DIR"
}
trap cleanup EXIT

WORK_DIR="$(mktemp -d "$PREFIX/tmp/metra-trial-setup.XXXXXX")"
ARCHIVE="$WORK_DIR/source.tar.gz"
SOURCE_DIR="$WORK_DIR/source"

info "checking_source"
curl --fail --location --silent --show-error "$SOURCE_ARCHIVE_URL" -o "$ARCHIVE" || fail "source_download_failed"
mkdir "$SOURCE_DIR"
tar -xzf "$ARCHIVE" -C "$SOURCE_DIR" --strip-components=1

SQL_CORE="$SOURCE_DIR/database/local/002_core_baseline.sql"
SQL_REGISTRATION="$SOURCE_DIR/database/local/005_registration_workflow.sql"
SQL_ROLES="$SOURCE_DIR/database/seeds/001_role_catalogue.sql"
SQL_PERMISSIONS="$SOURCE_DIR/database/local/004_seed_role_permissions.sql"
SQL_VERIFY="$SOURCE_DIR/database/local/001_verify_metra_local_schema.sql"
SQL_VERIFY_OPERATIONAL="$SOURCE_DIR/database/local/003_verify_operational_baseline.sql"
for file in "$SQL_CORE" "$SQL_REGISTRATION" "$SQL_ROLES" "$SQL_PERMISSIONS" "$SQL_VERIFY" "$SQL_VERIFY_OPERATIONAL"; do
  [[ -s "$file" ]] || fail "required_schema_asset_missing"
done

# A pre-existing trial cluster must have its own config. Never silently rotate
# its API password or infer credentials from the user's existing PostgreSQL.
if [[ -d "$TRIAL_DATA_DIR" && ! -s "$TRIAL_DATA_DIR/PG_VERSION" ]]; then
  [[ -z "$(find "$TRIAL_DATA_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]] || fail "trial_data_directory_not_a_postgresql_cluster"
fi

if [[ -s "$TRIAL_ENV_FILE" ]]; then
  # This file is created by this script with mode 0600 and contains hex-only secrets.
  # shellcheck disable=SC1090
  source "$TRIAL_ENV_FILE"
  [[ "${METRA_TRIAL_DB_PASSWORD:-}" =~ ^[a-f0-9]{64}$ ]] || fail "trial_secret_file_invalid"
  [[ "${METRA_TRIAL_SIGNING_KEY:-}" =~ ^[a-f0-9]{128}$ ]] || fail "trial_secret_file_invalid"
else
  if [[ -s "$TRIAL_DATA_DIR/PG_VERSION" ]]; then
    fail "trial_secret_file_missing_manual_recovery_required"
  fi
  METRA_TRIAL_DB_PASSWORD="$(openssl rand -hex 32)"
  METRA_TRIAL_SIGNING_KEY="$(openssl rand -hex 64)"
  TEMP_ENV="$TRIAL_ENV_FILE.tmp.$$"
  {
    printf 'METRA_TRIAL_DB_PASSWORD=%s\n' "$METRA_TRIAL_DB_PASSWORD"
    printf 'METRA_TRIAL_SIGNING_KEY=%s\n' "$METRA_TRIAL_SIGNING_KEY"
    printf 'METRA_BACKEND_MODE=local\n'
    printf "METRA_POSTGRES_CONNECTION_STRING='Host=127.0.0.1;Port=%s;Database=%s;Username=%s;Password=%s;Pooling=true;Timeout=5;Command Timeout=5'\n" "$TRIAL_PORT" "$TRIAL_DB" "$API_ROLE" "$METRA_TRIAL_DB_PASSWORD"
    printf "ConnectionStrings__MetraLocal='Host=127.0.0.1;Port=%s;Database=%s;Username=%s;Password=%s;Pooling=true;Timeout=5;Command Timeout=5'\n" "$TRIAL_PORT" "$TRIAL_DB" "$API_ROLE" "$METRA_TRIAL_DB_PASSWORD"
    printf 'Authentication__Local__SigningKey=%s\n' "$METRA_TRIAL_SIGNING_KEY"
    printf 'ASPNETCORE_URLS=http://127.0.0.1:5000\n'
  } > "$TEMP_ENV"
  chmod 600 "$TEMP_ENV"
  mv "$TEMP_ENV" "$TRIAL_ENV_FILE"
fi

if [[ ! -s "$TRIAL_DATA_DIR/PG_VERSION" ]]; then
  if [[ -d "$TRIAL_DATA_DIR" ]] && [[ -n "$(find "$TRIAL_DATA_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
    fail "refusing_nonempty_uninitialized_trial_directory"
  fi
  info "initializing_isolated_trial_cluster"
  initdb -D "$TRIAL_DATA_DIR" --username="$ADMIN_ROLE" --encoding=UTF8 --auth-local=trust --auth-host=scram-sha-256 >/dev/null
fi

# Re-assert loopback-only settings on every run. This only touches the new
# METRA trial cluster's own configuration, never Termux's default cluster.
cat >> "$TRIAL_DATA_DIR/postgresql.conf" <<EOF
listen_addresses = '127.0.0.1'
port = $TRIAL_PORT
unix_socket_directories = '$SOCKET_DIR'
password_encryption = 'scram-sha-256'
EOF

if pg_ctl -D "$TRIAL_DATA_DIR" status >/dev/null 2>&1; then
  info "trial_cluster_already_running"
else
  if pg_isready -h 127.0.0.1 -p "$TRIAL_PORT" >/dev/null 2>&1; then
    fail "trial_port_in_use_by_another_service"
  fi
  info "starting_isolated_trial_cluster"
  pg_ctl -D "$TRIAL_DATA_DIR" -l "$TRIAL_LOG_FILE" -o "-h 127.0.0.1 -p $TRIAL_PORT -k $SOCKET_DIR" -w start >/dev/null || fail "trial_postgres_start_failed"
fi

PGSOCKET_ARGS=(-h "$SOCKET_DIR" -p "$TRIAL_PORT" -U "$ADMIN_ROLE")
psql "${PGSOCKET_ARGS[@]}" -d postgres -X -v ON_ERROR_STOP=1 -Atc "SELECT current_setting('data_directory')" | grep -Fx "$TRIAL_DATA_DIR" >/dev/null || fail "trial_cluster_identity_mismatch"

DB_EXISTS="$(psql "${PGSOCKET_ARGS[@]}" -d postgres -X -Atc "SELECT 1 FROM pg_database WHERE datname='$TRIAL_DB'")"
if [[ "$DB_EXISTS" != "1" ]]; then
  info "creating_trial_database"
  createdb "${PGSOCKET_ARGS[@]}" -O "$ADMIN_ROLE" "$TRIAL_DB" || fail "trial_database_creation_failed"
fi

# The API role exists only inside this new, isolated cluster. It is never
# created or altered in the user's existing Termux PostgreSQL cluster.
psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -c "DO \$role\$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='$API_ROLE') THEN CREATE ROLE $API_ROLE LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD '$METRA_TRIAL_DB_PASSWORD'; END IF; END \$role\$;" || fail "trial_runtime_role_creation_failed"

TABLE_COUNT="$(psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -Atc "SELECT count(*) FROM pg_tables WHERE schemaname='public'")"
if [[ "$TABLE_COUNT" == "0" ]]; then
  info "applying_reviewed_local_schema"
  psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -f "$SQL_CORE" >/dev/null || fail "core_schema_install_failed"
  psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -f "$SQL_REGISTRATION" >/dev/null || fail "registration_schema_install_failed"
  psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -f "$SQL_ROLES" >/dev/null || fail "role_catalogue_seed_failed"
  psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -f "$SQL_PERMISSIONS" >/dev/null || fail "role_permission_seed_failed"
else
  info "existing_trial_schema_detected_verifying_without_reinstall"
fi

# Least-privilege runtime grants mirror scripts/local-postgres/setup-runtime-role.ps1.
psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 <<SQL >/dev/null || fail "runtime_role_grants_failed"
ALTER ROLE $API_ROLE LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD '$METRA_TRIAL_DB_PASSWORD';
GRANT CONNECT ON DATABASE $TRIAL_DB TO $API_ROLE;
GRANT USAGE ON SCHEMA public TO $API_ROLE;
GRANT SELECT ON TABLE public.countries, public.meteorological_authorities, public.metra_account_states,
  public.metra_user_profiles, public.registration_requests, public.metra_role_catalogue,
  public.metra_role_permissions, public.station_catalogue, public.station_coordinates,
  public.authority_memberships, public.station_assignments, public.permission_grants,
  public.metra_observations TO $API_ROLE;
GRANT INSERT ON public.metra_user_profiles, public.metra_account_states,
  public.registration_requests, public.registration_audit_events TO $API_ROLE;
GRANT USAGE, SELECT ON SEQUENCE public.registration_audit_events_id_seq TO $API_ROLE;
GRANT INSERT (station_id, created_by, observation_type, observed_at, payload, status,
  initial_status, idempotency_key, submitted_at) ON public.metra_observations TO $API_ROLE;
GRANT UPDATE (status, reviewed_by, reviewed_at, review_note, updated_at)
  ON public.metra_observations TO $API_ROLE;
GRANT INSERT (observation_id, station_id, actor_user_id, event_type, from_status, to_status, note)
  ON public.metra_observation_audit_events TO $API_ROLE;
GRANT USAGE, SELECT ON SEQUENCE public.metra_observation_audit_events_id_seq TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.metra_user_has_station_permission(uuid,uuid,text) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.metra_user_has_authority_permission(uuid,uuid,text) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.metra_user_has_station_owner_authority_permission(uuid,uuid,text) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_station_audit_log(uuid,integer) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_station_registration_queue(uuid,text,integer) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_station_registration_audit(uuid,integer) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_station_system_registration_queue(uuid,text,integer,uuid) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_station_system_registration_audit(uuid,integer,uuid) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.request_station_assignment(uuid,uuid,text,uuid,text,timestamptz,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.decide_station_assignment(uuid,uuid,text,uuid,text,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.revoke_station_assignment(uuid,uuid,uuid,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_authority_access_queue(uuid,text,uuid,integer) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_authority_access_audit(uuid,uuid,integer) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_authority_permission_options(uuid,uuid) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_authority_membership_roles(uuid) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.get_authority_catalogue() TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.revoke_authority_permission_grant(uuid,uuid,uuid,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.decide_authority_permission_grant(uuid,uuid,uuid,text,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.request_authority_permission_grant(uuid,uuid,text,text,timestamptz,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.revoke_authority_membership(uuid,uuid,uuid,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.decide_authority_membership(uuid,uuid,uuid,text,text,timestamptz) TO $API_ROLE;
GRANT EXECUTE ON FUNCTION public.request_authority_membership(uuid,uuid,text,uuid,text,timestamptz,timestamptz) TO $API_ROLE;
SQL

psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -f "$SQL_VERIFY" >/dev/null || fail "local_schema_verification_failed"
psql "${PGSOCKET_ARGS[@]}" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -f "$SQL_VERIFY_OPERATIONAL" >/dev/null || fail "operational_schema_verification_failed"

PGPASSWORD="$METRA_TRIAL_DB_PASSWORD" psql -h 127.0.0.1 -p "$TRIAL_PORT" -U "$API_ROLE" -d "$TRIAL_DB" -X -v ON_ERROR_STOP=1 -Atc "SELECT current_database() || ':' || current_user || ':' || (SELECT current_setting('server_version_num'))" | grep -E '^metra_local:metra_local_api:[0-9]+$' >/dev/null || fail "runtime_connection_verification_failed"

info "DATABASE_READY"
info "DATABASE_HOST=127.0.0.1"
info "DATABASE_PORT=$TRIAL_PORT"
info "DATABASE_NAME=$TRIAL_DB"
info "DATABASE_ROLE=$API_ROLE"
info "API_ENV_FILE=$TRIAL_ENV_FILE"
info "EXISTING_POSTGRES_CLUSTER_PRESERVED"
