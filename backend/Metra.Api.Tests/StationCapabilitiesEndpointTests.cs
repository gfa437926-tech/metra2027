using System.Collections.Concurrent;
using System.Net;
using System.Security.Claims;
using System.Text.Encodings.Web;
using Metra.Api.Security;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Xunit;

namespace Metra.Api.Tests;

public sealed class StationCapabilitiesEndpointTests
{
    [Fact]
    public async Task Capabilities_are_computed_for_the_requested_station_and_return_only_server_decisions()
    {
        var userId = Guid.NewGuid();
        var stationId = Guid.NewGuid();
        var authorization = new FakeAuthorization(userId, stationId);

        await using var factory = CreateFactory(authorization);
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-User", userId.ToString());

        using var response = await client.GetAsync($"/api/v1/stations/{stationId}/capabilities");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"source\":\"server_authorization\"", body);
        Assert.Contains("\"observation.create\":true", body);
        Assert.Contains("\"observation.review\":false", body);
        Assert.Contains("\"registrations.system.approve\":true", body);
        Assert.Contains("\"observation.submit\":true", body);
        Assert.Contains("\"stations.catalogue.review\":true", body);
        Assert.Contains(stationId.ToString(), body);
        Assert.Equal(8, authorization.StationPermissionCalls);
        Assert.Equal(2, authorization.OwnerPermissionCalls);
        Assert.All(authorization.CheckedStationIds, id => Assert.Equal(stationId, id));
    }

    [Fact]
    public async Task Capabilities_for_another_station_are_denied_by_the_authorization_service()
    {
        var userId = Guid.NewGuid();
        var assignedStationId = Guid.NewGuid();
        var requestedStationId = Guid.NewGuid();
        var authorization = new FakeAuthorization(userId, assignedStationId);

        await using var factory = CreateFactory(authorization);
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-User", userId.ToString());

        using var response = await client.GetAsync($"/api/v1/stations/{requestedStationId}/capabilities");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"observation.create\":false", body);
        Assert.Contains("\"registrations.system.approve\":false", body);
        Assert.All(authorization.CheckedStationIds, id => Assert.Equal(requestedStationId, id));
    }

    [Fact]
    public async Task Capability_lookup_fails_closed_when_authorization_dependency_is_unavailable()
    {
        var userId = Guid.NewGuid();
        var stationId = Guid.NewGuid();
        var authorization = new FakeAuthorization(userId, stationId) { IsConfigured = false };

        await using var factory = CreateFactory(authorization);
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-User", userId.ToString());

        using var response = await client.GetAsync($"/api/v1/stations/{stationId}/capabilities");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        Assert.Equal(0, authorization.StationPermissionCalls);
        Assert.Equal(0, authorization.OwnerPermissionCalls);
    }

    private static WebApplicationFactory<Program> CreateFactory(FakeAuthorization authorization) =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.UseEnvironment("Development");
            builder.ConfigureTestServices(services =>
            {
                services.AddAuthentication(options =>
                {
                    options.DefaultAuthenticateScheme = TestAuthenticationHandler.Scheme;
                    options.DefaultChallengeScheme = TestAuthenticationHandler.Scheme;
                    options.DefaultForbidScheme = TestAuthenticationHandler.Scheme;
                }).AddScheme<AuthenticationSchemeOptions, TestAuthenticationHandler>(
                    TestAuthenticationHandler.Scheme, _ => { });
                services.RemoveAll<IStationAuthorizationService>();
                services.AddSingleton<IStationAuthorizationService>(authorization);
            });
        });

    private sealed class FakeAuthorization(Guid allowedUserId, Guid allowedStationId)
        : IStationAuthorizationService
    {
        public bool IsConfigured { get; set; } = true;
        private int _stationPermissionCalls;
        private int _ownerPermissionCalls;
        public int StationPermissionCalls => Volatile.Read(ref _stationPermissionCalls);
        public int OwnerPermissionCalls => Volatile.Read(ref _ownerPermissionCalls);
        public ConcurrentBag<Guid> CheckedStationIds { get; } = new();

        public Task<bool> HasStationPermissionAsync(
            Guid userId, Guid stationId, string permissionCode,
            CancellationToken cancellationToken = default)
        {
            Interlocked.Increment(ref _stationPermissionCalls);
            CheckedStationIds.Add(stationId);
            return Task.FromResult(IsConfigured && userId == allowedUserId &&
                stationId == allowedStationId && permissionCode is "observation.create" or "observation.submit");
        }

        public Task<bool> HasStationOwnerAuthorityPermissionAsync(
            Guid userId, Guid stationId, string permissionCode,
            CancellationToken cancellationToken = default)
        {
            Interlocked.Increment(ref _ownerPermissionCalls);
            CheckedStationIds.Add(stationId);
            return Task.FromResult(IsConfigured && userId == allowedUserId &&
                stationId == allowedStationId &&
                permissionCode is "registrations.system.approve" or "stations.catalogue.review");
        }
    }

    private sealed class TestAuthenticationHandler(
        IOptionsMonitor<AuthenticationSchemeOptions> options,
        ILoggerFactory logger,
        UrlEncoder encoder)
        : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
    {
        public new const string Scheme = "MetraCapabilitiesTest";

        protected override Task<AuthenticateResult> HandleAuthenticateAsync()
        {
            if (!Guid.TryParse(Request.Headers["X-Test-User"], out var userId))
                return Task.FromResult(AuthenticateResult.Fail("Missing test user identifier."));

            var identity = new ClaimsIdentity([new Claim("sub", userId.ToString())], Scheme);
            return Task.FromResult(AuthenticateResult.Success(
                new AuthenticationTicket(new ClaimsPrincipal(identity), Scheme)));
        }
    }
}
