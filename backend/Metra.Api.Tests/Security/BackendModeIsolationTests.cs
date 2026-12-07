using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Metra.Api.Features.Observations;
using Metra.Api.Features.Stations;
using Metra.Api.Security;
using Xunit;

namespace Metra.Api.Tests.Security;

/// <summary>
/// Local mode is intentionally fail-closed until a real local persistence and
/// authentication provider is registered. Stale remote credentials must never
/// make a local instance appear ready or activate Supabase-backed services.
/// </summary>
public sealed class BackendModeIsolationTests
{
    [Fact]
    public async Task Local_mode_with_stale_remote_secrets_keeps_remote_services_disabled_and_readiness_closed()
    {
        using var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
            builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["METRA_BACKEND_MODE"] = "local",
                    ["Supabase:Url"] = "https://stale-project.supabase.co",
                    ["Supabase:ServiceRoleKey"] = "stale-test-secret",
                    ["Authentication:Authority"] = "https://stale-project.supabase.co/auth/v1"
                })));

        using var scope = factory.Services.CreateScope();
        Assert.False(scope.ServiceProvider.GetRequiredService<IStationDirectoryService>().IsConfigured);
        Assert.False(scope.ServiceProvider.GetRequiredService<IObservationSubmissionService>().IsConfigured);
        Assert.False(scope.ServiceProvider.GetRequiredService<IStationAuthorizationService>().IsConfigured);

        using var client = factory.CreateClient();
        using var readiness = await client.GetAsync("/api/v1/ready");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, readiness.StatusCode);
        var body = await readiness.Content.ReadAsStringAsync();
        Assert.DoesNotContain("stale-test-secret", body, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Local_mode_does_not_disable_the_authenticated_by_default_boundary()
    {
        using var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
            builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["METRA_BACKEND_MODE"] = "local",
                    ["Supabase:Url"] = "https://stale-project.supabase.co",
                    ["Supabase:ServiceRoleKey"] = "stale-test-secret"
                })));

        using var client = factory.CreateClient();
        using var response = await client.GetAsync("/api/v1/stations");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
