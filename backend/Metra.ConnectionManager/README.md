# METRA Connection Manager

A separately deployable .NET 10 service for listing pre-provisioned database target aliases, testing PostgreSQL connectivity from the manager host, and requesting a read-only probe from the METRA API host agent.

## Run directly (without Docker)

Install the .NET 10 ASP.NET Core Runtime on the server. Publish from the repository root:

```sh
dotnet publish backend/Metra.ConnectionManager/Metra.ConnectionManager.csproj --configuration Release --output /opt/metra/connection-manager
```

Run with `dotnet /opt/metra/connection-manager/Metra.ConnectionManager.dll`. For permanent hosting, register it as a dedicated `systemd` service under a non-root account. Configure its token and target aliases through protected service environment/configuration. Put it behind an approved HTTPS reverse proxy and restrict administrative network access.

## Current implementation boundary

This first executable slice is intentionally **read-only**:
- Lists only target aliases supplied by trusted deployment configuration.
- Resolves database connection strings from named process environment variables.
- Tests reachability using a short timeout from the manager host.
- Can call a separately deployed API Host Agent over an operator-configured, HTTPS-protected, host-allow-listed endpoint to test reachability from the API host itself.
- Requires verified TLS hostname/certificate validation for non-loopback targets.
- Returns no connection string, database host, username, password, or raw provider exception.
- Does not apply a target, change the METRA API connection, run migrations, write to a database, or modify the phone's local database.
- The API Host Agent is also read-only: it probes the database connection already configured on the API host; it cannot switch that connection.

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
- `POST /api/manager/v1/api-host/validate` — authenticated request to the configured API Host Agent.

Send `Authorization: Bearer <METRA_CONNECTION_MANAGER_ADMIN_TOKEN>`. Administrative endpoints return 401 when the token is absent, too short, or incorrect. Use HTTPS at the reverse proxy; do not expose this service over plain public HTTP.

## API Host Agent

Publish the companion service directly with .NET:

```sh
dotnet publish backend/Metra.ApiHostAgent/Metra.ApiHostAgent.csproj --configuration Release --output /opt/metra/api-host-agent
```

Run `dotnet /opt/metra/api-host-agent/Metra.ApiHostAgent.dll` as a separate private system service beside the METRA API. Set `METRA_API_HOST_AGENT_TOKEN` to the same random secret on the manager and agent. The agent reads the database connection string already used by the API host from `METRA_POSTGRES_CONNECTION_STRING` by default. Restrict network access to the manager; do not publish the agent's port to the public internet.

This probe proves connectivity from the API host network, but still does not change the active database. The API's actual database configuration remains independently managed until a separately reviewed cutover/rollback implementation exists.

## Deployment policy

All METRA .NET services run as native processes under the installed .NET 10 runtime and the operating system service manager (such as `systemd`). PostgreSQL runs as a native database service. Container images, registries, and container workflows are not part of the METRA deployment model.
