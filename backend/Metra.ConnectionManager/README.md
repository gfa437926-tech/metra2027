# METRA Connection Manager

A separately deployable .NET 10 service for listing pre-provisioned database target aliases, testing PostgreSQL connectivity from the manager host, and requesting a read-only probe from the METRA API host agent.

## Current implementation boundary

This first executable slice is intentionally **read-only**:
- Lists only target aliases supplied by trusted deployment configuration.
- Resolves database connection strings from named process environment variables.
- Tests reachability using a short timeout from the manager host.\n- Can call a separately deployed API Host Agent over an operator-configured, HTTPS-protected, host-allow-listed endpoint to test reachability from the API host itself.
- Requires verified TLS hostname/certificate validation for non-loopback targets.
- Returns no connection string, database host, username, password, or raw provider exception.
- Does not apply a target, change the METRA API connection, run migrations, write to a database, or modify the phone's local database.\n- The API Host Agent is also read-only: it probes the database connection already configured on the API host; it cannot switch that connection.

Do not describe this release as supporting live database cutover yet. The deployment adapter, approval workflow, persistent audit log, and rollback orchestration are later phases.

## Required environment

Set `METRA_CONNECTION_MANAGER_ADMIN_TOKEN` to a random secret of at least 32 characters in the host secret manager. Never commit it or place it in the Flutter app.

Configure named targets in `ConnectionManager:Targets`. Example deployment configuration (illustrative only):

```json
{
  "ConnectionManager": {
    "Targets": [
      {
        "Id": "local-trial",
        "DisplayName": "Local trial database",
        "ConnectionStringEnvironmentVariable": "METRA_CM_LOCAL_TRIAL_CONNECTION",
        "AllowLoopbackInsecure": true
      },
      {
        "Id": "institution-host",
        "DisplayName": "Approved institutional host",
        "ConnectionStringEnvironmentVariable": "METRA_CM_INSTITUTION_CONNECTION",
        "AllowLoopbackInsecure": false
      }
    ]
  }
}
```

Set the named environment variables to their respective PostgreSQL connection strings through the host's protected secret interface. Hosted connection strings must set `SSL Mode=VerifyFull`. The service rejects unknown target IDs and never accepts a client-supplied hostname or connection string.

## Endpoints

- `GET /health` — liveness only; contains no deployment details.
- `GET /api/manager/v1/targets` — authenticated target aliases and safe display metadata.
- `POST /api/manager/v1/targets/{targetId}/validate` — authenticated, read-only connection probe.

Send `Authorization: Bearer <METRA_CONNECTION_MANAGER_ADMIN_TOKEN>`. Administrative endpoints return 401 when the token is absent, too short, or incorrect. Use HTTPS at the reverse proxy; do not expose this service over plain public HTTP.

## Container

Build from repository root:

```sh
docker build -f backend/Metra.ConnectionManager/Dockerfile -t metra-connection-manager:local .
```

The container listens on port 8080. Configure secrets and target aliases at runtime, not in the image.

## Safety and next phase

The service currently has no endpoint that changes the active METRA API database. A future cutover must be implemented through a narrowly scoped deployment adapter, explicit production approval, immutable audit events, pre-cutover verified backup, readiness checks, and automatic rollback. It must not execute arbitrary shell commands or accept arbitrary URLs from the web interface.


## API Host Agent

Build the companion service from repository root:

```sh
docker build -f backend/Metra.ApiHostAgent/Dockerfile -t metra-api-host-agent:local .
```

Run it privately beside the METRA API. Set `METRA_API_HOST_AGENT_TOKEN` to the same random secret on the manager and agent. The agent reads the database connection string already used by the API host from `METRA_POSTGRES_CONNECTION_STRING` by default. The manager stores only the agent URL in trusted deployment configuration and the token in the host secret store. Restrict network access to the manager; do not publish the agent's port to the public internet.

This probe proves connectivity from the API host network, but still does not change the active database. The API's actual database configuration remains independently managed until a separately reviewed cutover/rollback implementation exists.
