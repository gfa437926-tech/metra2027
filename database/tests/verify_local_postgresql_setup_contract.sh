#!/usr/bin/env bash
set -euo pipefail

setup="database/local/setup_metra_local.psql"
verify="database/local/verify_metra_local.sql"

test -f "$setup"
test -f "$verify"

# Provisioning must fail closed unless it targets the documented local
# maintenance database, loopback interface, port, and admin context.
grep -Fq "current_database() <> 'postgres'" "$setup"
grep -Fq "inet_server_addr() <<= '127.0.0.0/8'::cidr" "$setup"
grep -Fq "inet_server_port() <> 5432" "$setup"
grep -Fq "current_setting('is_superuser') <> 'on'" "$setup"
grep -Fq "\\password metra_local_app" "$setup"
grep -Fq "NOSUPERUSER" "$setup"
grep -Fq "NOCREATEDB" "$setup"
grep -Fq "NOCREATEROLE" "$setup"
grep -Fq "NOREPLICATION" "$setup"
grep -Fq "TEMPLATE template0" "$setup"

# Verification must reject wrong database/user, non-loopback connections,
# excessive role attributes, and an unexpected database owner.
grep -Fq "current_database() <> 'metra_local'" "$verify"
grep -Fq "current_user <> 'metra_local_app'" "$verify"
grep -Fq "inet_server_port() <> 5432" "$verify"
grep -Fq "role_is_superuser OR role_can_create_db OR role_can_create_role OR role_can_replicate" "$verify"
grep -Fq "database_owner <> current_user" "$verify"

echo "Local PostgreSQL provisioning source contract passed."
