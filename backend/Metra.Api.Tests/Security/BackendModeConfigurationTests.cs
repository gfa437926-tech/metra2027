using Microsoft.Extensions.Configuration;
using Metra.Api.Security;
using Xunit;

namespace Metra.Api.Tests.Security;

public sealed class BackendModeConfigurationTests
{
    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("local")]
    [InlineData("LOCAL")]
    public void Defaults_to_local_postgresql_and_clears_legacy_provider_credentials(string? requestedMode)
    {
        var configuration = CreateConfiguration(requestedMode);

        var appliedMode = BackendModeConfiguration.Apply(configuration);

        Assert.Equal("local", appliedMode);
        Assert.Equal("local", configuration["METRA_BACKEND_MODE"]);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    [Theory]
    [InlineData("supabase")]
    [InlineData("postgres")]
    [InlineData("sqlite")]
    [InlineData("unknown")]
    public void Rejects_non_local_backend_modes_and_clears_legacy_credentials(string requestedMode)
    {
        var configuration = CreateConfiguration(requestedMode);

        Assert.Throws<InvalidOperationException>(() => BackendModeConfiguration.Apply(configuration));

        Assert.Equal("local", configuration["METRA_BACKEND_MODE"]);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    private static ConfigurationManager CreateConfiguration(string? requestedMode)
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = requestedMode,
            ["Supabase:Url"] = "https://legacy.example.invalid",
            ["Supabase:ServiceRoleKey"] = "must-not-be-used",
            ["Authentication:Authority"] = "https://legacy.example.invalid/auth/v1"
        });
        return configuration;
    }
}
