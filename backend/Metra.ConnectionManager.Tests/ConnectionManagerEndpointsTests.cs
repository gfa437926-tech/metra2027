using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Xunit;

public sealed class ConnectionManagerEndpointsTests : IDisposable
{
    private const string AdminToken = "test-only-connection-manager-token-32chars";
    private const string ConnectionStringVariable = "METRA_CM_TEST_POSTGRES_CONNECTION";
    private readonly WebApplicationFactory<Program> _factory;

    public ConnectionManagerEndpointsTests()
    {
        Environment.SetEnvironmentVariable("METRA_CONNECTION_MANAGER_ADMIN_TOKEN", AdminToken);
        Environment.SetEnvironmentVariable(ConnectionStringVariable, null);
        _factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.ConfigureAppConfiguration((_, configuration) =>
            {
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["ConnectionManager:Targets:0:Id"] = "local-trial",
                    ["ConnectionManager:Targets:0:DisplayName"] = "Local trial",
                    ["ConnectionManager:Targets:0:ConnectionStringEnvironmentVariable"] = ConnectionStringVariable,
                    ["ConnectionManager:Targets:0:AllowLoopbackInsecure"] = "true"
                });
            });
        });
    }

    [Fact]
    public async Task Admin_endpoints_reject_missing_bearer_token()
    {
        using var client = _factory.CreateClient();
        var response = await client.GetAsync("/api/manager/v1/targets");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Target_listing_returns_only_safe_metadata()
    {
        using var client = CreateAuthorizedClient();
        var response = await client.GetAsync("/api/manager/v1/targets");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("local-trial", body, StringComparison.Ordinal);
        Assert.Contains("Local trial", body, StringComparison.Ordinal);
        Assert.DoesNotContain(ConnectionStringVariable, body, StringComparison.Ordinal);
        Assert.DoesNotContain("connectionString", body, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public async Task Unknown_target_is_not_resolved_from_client_input()
    {
        using var client = CreateAuthorizedClient();
        var response = await client.PostAsync("/api/manager/v1/targets/arbitrary-host/validate", null);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task Missing_secret_fails_closed_without_disclosing_configuration()
    {
        using var client = CreateAuthorizedClient();
        var response = await client.PostAsync("/api/manager/v1/targets/local-trial/validate", null);
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        Assert.DoesNotContain(ConnectionStringVariable, body, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Configured_loopback_postgres_is_reachable_without_disclosing_credentials()
    {
        var connectionString = Environment.GetEnvironmentVariable("METRA_CM_TEST_POSTGRES_CONNECTION");
        if (string.IsNullOrWhiteSpace(connectionString))
            return; // CI supplies an isolated PostgreSQL service for this integration test.

        Environment.SetEnvironmentVariable(ConnectionStringVariable, connectionString);
        using var client = CreateAuthorizedClient();
        var response = await client.PostAsync("/api/manager/v1/targets/local-trial/validate", null);
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"status\":\"reachable\"", body, StringComparison.Ordinal);
        Assert.Contains("postgresVersionNumber", body, StringComparison.Ordinal);
        Assert.DoesNotContain("metra_test", body, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("metra-ci-only-password", body, StringComparison.Ordinal);
        Assert.DoesNotContain("127.0.0.1", body, StringComparison.Ordinal);
    }

    private HttpClient CreateAuthorizedClient()
    {
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Authorization =
            new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", AdminToken);
        return client;
    }

    public void Dispose()
    {
        _factory.Dispose();
        Environment.SetEnvironmentVariable("METRA_CONNECTION_MANAGER_ADMIN_TOKEN", null);
        Environment.SetEnvironmentVariable(ConnectionStringVariable, null);
    }
}
