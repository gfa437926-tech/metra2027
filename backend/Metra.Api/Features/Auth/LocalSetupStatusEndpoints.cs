using System.Net;
using Metra.Api.Infrastructure;

namespace Metra.Api.Features.Auth;

/// <summary>
/// Read-only first-run diagnostics for the local Android installation.
/// This endpoint never creates or modifies database objects or credentials.
/// </summary>
public static class LocalSetupStatusEndpoints
{
    public static IEndpointRouteBuilder MapLocalSetupStatusEndpoints(
        this IEndpointRouteBuilder endpoints,
        string backendMode)
    {
        endpoints.MapGet("/api/v1/setup/local/status", async Task<IResult> (
            HttpContext http,
            ILocalPostgresReadiness postgres,
            ILocalTokenIssuer localTokens,
            CancellationToken cancellationToken) =>
        {
            if (backendMode != "local" ||
                http.Connection.RemoteIpAddress is not { } remoteAddress ||
                !IPAddress.IsLoopback(remoteAddress))
                return Results.NotFound();

            if (!postgres.IsConfigured)
                return Results.Ok(new { state = "dependencies_missing", canCreateAdministrator = false });

            if (!await postgres.ProbeAsync(cancellationToken))
                return Results.Ok(new { state = "database_unavailable", canCreateAdministrator = false });

            if (!await postgres.IsOperationalSchemaReadyAsync(cancellationToken))
                return Results.Ok(new { state = "schema_incompatible", canCreateAdministrator = false });

            // The current bootstrap-token flow only authenticates an existing
            // account; it is not first-administrator provisioning.
            return Results.Ok(new
            {
                state = localTokens.IsConfigured ? "legacy_auth_configured" : "administrator_setup_required",
                canCreateAdministrator = false
            });
        })
        .AllowAnonymous()
        .WithTags("Local Setup")
        .WithName("GetLocalSetupStatus");

        return endpoints;
    }
}
