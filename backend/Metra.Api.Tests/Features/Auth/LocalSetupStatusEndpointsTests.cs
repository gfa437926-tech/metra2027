using Metra.Api.Features.Auth;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Features.Auth;

public sealed class LocalSetupStatusEndpointsTests
{
    private const string SigningKey = "metra-local-test-signing-key-at-least-32-bytes";
    private const string Password = "local-test-bootstrap-password-with-length";
    private const string UserId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";

    private static LocalTokenIssuer CreateIssuer(
        string? signingKey = SigningKey,
        string? password = Password,
        string? userId = null)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:Local:SigningKey"] = signingKey,
                ["Authentication:Local:BootstrapPassword"] = password,
                ["Authentication:Local:BootstrapUserId"] = userId,
                ["Authentication:Local:Issuer"] = "metra-local-test",
                ["Authentication:Local:Audience"] = "metra-mobile-test"
            })
            .Build();

        return new LocalTokenIssuer(configuration);
    }

    [Theory]
    [InlineData(false, false, "administrator_setup_required")]
    [InlineData(false, true, "administrator_setup_required")]
    [InlineData(true, false, "bootstrap_account_unavailable")]
    [InlineData(true, true, "legacy_auth_configured")]
    public void Resolves_local_authentication_state_from_configuration_and_account_activity(
        bool tokenIssuerConfigured,
        bool bootstrapAccountActive,
        string expectedState)
    {
        Assert.Equal(
            expectedState,
            LocalSetupStatusEndpoints.ResolveAuthenticationState(
                tokenIssuerConfigured,
                bootstrapAccountActive));
    }

    [Fact]
    public void Reports_missing_bootstrap_user_id_without_ever_enabling_first_admin_creation()
    {
        var issuer = CreateIssuer();
        var status = LocalSetupStatusEndpoints.CreateConfiguredStatus(
            issuer,
            bootstrapAccountActive: false);

        Assert.Equal("administrator_setup_required", status.State);
        Assert.Contains("bootstrap_user_id_not_provisioned", status.AuthenticationBlockers);
        Assert.False(status.CanCreateAdministrator);
        Assert.False(status.CanSignIn);
        Assert.False(status.FirstAdministratorProvisioningAvailable);
        Assert.False(status.MultiUserCredentialStoreAvailable);
        Assert.Contains(
            "first_admin_provisioning_endpoint_not_implemented",
            status.AdministratorProvisioningBlockers);
        Assert.Contains(
            "initial_authority_scope_not_selected",
            status.AdministratorProvisioningBlockers);
        Assert.Equal("complete_reviewed_first_admin_provisioning", status.RecommendedAction);
    }

    [Fact]
    public void Reports_missing_secret_components_without_returning_secret_values()
    {
        var issuer = CreateIssuer(signingKey: null, password: null);
        var status = LocalSetupStatusEndpoints.CreateConfiguredStatus(
            issuer,
            bootstrapAccountActive: false);

        Assert.Contains("local_signing_key_missing", status.AuthenticationBlockers);
        Assert.Contains("local_bootstrap_password_missing", status.AuthenticationBlockers);
        Assert.Contains("bootstrap_user_id_not_provisioned", status.AuthenticationBlockers);
        Assert.DoesNotContain(Password, string.Join('|', status.AuthenticationBlockers));
        Assert.DoesNotContain(SigningKey, string.Join('|', status.AuthenticationBlockers));
    }

    [Fact]
    public void Active_legacy_bootstrap_account_can_sign_in_but_cannot_create_another_administrator()
    {
        var issuer = CreateIssuer(userId: UserId);
        var status = LocalSetupStatusEndpoints.CreateConfiguredStatus(
            issuer,
            bootstrapAccountActive: true);

        Assert.Equal("legacy_auth_configured", status.State);
        Assert.True(status.CanSignIn);
        Assert.False(status.CanCreateAdministrator);
        Assert.False(status.FirstAdministratorProvisioningAvailable);
        Assert.Contains("multi_user_password_credential_store_missing",
            status.AdministratorProvisioningBlockers);
        Assert.Equal("sign_in", status.RecommendedAction);
    }

    [Fact]
    public void Database_unavailable_status_is_read_only_and_never_offers_account_creation()
    {
        var status = LocalSetupStatusEndpoints.CreateInfrastructureBlockedStatus(
            "database_unavailable",
            "postgres_not_reachable",
            "start_local_postgresql_service");

        Assert.Equal("database_unavailable", status.State);
        Assert.Contains("postgres_not_reachable", status.AuthenticationBlockers);
        Assert.False(status.CanCreateAdministrator);
        Assert.False(status.CanSignIn);
        Assert.False(status.FirstAdministratorProvisioningAvailable);
    }
}
