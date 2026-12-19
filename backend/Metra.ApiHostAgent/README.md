# METRA API Host Agent

A small, separately deployable .NET 10 companion service intended to run on the same host/network namespace as the METRA API.

## Purpose

The Connection Manager's database probe only proves reachability from the manager host. This agent performs a read-only probe from the API host, using the API host's own server-side database secret reference. The client cannot submit a hostname, port, database name, username, or connection string.

## Configuration

- `METRA_API_HOST_AGENT_TOKEN`: random bearer token of at least 32 characters.
- `METRA_POSTGRES_CONNECTION_STRING`: connection string for the database currently configured for the API host.
- Optional configuration `ApiHostAgent:DatabaseConnectionStringEnvironmentVariable` selects a different environment-variable name.
- `ApiHostAgent:AllowLoopbackInsecure=true` is permitted only for a local trial profile. Hosted targets must use `SSL Mode=VerifyFull`.

Keep the agent private to the Connection Manager/API-host network. Terminate HTTPS at a trusted reverse proxy or use a private authenticated transport. Do not expose it publicly. Do not reuse the API user's JWT signing key as the agent token.

## Endpoint

- `GET /health`: liveness only.
- `POST /api/agent/v1/database/validate`: bearer-authenticated, read-only `SELECT 1` and PostgreSQL version/database identity check.

The validation response contains only the connected database name, server version number, status, and timestamp. It never returns credentials or connection details. Provider errors are deliberately suppressed.

## Scope and safety

This agent does not switch the API database, edit configuration, run migrations, create roles, grant permissions, back up, restore, or roll back. It must be deployed and configured by an authorized operator. No production host or current phone database is changed by adding this project to the repository.
