-- METRA local development database bootstrap.
-- Creates an EMPTY database only; no application schema or migrations.
-- Run with psql against the local PostgreSQL maintenance database (postgres).

SELECT 'CREATE DATABASE metra_local ENCODING ''UTF8'' TEMPLATE template0'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'metra_local')
\gexec

\connect metra_local

SELECT current_database() AS database_name,
       current_setting('server_encoding') AS server_encoding,
       current_setting('server_version') AS server_version;
