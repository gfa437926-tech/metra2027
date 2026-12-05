using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Metra.Api.Features.Observations;
using Metra.Api.Security;
using Metra.Api.Tests.Infrastructure;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

/// <summary>
/// HTTP authorization and request-flow tests for observation review decisions.
/// Persistence is replaced with a recording stub; atomic database behavior is
/// covered separately by SQL source contracts and still needs PostgreSQL runtime tests.
/// </summary>
public sealed class ObservationDecisionEndpointTests : IClassFixture<WebApplicationFactory<Program>>
{
    private static readonly Guid StationId = Guid.Parse("11111111-1111-4111-8111-111111111111");
    private static readonly Guid OtherStationId = Guid.Parse("22222222-2222-4222-8222-222222222222");
    private static readonly Guid ObservationId = Guid.Parse("33333333-3333-4333-8333-333333333333");
    private static readonly Guid UserId = Guid.Parse(TestAuthHandler.DefaultUserId);

    private readonly WebApplicationFactory<Program> _factory;

    public ObservationDecisionEndpointTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task Unauthenticated_decision_is_rejected()
    {
        using var client = _factory.CreateClient();
        using var response = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "approve" });

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Approval_requires_approve_permission_and_does_not_call_persistence_when_denied()
    {
        var authorization = new ConfigurableAuthorizationService();
        authorization.Allowed[(UserId, StationId, "observation.return_for_correction")] = true;
        var service = new RecordingDecisionService();
        using var client = CreateClient(authorization, service);

        using var response = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "approve" });

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.Empty(service.Calls);
    }

    [Fact]
    public async Task Return_requires_return_permission_and_a_nonblank_note()
    {
        var authorization = new ConfigurableAuthorizationService();
        authorization.Allowed[(UserId, StationId, "observation.return_for_correction")] = true;
        var service = new RecordingDecisionService();
        using var client = CreateClient(authorization, service);

        using var invalid = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "return_for_correction", note = " " });

        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        Assert.Empty(service.Calls);

        using var valid = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "return_for_correction", note = "يرجى استكمال البيانات" });

        Assert.Equal(HttpStatusCode.OK, valid.StatusCode);
        Assert.Single(service.Calls);
        Assert.Equal(UserId, service.Calls[0].UserId);
        Assert.Equal(StationId, service.Calls[0].StationId);
        Assert.Equal(ObservationId, service.Calls[0].ObservationId);
        Assert.Equal("return_for_correction", service.Calls[0].Request.Decision);
    }

    [Fact]
    public async Task Approval_forwards_route_identity_and_decision_specific_permission()
    {
        var authorization = new ConfigurableAuthorizationService();
        authorization.Allowed[(UserId, StationId, "observation.approve")] = true;
        var service = new RecordingDecisionService();
        using var client = CreateClient(authorization, service);

        using var response = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "approve" });

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Single(service.Calls);
        Assert.Equal(UserId, service.Calls[0].UserId);
        Assert.Equal(StationId, service.Calls[0].StationId);
        Assert.Equal(ObservationId, service.Calls[0].ObservationId);
        Assert.Equal("approve", service.Calls[0].Request.Decision);
    }

    [Fact]
    public async Task Permission_for_another_station_does_not_authorize_decision()
    {
        var authorization = new ConfigurableAuthorizationService();
        authorization.Allowed[(UserId, OtherStationId, "observation.approve")] = true;
        var service = new RecordingDecisionService();
        using var client = CreateClient(authorization, service);

        using var response = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "approve" });

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.Empty(service.Calls);
    }

    [Fact]
    public async Task Persistence_conflict_is_returned_as_http_conflict()
    {
        var authorization = new ConfigurableAuthorizationService();
        authorization.Allowed[(UserId, StationId, "observation.approve")] = true;
        var service = new RecordingDecisionService
        {
            NextOutcome = new ObservationDecisionOutcome(
                true, false, HttpStatusCode.Conflict, null)
        };
        using var client = CreateClient(authorization, service);

        using var response = await client.PostAsJsonAsync(
            DecisionPath(), new { decision = "approve" });

        Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
    }

    private string DecisionPath() =>
        $"/api/v1/stations/{StationId}/observations/{ObservationId}/decision";

    private HttpClient CreateClient(
        ConfigurableAuthorizationService authorization,
        RecordingDecisionService service)
    {
        var factory = _factory.WithWebHostBuilder(builder =>
        {
            builder.ConfigureTestServices(services =>
            {
                services.AddAuthentication(options =>
                {
                    options.DefaultAuthenticateScheme = TestAuthHandler.SchemeName;
                    options.DefaultChallengeScheme = TestAuthHandler.SchemeName;
                }).AddScheme<AuthenticationSchemeOptions, TestAuthHandler>(
                    TestAuthHandler.SchemeName, _ => { });

                services.RemoveAll<IStationAuthorizationService>();
                services.AddSingleton<IStationAuthorizationService>(authorization);

                services.RemoveAll<IObservationDecisionService>();
                services.AddSingleton<IObservationDecisionService>(service);
            });
        });

        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Authorization =
            new AuthenticationHeaderValue("Bearer", "test-token");
        return client;
    }

    private sealed class ConfigurableAuthorizationService : IStationAuthorizationService
    {
        public Dictionary<(Guid UserId, Guid StationId, string Permission), bool> Allowed { get; } = new();

        public bool IsConfigured => true;

        public Task<bool> HasStationPermissionAsync(
            Guid userId, Guid stationId, string permissionCode, CancellationToken cancellationToken = default) =>
            Task.FromResult(Allowed.TryGetValue((userId, stationId, permissionCode), out var ok) && ok);

        public Task<bool> HasStationOwnerAuthorityPermissionAsync(
            Guid userId, Guid stationId, string permissionCode, CancellationToken cancellationToken = default) =>
            HasStationPermissionAsync(userId, stationId, permissionCode, cancellationToken);

        public Task<bool> HasAuthorityPermissionAsync(
            Guid userId, Guid authorityId, string permissionCode, CancellationToken cancellationToken = default) =>
            Task.FromResult(false);
    }

    private sealed class RecordingDecisionService : IObservationDecisionService
    {
        public List<(Guid UserId, Guid StationId, Guid ObservationId, ObservationDecisionRequest Request)> Calls { get; } = new();

        public ObservationDecisionOutcome NextOutcome { get; set; } =
            new(true, true, HttpStatusCode.OK,
                JsonDocument.Parse("{\"id\":\"33333333-3333-4333-8333-333333333333\",\"status\":\"approved\",\"replayed\":false}")
                    .RootElement.Clone());

        public bool IsConfigured => true;

        public Task<ObservationDecisionOutcome> DecideAsync(
            Guid userId,
            Guid stationId,
            Guid observationId,
            ObservationDecisionRequest request,
            CancellationToken cancellationToken)
        {
            Calls.Add((userId, stationId, observationId, request));
            return Task.FromResult(NextOutcome);
        }
    }
}
