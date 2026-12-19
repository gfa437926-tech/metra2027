# METRA native Linux deployment (without Docker)

METRA services are published as ordinary .NET 10 applications and run directly under the installed ASP.NET Core runtime. PostgreSQL is installed and managed as a native operating-system service. Docker, container images, and container registries are not part of this deployment.

## Service layout

| Service | Published directory | Environment file | Suggested bind |
|---|---|---|---|
| METRA API | /opt/metra/api | /etc/metra/api.env | 127.0.0.1:5000 |
| Connection Manager | /opt/metra/connection-manager | /etc/metra/connection-manager.env | 127.0.0.1:5082 |
| API Host Agent | /opt/metra/api-host-agent | /etc/metra/api-host-agent.env | 127.0.0.1:5081 |

The bind addresses are deployment choices, not public endpoints. Keep the agent private to the manager/API host. Put public HTTPS termination and access policy at the institution's approved reverse proxy or gateway.

## Publish

Install the .NET 10 ASP.NET Core Runtime and PostgreSQL using the operating system's native package manager. Create a dedicated non-root metra service account and the /opt/metra and /etc/metra directories with restrictive ownership and permissions.

Publish each service from the repository root:

    dotnet publish backend/Metra.Api/Metra.Api.csproj -c Release -o /opt/metra/api
    dotnet publish backend/Metra.ConnectionManager/Metra.ConnectionManager.csproj -c Release -o /opt/metra/connection-manager
    dotnet publish backend/Metra.ApiHostAgent/Metra.ApiHostAgent.csproj -c Release -o /opt/metra/api-host-agent

Copy the matching unit files from deploy/systemd/ into /etc/systemd/system/.

## Environment and secrets

Create these protected files as root-owned, group-readable only by the service group (for example mode 0640). Do not commit their contents:

- /etc/metra/api.env
- /etc/metra/connection-manager.env
- /etc/metra/api-host-agent.env

Set ASPNETCORE_URLS in each file to its chosen loopback bind. Put database credentials, JWT signing keys, bootstrap credentials, and manager/agent tokens only in server-side secret configuration. Never put them in Flutter assets, APK files, Git, or public documentation.

The API's database-provider configuration must match the provider actually deployed. The API Host Agent must reference the same database connection used by the API process; do not assume its default environment-variable name is correct for a particular installation. Configure the exact variable name explicitly and verify it before enabling the probe.

## Install and manage services

After reviewing the environment files and unit paths:

    sudo systemctl daemon-reload
    sudo systemctl enable --now metra-api.service
    sudo systemctl enable --now metra-connection-manager.service
    sudo systemctl enable --now metra-api-host-agent.service

Check status and logs with:

    systemctl status metra-api metra-connection-manager metra-api-host-agent
    journalctl -u metra-api -n 100 --no-pager
    journalctl -u metra-connection-manager -n 100 --no-pager
    journalctl -u metra-api-host-agent -n 100 --no-pager

These commands are for the server operator. They are not required from the METRA mobile user after the services have been installed and enabled.

## Important deployment boundary

These unit files define how to run the services; adding them to Git does not install or start anything on a phone or external institution's server. No institution host, DNS, firewall, TLS certificate, database, credentials, schema, roles, grants, or migrations are configured by this repository change.

The Connection Manager and API Host Agent remain read-only validation components. They do not yet perform a live database cutover, migration, backup/restore, or rollback. Keep the production database unchanged until those capabilities are implemented, tested, reviewed, and explicitly approved.
