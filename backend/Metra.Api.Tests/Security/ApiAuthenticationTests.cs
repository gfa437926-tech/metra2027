using System.Net;
using System.Text;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Metra.Api.Features.Auth;
using Metra.Api.Features.Stations;
using Metra.Api.Features.Users;
using Metra.Api.Security;
using System.Text.Json;
using Xunit;

namespace Metra.Api.Tests.Security;

public sealed class ApiAuthenticationTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly HttpClient _client;
    private readonly WebApplicationFactory<Program> _factory;

    public ApiAuthenticationTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
        _client = factory.CreateClient();
    }

    [Fact]
    public void Local_token_issuer_fails_closed_without_an_approved_bootstrap_user_id()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:Local:SigningKey"] = new string('S', 64),
                ["Authentication:Local:BootstrapPassword"] = "generated-bootstrap-secret-with-sufficient-length"
            })
            .Build();

        var issuer = new LocalTokenIssuer(configuration);

        Assert.False(issuer.IsConfigured);
        Assert.Null(issuer.BootstrapUserId);
        Assert.Null(issuer.TryIssue("generated-bootstrap-secret-with-sufficient-length"));
    }

    [Fact]
    public void Every_supabase_dependency_client_has_a_bounded_timeout()
    {
        var clients = _factory.Services.GetRequiredService<IHttpClientFactory>();
        var names = new[]
        {
            "SupabaseStationAuthorizationService",
            "SupabaseObservationSubmissionService",
            "SupabaseObservationDecisionService",
            "SupabaseObservationQueueService",
            "SupabaseStationDirectoryService",
            "SupabaseStationCatalogueReviewService",
            "SupabaseRegistrationReviewService",
            "SupabaseRegistrationSubmissionService",
            "SupabaseStationUserDirectoryService",
            "SupabaseStationAuditService",
            "SupabaseStationAssignmentService",
            "SupabaseAuthorityAccessService"
        };

        foreach (var name in names)
            Assert.Equal(TimeSpan.FromSeconds(8), clients.CreateClient(name).Timeout);
    }

    [Fact]
    public void Supabase_services_remain_unconfigured_without_an_explicit_https_project_url()
    {
        using var scope = _factory.Services.CreateScope();

        Assert.False(scope.ServiceProvider.GetRequiredService<IStationDirectoryService>().IsConfigured);
        Assert.False(scope.ServiceProvider.GetRequiredService<Metra.Api.Features.Observations.IObservationSubmissionService>().IsConfigured);
        Assert.False(scope.ServiceProvider.GetRequiredService<Metra.Api.Security.IStationAuthorizationService>().IsConfigured);
    }

    [Fact]
    public void Supabase_services_reject_plain_http_even_when_a_service_key_is_present()
    {
        using var configuredFactory = _factory.WithWebHostBuilder(builder =>
            builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["Supabase:Url"] = "http://localhost:54321",
                    ["Supabase:ServiceRoleKey"] = "test-only-placeholder"
                })));
        using var scope = configuredFactory.Services.CreateScope();

        Assert.False(scope.ServiceProvider.GetRequiredService<IStationDirectoryService>().IsConfigured);
        Assert.False(scope.ServiceProvider.GetRequiredService<Metra.Api.Features.Observations.IObservationSubmissionService>().IsConfigured);
        Assert.False(scope.ServiceProvider.GetRequiredService<Metra.Api.Security.IStationAuthorizationService>().IsConfigured);
    }

    [Theory]
    [InlineData("local")]
    [InlineData("unknown-provider")]
    public void Local_and_unknown_backend_modes_clear_remote_credentials(string mode)
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = mode,
            ["Supabase:Url"] = "https://metra-test.supabase.co",
            ["Supabase:ServiceRoleKey"] = "test-only-placeholder",
            ["Authentication:Authority"] = "https://remote-auth.example"
        });

        var selectedMode = BackendModeConfiguration.Apply(configuration);

        Assert.Equal(mode, selectedMode);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    [Fact]
    public void Missing_backend_mode_defaults_to_local_and_clears_remote_credentials()
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Supabase:Url"] = "https://metra-test.supabase.co",
            ["Supabase:ServiceRoleKey"] = "test-only-placeholder",
            ["Authentication:Authority"] = "https://metra-test.supabase.co/auth/v1"
        });

        Assert.Equal("local", BackendModeConfiguration.Apply(configuration));
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    [Fact]
    public void Explicit_supabase_mode_preserves_remote_configuration()
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = "supabase",
            ["Supabase:Url"] = "https://metra-test.supabase.co",
            ["Supabase:ServiceRoleKey"] = "test-only-placeholder"
        });

        Assert.Equal("supabase", BackendModeConfiguration.Apply(configuration));
        Assert.Equal("https://metra-test.supabase.co", configuration["Supabase:Url"]);
        Assert.Equal("test-only-placeholder", configuration["Supabase:ServiceRoleKey"]);
    }

    [Fact]
    public void Nitc_mode_does_not_reuse_supabase_credentials()
    {
        var configuration = new ConfigurationManager();
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = "nitc",
            ["Supabase:Url"] = "https://metra-test.supabase.co",
            ["Supabase:ServiceRoleKey"] = "test-only-placeholder",
            ["Authentication:Authority"] = "https://metra-test.supabase.co/auth/v1"
        });

        Assert.Equal("nitc", BackendModeConfiguration.Apply(configuration));
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    [Fact]
    public async Task Health_endpoint_is_anonymous()
    {
        using var response = await _client.GetAsync("/api/v1/health");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Readiness_endpoint_is_anonymous_but_fails_when_server_dependencies_are_missing()
    {
        using var response = await _client.GetAsync("/api/v1/ready");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    [Fact]
    public async Task Readiness_endpoint_fails_when_supabase_probe_fails_even_if_credentials_are_present()
    {
        using var configuredFactory = CreateConfiguredReadinessFactory(stations: null);
        using var client = configuredFactory.CreateClient();

        using var response = await client.GetAsync("/api/v1/ready");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        Assert.DoesNotContain("test-only-placeholder", body, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Readiness_endpoint_fails_when_station_audit_service_is_not_configured()
    {
        using var configuredFactory = CreateConfiguredReadinessFactory(
            JsonDocument.Parse("[]").RootElement.Clone(), auditConfigured: false);
        using var client = configuredFactory.CreateClient();

        using var response = await client.GetAsync("/api/v1/ready");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    [Fact]
    public async Task Readiness_endpoint_succeeds_only_after_station_catalogue_probe_succeeds()
    {
        using var configuredFactory = CreateConfiguredReadinessFactory(JsonDocument.Parse("[]").RootElement.Clone());
        using var client = configuredFactory.CreateClient();

        using var response = await client.GetAsync("/api/v1/ready");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        Assert.Contains("\"status\":\"ready\"", body, StringComparison.Ordinal);
    }

    private WebApplicationFactory<Program> CreateConfiguredReadinessFactory(
        JsonElement? stations, bool auditConfigured = true)
    {
        return _factory.WithWebHostBuilder(builder =>
        {
            builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["METRA_BACKEND_MODE"] = "local",
                    ["ConnectionStrings:MetraLocal"] =
                        "Host=127.0.0.1;Port=55432;Database=metra_local;Username=metra_local_api;Password=test-only-placeholder"
                }));
            builder.ConfigureTestServices(services =>
            {
                services.RemoveAll<IStationDirectoryService>();
                services.AddSingleton<IStationDirectoryService>(
                    new ReadinessStationDirectoryStub(stations));
                services.RemoveAll<IStationAuditService>();
                services.AddSingleton<IStationAuditService>(
                    new ReadinessStationAuditStub(auditConfigured));
            });
        });
    }

    private sealed class ReadinessStationAuditStub(bool isConfigured) : IStationAuditService
    {
        public bool IsConfigured => isConfigured;

        public Task<JsonElement?> GetAuditAsync(
            Guid stationId, int limit, CancellationToken cancellationToken) =>
            Task.FromResult<JsonElement?>(JsonDocument.Parse("[]").RootElement.Clone());
    }

    private sealed class ReadinessStationDirectoryStub(JsonElement? stations) : IStationDirectoryService
    {
        public bool IsConfigured => true;

        public Task<JsonElement?> GetStationsAsync(
            int limit, int offset, string? stationType, CancellationToken cancellationToken) =>
            Task.FromResult(stations);
    }

    [Theory]
    [InlineData("/api/v1/observations/daily/validate")]
    [InlineData("/api/v1/observations/hourly/validate")]
    [InlineData("/api/v1/observations/phenomena/validate")]
    [InlineData("/api/v1/stations/11111111-1111-1111-1111-111111111111/observations")]
    [InlineData("/api/v1/stations/11111111-1111-1111-1111-111111111111/observations/22222222-2222-2222-2222-222222222222/decision")]
    [InlineData("/api/v1/stations/11111111-1111-1111-1111-111111111111/audit-log")]
    public async Task Every_protected_station_endpoint_requires_authentication(string path)
    {
        using var response = await SendUnauthenticated(path);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData("/api/v1/observations/daily/validate")]
    [InlineData("/api/v1/observations/hourly/validate")]
    [InlineData("/api/v1/observations/phenomena/validate")]
    [InlineData("/api/v1/stations")]
    [InlineData("/api/v1/stations/11111111-1111-1111-1111-111111111111/observations")]
    [InlineData("/api/v1/stations/11111111-1111-1111-1111-111111111111/observations/22222222-2222-2222-2222-222222222222/decision")]
    [InlineData("/api/v1/stations/11111111-1111-1111-1111-111111111111/audit-log")]
    public async Task Malformed_bearer_token_is_rejected_for_observation_and_station_endpoints(string path)
    {
        using var request = new HttpRequestMessage(path.StartsWith("/api/v1/stations", StringComparison.Ordinal) && !path.EndsWith("/decision", StringComparison.Ordinal) ? HttpMethod.Get : HttpMethod.Post, path);
        request.Headers.Authorization =
            new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", "not-a-jwt");
        if (request.Method == HttpMethod.Post) request.Content = new StringContent("{}", Encoding.UTF8, "application/json");

        using var response = await _client.SendAsync(request);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData("/api/v1/stations")]
    [InlineData("/api/v1/stations?limit=500&offset=0")]
    public async Task Station_directory_requires_authentication(string path)
    {
        using var response = await _client.GetAsync(path);
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData("GET", "/api/v1/authorities")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/membership-roles")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-options")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/access-queue?kind=membership")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/access-audit")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/memberships")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/memberships/22222222-2222-2222-2222-222222222222/decision")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/memberships/22222222-2222-2222-2222-222222222222/revocation")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-grants")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-grants/22222222-2222-2222-2222-222222222222/decision")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-grants/22222222-2222-2222-2222-222222222222/revocation")]
    public async Task Every_authority_access_endpoint_requires_authentication(string method, string path)
    {
        using var request = new HttpRequestMessage(new HttpMethod(method), path);
        if (request.Method == HttpMethod.Post)
            request.Content = new StringContent("{}", Encoding.UTF8, "application/json");

        using var response = await _client.SendAsync(request);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData("GET", "/api/v1/authorities")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/membership-roles")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-options")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/access-queue?kind=membership")]
    [InlineData("GET", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/access-audit")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/memberships")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/memberships/22222222-2222-2222-2222-222222222222/decision")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/memberships/22222222-2222-2222-2222-222222222222/revocation")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-grants")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-grants/22222222-2222-2222-2222-222222222222/decision")]
    [InlineData("POST", "/api/v1/authorities/11111111-1111-1111-1111-111111111111/permission-grants/22222222-2222-2222-2222-222222222222/revocation")]
    public async Task Malformed_bearer_token_is_rejected_for_authority_access_endpoints(string method, string path)
    {
        using var request = new HttpRequestMessage(new HttpMethod(method), path);
        request.Headers.Authorization =
            new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", "not-a-jwt");
        if (request.Method == HttpMethod.Post)
            request.Content = new StringContent("{}", Encoding.UTF8, "application/json");

        using var response = await _client.SendAsync(request);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    private Task<HttpResponseMessage> SendUnauthenticated(string path)
    {
        if (path.StartsWith("/api/v1/stations", StringComparison.Ordinal) && !path.EndsWith("/decision", StringComparison.Ordinal))
            return _client.GetAsync(path);
        return _client.PostAsync(path, new StringContent("{}", Encoding.UTF8, "application/json"));
    }
}
