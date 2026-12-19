#!/usr/bin/env bash
set -Eeuo pipefail

# METRA native systemd installer. It never creates credentials or changes PostgreSQL.
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
UNIT_SOURCE="$ROOT_DIR/deploy/systemd"
UNIT_DEST="/etc/systemd/system"
BACKUP_ROOT="/var/backups/metra-systemd"
SERVICES=(metra-api.service metra-connection-manager.service metra-api-host-agent.service)
PUBLISHED=(
  "/opt/metra/api/Metra.Api.dll"
  "/opt/metra/connection-manager/Metra.ConnectionManager.dll"
  "/opt/metra/api-host-agent/Metra.ApiHostAgent.dll"
)
ENV_FILES=(
  "/etc/metra/api.env"
  "/etc/metra/connection-manager.env"
  "/etc/metra/api-host-agent.env"
)

usage() {
  cat <<'EOF'
METRA native service installer

Usage:
  sudo ./deploy/systemd/install-services.sh --check
  sudo ./deploy/systemd/install-services.sh --install

--check    Validate prerequisites only; make no system changes.
--install  Install units, enable services, and start them.
EOF
}

MODE="${1:---check}"
case "$MODE" in
  --check|--install) ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
info() { printf '[METRA] %s\n' "$*"; }

[[ "$(id -u)" -eq 0 ]] || fail "Run this installer with administrator privileges."
command -v systemctl >/dev/null 2>&1 || fail "systemd/systemctl is not available."
command -v dotnet >/dev/null 2>&1 || fail ".NET runtime is missing."
command -v systemd-analyze >/dev/null 2>&1 || fail "systemd-analyze is missing."
[[ -d "$UNIT_SOURCE" ]] || fail "Unit source directory not found: $UNIT_SOURCE"
getent passwd metra >/dev/null || fail "The dedicated 'metra' service account must be created by the server administrator."
getent group metra >/dev/null || fail "The dedicated 'metra' service group must be created by the server administrator."

DOTNET_INFO="$(dotnet --list-runtimes 2>/dev/null || true)"
grep -Eq '^Microsoft\.AspNetCore\.App 10\.' <<<"$DOTNET_INFO" || fail "ASP.NET Core Runtime 10.x is required."

for i in "${!SERVICES[@]}"; do
  unit="${SERVICES[$i]}"
  source="$UNIT_SOURCE/$unit"
  [[ -s "$source" ]] || fail "Missing or empty unit file: $source"
  [[ -s "${PUBLISHED[$i]}" ]] || fail "Published application is missing: ${PUBLISHED[$i]}"
  env_file="${ENV_FILES[$i]}"
  [[ -f "$env_file" ]] || fail "Required protected environment file is missing: $env_file"
  env_mode="$(stat -c '%a' "$env_file")"
  env_owner="$(stat -c '%u' "$env_file")"
  env_group="$(stat -c '%G' "$env_file")"
  [[ "$env_owner" == "0" ]] || fail "Environment file must be owned by root: $env_file"
  if [[ "$env_mode" == "640" ]]; then
    [[ "$env_group" == "metra" ]] || fail "A 0640 environment file must use the metra group: $env_file"
  elif [[ "$env_mode" != "600" ]]; then
    fail "Environment file permissions must be exactly 0600 or 0640: $env_file"
  fi
done

systemd-analyze verify "$UNIT_SOURCE/metra-api.service" "$UNIT_SOURCE/metra-connection-manager.service" "$UNIT_SOURCE/metra-api-host-agent.service" >/dev/null
info "Preflight passed: .NET 10, service account, published binaries, protected environment files, and unit syntax."

if [[ "$MODE" == "--check" ]]; then
  info "Check-only mode: no files or services were changed."
  exit 0
fi

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"
install -d -o root -g root -m 0700 "$BACKUP_DIR"
declare -A HAD_OLD=()
declare -A WAS_ENABLED=()
declare -A WAS_ACTIVE=()
INSTALLED=()

rollback() {
  local status=$?
  trap - ERR
  if (( status != 0 )); then
    info "Installation failed; restoring previous unit files and service states."
    for unit in "${INSTALLED[@]}"; do
      if [[ "${HAD_OLD[$unit]:-no}" == "yes" ]]; then
        install -o root -g root -m 0644 "$BACKUP_DIR/$unit" "$UNIT_DEST/$unit"
      else
        rm -f "$UNIT_DEST/$unit"
      fi
    done
    systemctl daemon-reload || true
    for unit in "${SERVICES[@]}"; do
      if [[ "${WAS_ENABLED[$unit]:-no}" == "yes" ]]; then systemctl enable "$unit" >/dev/null 2>&1 || true
      else systemctl disable "$unit" >/dev/null 2>&1 || true; fi
      if [[ "${WAS_ACTIVE[$unit]:-no}" == "yes" ]]; then systemctl start "$unit" >/dev/null 2>&1 || true
      else systemctl stop "$unit" >/dev/null 2>&1 || true; fi
    done
  fi
  exit "$status"
}
trap rollback ERR

for unit in "${SERVICES[@]}"; do
  if systemctl is-enabled --quiet "$unit"; then WAS_ENABLED[$unit]=yes; else WAS_ENABLED[$unit]=no; fi
  if systemctl is-active --quiet "$unit"; then WAS_ACTIVE[$unit]=yes; else WAS_ACTIVE[$unit]=no; fi
  if [[ -e "$UNIT_DEST/$unit" ]]; then
    cp -a "$UNIT_DEST/$unit" "$BACKUP_DIR/$unit"
    HAD_OLD[$unit]=yes
  else
    HAD_OLD[$unit]=no
  fi
done

for unit in "${SERVICES[@]}"; do
  install -o root -g root -m 0644 "$UNIT_SOURCE/$unit" "$UNIT_DEST/$unit"
  INSTALLED+=("$unit")
done

systemd-analyze verify "${SERVICES[@]/#/$UNIT_DEST/}" >/dev/null
systemctl daemon-reload
for unit in "${SERVICES[@]}"; do
  systemctl enable --now "$unit"
done

trap - ERR
info "All three METRA services were installed, enabled, and started."
info "Previous unit files, if any, are backed up in: $BACKUP_DIR"
info "No database schema, role, password, grant, or migration was changed."
