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

            // A configured JWT issuer is not enough: the bootstrap identity must
            // still exist as an active METRA account in the selected PostgreSQL DB.
            var bootstrapAccountActive =
                localTokens.IsConfigured &&
                localTokens.BootstrapUserId is { } userId &&
                await postgres.IsActiveAccountAsync(userId, cancellationToken);

            return Results.Ok(new
            {
                state = ResolveAuthenticationState(localTokens.IsConfigured, bootstrapAccountActive),
                canCreateAdministrator = false
            });
        })
        .AllowAnonymous()
        .WithTags("Local Setup")
        .WithName("GetLocalSetupStatus");

        return endpoints;
    }

    /// <summary>
    /// Describes whether local authentication is usable without implying that
    /// this diagnostic endpoint can provision the first METRA administrator.
    /// </summary>
    public static string ResolveAuthenticationState(bool tokenIssuerConfigured, bool bootstrapAccountActive)
    {
        if (!tokenIssuerConfigured)
            return "administrator_setup_required";

        return bootstrapAccountActive
            ? "legacy_auth_configured"
            : "bootstrap_account_unavailable";
    }
}
