using Microsoft.Extensions.Configuration;
using Microsoft.AspNetCore.Mvc.Testing;
using Metra.Api.Infrastructure;
using Metra.Api.Security;
using Xunit;

namespace Metra.Api.Tests.Security;

public sealed class BackendModeIsolationTests
{
    [Fact]
    public void Local_mode_clears_legacy_credentials_and_uses_direct_postgresql_services()
    {
        var configuration = CreateConfiguration("local");

        Assert.Equal("local", BackendModeConfiguration.Apply(configuration));
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);

        Assert.False(new LocalPostgresStationDirectoryService(configuration).IsConfigured);
        Assert.False(new LocalPostgresObservationSubmissionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresStationAuthorizationService(configuration).IsConfigured);
    }

    [Theory]
    [InlineData("supabase")]
    [InlineData("nitc")]
    [InlineData("postgres")]
    [InlineData("sqlite")]
    [InlineData("unknown")]
    public void Non_local_backend_modes_are_rejected_and_legacy_credentials_are_cleared(string mode)
    {
        var configuration = CreateConfiguration(mode);

        Assert.Throws<InvalidOperationException>(() => BackendModeConfiguration.Apply(configuration));

        Assert.Equal("local", configuration["METRA_BACKEND_MODE"]);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    [Fact]
    public async Task Local_mode_keeps_operational_routes_authenticated_and_readiness_closed_without_postgresql()
    {
        using var factory = new WebApplicationFactory<Program>()
            .WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["METRA_BACKEND_MODE"] = "local",
                    ["Supabase:Url"] = "https://stale-project.example.invalid",
                    ["Supabase:ServiceRoleKey"] = "stale-test-secret",
                    ["Authentication:Authority"] = "https://stale-project.example.invalid/auth/v1"
                })));

        using var client = factory.CreateClient();

        using var health = await client.GetAsync("/api/v1/health");
        using var readiness = await client.GetAsync("/api/v1/ready");
        using var operational = await client.GetAsync("/api/v1/registration-roles");

        Assert.Equal(System.Net.HttpStatusCode.OK, health.StatusCode);
        Assert.Equal(System.Net.HttpStatusCode.ServiceUnavailable, readiness.StatusCode);
        Assert.Equal(System.Net.HttpStatusCode.Unauthorized, operational.StatusCode);
    }

    private static ConfigurationManager CreateConfiguration(string mode)
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = mode,
            ["Supabase:Url"] = "https://stale-project.example.invalid",
            ["Supabase:ServiceRoleKey"] = "stale-test-secret",
            ["Authentication:Authority"] = "https://stale-project.example.invalid/auth/v1"
        });
        return configuration;
    }
}
