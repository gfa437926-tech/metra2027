using Microsoft.Extensions.Configuration;
using Metra.Api.Features.Observations;
using Metra.Api.Features.Stations;
using Metra.Api.Security;
using Xunit;

namespace Metra.Api.Tests.Security;

/// <summary>
/// Local mode is intentionally fail-closed until a real local persistence and
/// authentication provider is registered. Stale remote credentials must never
/// make Supabase-backed services appear configured.
/// </summary>
public sealed class BackendModeIsolationTests
{
    [Fact]
    public void Local_mode_with_stale_remote_secrets_keeps_supabase_services_disabled()
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = "local",
            ["Supabase:Url"] = "https://stale-project.supabase.co",
            ["Supabase:ServiceRoleKey"] = "stale-test-secret",
            ["Authentication:Authority"] = "https://stale-project.supabase.co/auth/v1"
        });

        Assert.Equal("local", BackendModeConfiguration.Apply(configuration));
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);

        var clients = new TestHttpClientFactory();
        Assert.False(new SupabaseStationDirectoryService(clients, configuration).IsConfigured);
        Assert.False(new SupabaseObservationSubmissionService(clients, configuration).IsConfigured);
        Assert.False(new SupabaseStationAuthorizationService(clients, configuration).IsConfigured);
    }


    [Theory]
    [InlineData("local")]
    [InlineData("nitc")]
    [InlineData("unknown")]
    public void Non_supabase_modes_never_consume_stale_supabase_credentials(string mode)
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = mode,
            ["Supabase:Url"] = "https://stale-project.supabase.co",
            ["Supabase:ServiceRoleKey"] = "stale-test-secret",
            ["Authentication:Authority"] = "https://stale-project.supabase.co/auth/v1"
        });

        Assert.Equal(mode, BackendModeConfiguration.Apply(configuration));
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);

        var clients = new TestHttpClientFactory();
        Assert.False(new SupabaseStationDirectoryService(clients, configuration).IsConfigured);
        Assert.False(new SupabaseObservationSubmissionService(clients, configuration).IsConfigured);
        Assert.False(new SupabaseStationAuthorizationService(clients, configuration).IsConfigured);
    }

    [Fact]
    public async Task Local_mode_does_not_disable_the_authenticated_by_default_boundary()
    {
        using var factory = new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program>()
            .WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["METRA_BACKEND_MODE"] = "local",
                    ["Supabase:Url"] = "https://stale-project.supabase.co",
                    ["Supabase:ServiceRoleKey"] = "stale-test-secret"
                })));

        using var client = factory.CreateClient();
        using var response = await client.GetAsync("/api/v1/stations");

        Assert.Equal(System.Net.HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData("local")]
    [InlineData("nitc")]
    [InlineData("unknown")]
    public async Task Non_supabase_modes_report_liveness_but_never_dependency_readiness(string mode)
    {
        using var factory = new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program>()
            .WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["METRA_BACKEND_MODE"] = mode,
                    ["Supabase:Url"] = "https://stale-project.supabase.co",
                    ["Supabase:ServiceRoleKey"] = "stale-test-secret"
                })));

        using var client = factory.CreateClient();

        using var health = await client.GetAsync("/api/v1/health");
        using var readiness = await client.GetAsync("/api/v1/ready");

        Assert.Equal(System.Net.HttpStatusCode.OK, health.StatusCode);
        Assert.Equal(System.Net.HttpStatusCode.ServiceUnavailable, readiness.StatusCode);
    }

    private sealed class TestHttpClientFactory : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new();
    }
}
