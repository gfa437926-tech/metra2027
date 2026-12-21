using System.Net;
using Metra.Api.Infrastructure;

namespace Metra.Api.Features.Auth;

public sealed record LocalSetupStatusResponse(
    string State,
    bool CanCreateAdministrator,
    bool CanSignIn,
    bool FirstAdministratorProvisioningAvailable,
    bool MultiUserCredentialStoreAvailable,
    IReadOnlyList<string> AuthenticationBlockers,
    IReadOnlyList<string> AdministratorProvisioningBlockers,
    string RecommendedAction);

/// <summary>
/// Read-only first-run diagnostics for the local Android/Windows installation.
/// This endpoint never creates or modifies database objects, credentials, users,
/// memberships, roles, or permissions.
/// </summary>
public static class LocalSetupStatusEndpoints
{
    private static readonly string[] CurrentAdministratorProvisioningBlockers =
    [
        "first_admin_provisioning_endpoint_not_implemented",
        "multi_user_password_credential_store_missing",
        "one_time_setup_state_record_missing",
        "initial_authority_scope_not_selected",
        "initial_system_admin_assignment_not_approved"
    ];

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
                return Results.Ok(CreateInfrastructureBlockedStatus(
                    "dependencies_missing",
                    "postgres_connection_not_configured",
                    "run_local_postgres_installer"));

            if (!await postgres.ProbeAsync(cancellationToken))
                return Results.Ok(CreateInfrastructureBlockedStatus(
                    "database_unavailable",
                    "postgres_not_reachable",
                    "start_local_postgresql_service"));

            if (!await postgres.IsOperationalSchemaReadyAsync(cancellationToken))
                return Results.Ok(CreateInfrastructureBlockedStatus(
                    "schema_incompatible",
                    "local_operational_schema_incompatible",
                    "repair_schema_with_reviewed_support"));

            var bootstrapAccountActive =
                localTokens.HasBootstrapUserId &&
                localTokens.BootstrapUserId is { } userId &&
                await postgres.IsActiveAccountAsync(userId, cancellationToken);

            return Results.Ok(CreateConfiguredStatus(localTokens, bootstrapAccountActive));
        })
        .AllowAnonymous()
        .WithTags("Local Setup")
        .WithName("GetLocalSetupStatus");

        return endpoints;
    }

    public static LocalSetupStatusResponse CreateInfrastructureBlockedStatus(
        string state,
        string blocker,
        string recommendedAction) =>
        new(
            State: state,
            CanCreateAdministrator: false,
            CanSignIn: false,
            FirstAdministratorProvisioningAvailable: false,
            MultiUserCredentialStoreAvailable: false,
            AuthenticationBlockers: [blocker],
            AdministratorProvisioningBlockers: CurrentAdministratorProvisioningBlockers,
            RecommendedAction: recommendedAction);

    public static LocalSetupStatusResponse CreateConfiguredStatus(
        ILocalTokenIssuer localTokens,
        bool bootstrapAccountActive)
    {
        ArgumentNullException.ThrowIfNull(localTokens);

        var state = ResolveAuthenticationState(localTokens.IsConfigured, bootstrapAccountActive);
        var authenticationBlockers = new List<string>();

        if (!localTokens.HasSigningKey)
            authenticationBlockers.Add("local_signing_key_missing");
        if (!localTokens.HasBootstrapPassword)
            authenticationBlockers.Add("local_bootstrap_password_missing");
        if (!localTokens.HasBootstrapUserId)
            authenticationBlockers.Add("bootstrap_user_id_not_provisioned");
        if (localTokens.HasBootstrapUserId && !bootstrapAccountActive)
            authenticationBlockers.Add("bootstrap_account_not_active");
        if (!localTokens.HasValidIssuerAndAudience)
            authenticationBlockers.Add("local_token_issuer_or_audience_invalid");

        return new LocalSetupStatusResponse(
            State: state,
            CanCreateAdministrator: false,
            CanSignIn: state == "legacy_auth_configured",
            FirstAdministratorProvisioningAvailable: false,
            MultiUserCredentialStoreAvailable: false,
            AuthenticationBlockers: authenticationBlockers,
            AdministratorProvisioningBlockers: CurrentAdministratorProvisioningBlockers,
            RecommendedAction: state == "legacy_auth_configured"
                ? "sign_in"
                : "complete_reviewed_first_admin_provisioning");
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
