\set ON_ERROR_STOP on

DO $
DECLARE
    role_is_superuser boolean;
    role_can_create_db boolean;
    role_can_create_role boolean;
    role_can_replicate boolean;
    database_owner text;
BEGIN
    IF current_database() <> 'metra_local' THEN
        RAISE EXCEPTION 'Expected database metra_local, got %', current_database();
    END IF;
    IF current_user <> 'metra_local_app' THEN
        RAISE EXCEPTION 'Expected login metra_local_app, got %', current_user;
    END IF;
    IF inet_server_port() <> 5432
       OR inet_server_addr() IS NULL
       OR NOT (
           inet_server_addr() <<= '127.0.0.0/8'::cidr
           OR inet_server_addr() = '::1'::inet
       ) THEN
        RAISE EXCEPTION 'Expected a loopback PostgreSQL connection on port 5432';
    END IF;

    SELECT rolsuper, rolcreatedb, rolcreaterole, rolreplication
      INTO role_is_superuser, role_can_create_db, role_can_create_role, role_can_replicate
      FROM pg_roles
     WHERE rolname = current_user;

    SELECT pg_get_userbyid(datdba)
      INTO database_owner
      FROM pg_database
     WHERE datname = current_database();

    IF role_is_superuser OR role_can_create_db OR role_can_create_role OR role_can_replicate THEN
        RAISE EXCEPTION 'Application role has excessive PostgreSQL privileges';
    END IF;
    IF database_owner <> current_user THEN
        RAISE EXCEPTION 'Expected metra_local_app to own metra_local; actual owner: %', database_owner;
    END IF;
END
$;

SELECT
    current_database() AS database_name,
    current_user AS database_user,
    inet_server_addr() AS server_address,
    inet_server_port() AS server_port,
    version() AS postgres_version;

SELECT
    rolname,
    rolsuper,
    rolcreatedb,
    rolcreaterole,
    rolreplication
FROM pg_roles
WHERE rolname = current_user;
