# Local PostgreSQL on Windows (native installation)

## Goal and safety

Install PostgreSQL directly as a Windows service. Docker is not required.

This creates an isolated local development database named `metra_local`.
It does not connect the METRA API yet, create application tables, import any
existing data, or modify Supabase/legacy databases.

The current ASP.NET API still uses Supabase-specific data services. A PostgreSQL
data-access implementation and an approved schema are required before API
requests can use this database. This setup deliberately leaves those contracts
unchanged.

## 1. Install PostgreSQL

1. Open the official [PostgreSQL Windows download page](https://www.postgresql.org/download/windows/).
2. Choose the EDB interactive installer. PostgreSQL 17 is the selected major
   version for this development environment.
3. Run the installer as Administrator.
4. Select **PostgreSQL Server**, **pgAdmin 4**, and **Command Line Tools**.
5. Keep the default installation and data directories unless you have a
   deliberate storage plan.
6. Set a strong, unique password for the built-in `postgres` administrator.
   Save it in your password manager; do not put it in the repository.
7. Use port **5432**. Keep the default locale unless the machine has a specific
   locale requirement.
8. Finish installation. The installer registers PostgreSQL as a Windows
   service and starts it.

Official installation instructions:
https://www.enterprisedb.com/docs/supported-open-source/postgresql/installing/windows/

## 2. Verify the Windows service

Open **Services** (press Win+R, enter `services.msc`) and locate the service
named similar to `postgresql-x64-17`. Its status should be **Running**.

Open SQL Shell (psql) from the Start menu, or open PowerShell and run:

```powershell
& "C:\Program Files\PostgreSQL\17\bin\psql.exe" -h 127.0.0.1 -p 5432 -U postgres -d postgres
```

Enter the administrator password created during installation. At the `postgres=#`
prompt, verify the server:

```sql
SELECT version();
SHOW port;
\q
```

If PostgreSQL was installed in a different directory, adjust the executable path.

## 3. Create the dedicated METRA development role and database

Open **pgAdmin 4**, connect to the local server, then open **Query Tool** on
the default `postgres` database.

First, execute the following statement by itself. Replace the password with a
strong, unique local password before running it:

```sql
CREATE ROLE metra_local_app
  LOGIN
  PASSWORD 'REPLACE_WITH_A_UNIQUE_STRONG_PASSWORD';
```

Then execute this as a separate Query Tool operation (CREATE DATABASE must not
run inside a transaction):

```sql
CREATE DATABASE metra_local
  OWNER metra_local_app
  ENCODING 'UTF8'
  TEMPLATE template0;
```

The application role is not a PostgreSQL superuser. Do not use the `postgres`
administrator account from the application.

Connection values:

| Setting | Value |
|---|---|
| Host | `127.0.0.1` |
| Port | `5432` |
| Database | `metra_local` |
| Username | `metra_local_app` |
| Password | The unique password set above |
| SSL | Not required for loopback-only local development |

## 4. Verify the application login

In PowerShell, run the following command. It prompts for the application
password without placing it in command history:

```powershell
& "C:\Program Files\PostgreSQL\17\bin\psql.exe" -h 127.0.0.1 -p 5432 -U metra_local_app -d metra_local -W
```

Then execute:

```sql
SELECT current_database(), current_user, inet_server_addr(), inet_server_port();
\q
```

Expected database/user: `metra_local` / `metra_local_app`.

## 5. Local security and backups

- Keep PostgreSQL bound to loopback for this workstation-only setup. Do not
  enable remote/LAN access or open port 5432 in Windows Firewall.
- Never commit database passwords or connection strings.
- Do not use the `postgres` superuser in application configuration.
- Back up the local database before any destructive test or schema experiment.
- Do not run migrations against the legacy database or a production service.

## 6. Next METRA integration phase

The next code phase is to design a PostgreSQL repository/data-access layer for
the existing ASP.NET API, with explicit parity for authentication, account and
station isolation, permissions, draft/submit idempotency, review workflows,
transactions, and concurrency behavior.

Before that implementation, the proposed schema and migration/rollback plan
must be reviewed and approved. No schema, migration, RLS, RPC, or existing
database changes are part of this Windows installation step.
