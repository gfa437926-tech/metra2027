using Metra.Api.Features.Auth;
using Xunit;

namespace Metra.Api.Tests.Features.Auth;

public sealed class LocalSetupStatusEndpointsTests
{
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
}
