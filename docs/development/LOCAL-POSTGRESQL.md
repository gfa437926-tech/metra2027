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
& "C:\Program Files\PostgreSQL\17\bin\psql.exe" -h 127.0.0.1 -p 5432 -U postgres -d postgres -W
```

At the `postgres=#` prompt, verify the server:

```sql
SELECT version();
SHOW port;
\q
```

If PostgreSQL was installed in a different directory, adjust the executable path.

## 3. Create the dedicated METRA development role and database

The repository includes a provisioning script. Run this from PowerShell in the
repository root after PostgreSQL 17 has been installed:

```powershell
& "C:\Program Files\PostgreSQL\17\bin\psql.exe" -h 127.0.0.1 -p 5432 -U postgres -d postgres -W -v ON_ERROR_STOP=1 -f "database/local/setup_metra_local.psql"
```

Before provisioning, the script fails closed unless it is connected as a PostgreSQL administrator to the `postgres` maintenance database on loopback port `5432`. It does not proceed against a remote host, a different database, or a non-administrator session. The verification SQL also raises an error unless the connection is to `metra_local` as `metra_local_app`, the connection is loopback-only, the application role has no elevated role attributes, and the application role owns the database.

The script creates a non-superuser application role and the empty database if
they do not already exist. It asks you to enter the application password
interactively using psql's password prompt; the password is not stored in the
script, repository, or command history.

If the script is run again, it reuses the existing role/database and prompts
you to reset the local role password. Do not run it against a remote or
production database.

## 4. Verify the application login

Run:

```powershell
& "C:\Program Files\PostgreSQL\17\bin\psql.exe" -h 127.0.0.1 -p 5432 -U metra_local_app -d metra_local -W -f "database/local/verify_metra_local.sql"
```

Enter the application-role password. Confirm that the output reports
`metra_local`, `metra_local_app`, and port `5432`. The role should not be a
superuser and should not have database/role creation or replication privileges.

## 5. Connection values

| Setting | Value |
|---|---|
| Host | `127.0.0.1` |
| Port | `5432` |
| Database | `metra_local` |
| Username | `metra_local_app` |
| Password | The unique password entered during provisioning |
| SSL | Not required for loopback-only local development |

Do not put the password in source control, screenshots, logs, or client/mobile
configuration. The application must use the non-superuser role, never the
`postgres` administrator.

## 6. Local security and backups

- Keep PostgreSQL bound to loopback for this workstation-only setup. Do not
  enable remote/LAN access or open port 5432 in Windows Firewall.
- Never commit database passwords or connection strings.
- Back up the local database before destructive tests or schema experiments.
- Do not run migrations against the legacy database or a production service.

## 7. Next METRA integration phase

The next code phase is to design a PostgreSQL repository/data-access layer for
the existing ASP.NET API, with explicit parity for authentication, account and
station isolation, permissions, draft/submit idempotency, review workflows,
transactions, and concurrency behavior.

Before that implementation, the proposed schema and migration/rollback plan
must be reviewed and approved. No schema, migration, RLS, RPC, or existing
database changes are part of this Windows installation step.
