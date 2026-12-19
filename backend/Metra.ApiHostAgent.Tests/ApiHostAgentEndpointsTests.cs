using System.Net;
using System.Net.Http.Headers;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Xunit;

public sealed class ApiHostAgentEndpointsTests : IDisposable
{
    private const string Token = "api-host-agent-test-token-at-least-32";
    private const string SecretVariable = "METRA_API_HOST_AGENT_TEST_CONNECTION";
    private readonly WebApplicationFactory<Program> _factory;

    public ApiHostAgentEndpointsTests()
    {
        Environment.SetEnvironmentVariable("METRA_API_HOST_AGENT_TOKEN", Token);
        Environment.SetEnvironmentVariable(SecretVariable, null);
        _factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["ApiHostAgent:DatabaseConnectionStringEnvironmentVariable"] = SecretVariable,
                    ["ApiHostAgent:AllowLoopbackInsecure"] = "true"
                }));
        });
    }

    [Fact]
    public async Task Database_probe_requires_bearer_authentication()
    {
        using var client = _factory.CreateClient();
        var response = await client.PostAsync("/api/agent/v1/database/validate", null);
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Missing_database_secret_fails_closed()
    {
        using var client = CreateAuthorizedClient();
        var response = await client.PostAsync("/api/agent/v1/database/validate", null);
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        Assert.DoesNotContain(SecretVariable, body, StringComparison.Ordinal);
        Assert.DoesNotContain("connectionString", body, StringComparison.OrdinalIgnoreCase);
    }

    private HttpClient CreateAuthorizedClient()
    {
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", Token);
        return client;
    }

    public void Dispose()
    {
        _factory.Dispose();
        Environment.SetEnvironmentVariable("METRA_API_HOST_AGENT_TOKEN", null);
        Environment.SetEnvironmentVariable(SecretVariable, null);
    }
}
