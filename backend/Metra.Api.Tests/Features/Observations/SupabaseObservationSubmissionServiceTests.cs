using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using Metra.Api.Features.Observations;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Http;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class SupabaseObservationSubmissionServiceTests
{
    private const string SupabaseUrl = "https://metra-test.supabase.co";
    private const string ServiceKey = "server-only-service-role-test-key";

    private static SupabaseObservationSubmissionService CreateService(
        HttpMessageHandler handler,
        string? url = SupabaseUrl,
        string? key = ServiceKey)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = url,
                ["Supabase:ServiceRoleKey"] = key
            })
            .Build();
        return new SupabaseObservationSubmissionService(
            new TestHttpClientFactory(handler), configuration);
    }

    private static ObservationSubmissionRequest ValidRequest()
    {
        using var payload = JsonDocument.Parse("{\"temperature\":24}");
        return new ObservationSubmissionRequest(
            "hourly-station-001", "hourly",
            DateTimeOffset.Parse("2026-12-01T10:00:00Z"),
            payload.RootElement.Clone(), true);
    }

    [Fact]
    public void IsConfigured_requires_https_and_a_non_empty_server_key()
    {
        Assert.True(CreateService(new StubHandler(_ => Ok()), url: SupabaseUrl, key: ServiceKey).IsConfigured);
        Assert.False(CreateService(new StubHandler(_ => Ok()), url: "http://metra-test.supabase.co", key: ServiceKey).IsConfigured);
        Assert.False(CreateService(new StubHandler(_ => Ok()), url: SupabaseUrl, key: " ").IsConfigured);
        Assert.False(CreateService(new StubHandler(_ => Ok()), url: "not-a-url", key: ServiceKey).IsConfigured);
    }

    [Fact]
    public async Task Submit_sends_user_station_and_payload_to_the_server_rpc()
    {
        string? capturedUri = null;
        string? capturedAuthorizationScheme = null;
        string? capturedAuthorizationParameter = null;
        string? capturedApiKey = null;
        string? capturedBody = null;
        var service = CreateService(new StubHandler(request =>
        {
            capturedUri = request.RequestUri!.ToString();
            capturedAuthorizationScheme = request.Headers.Authorization?.Scheme;
            capturedAuthorizationParameter = request.Headers.Authorization?.Parameter;
            capturedApiKey = request.Headers.GetValues("apikey").Single();
            capturedBody = request.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
            return Ok("{\"accepted\":true}");
        }));

        var userId = Guid.Parse("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
        var stationId = Guid.Parse("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
        var result = await service.SubmitAsync(userId, stationId, ValidRequest(), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.True(result.Succeeded);
        Assert.Equal(HttpStatusCode.OK, result.StatusCode);
        Assert.Equal(
            $"{SupabaseUrl}/rest/v1/rpc/metra_submit_observation",
            capturedUri);
        Assert.Equal("Bearer", capturedAuthorizationScheme);
        Assert.Equal(ServiceKey, capturedAuthorizationParameter);
        Assert.Equal(ServiceKey, capturedApiKey);

        using var body = JsonDocument.Parse(capturedBody!);
        Assert.Equal(userId, body.RootElement.GetProperty("p_user_id").GetGuid());
        Assert.Equal(stationId, body.RootElement.GetProperty("p_station_id").GetGuid());
        Assert.Equal("hourly-station-001", body.RootElement.GetProperty("p_idempotency_key").GetString());
        Assert.True(body.RootElement.GetProperty("p_submit").GetBoolean());
    }

    [Fact]
    public async Task Forbidden_database_response_is_returned_as_a_failed_outcome()
    {
        var service = CreateService(new StubHandler(_ =>
            new HttpResponseMessage(HttpStatusCode.Forbidden)
            {
                Content = new StringContent("permission denied")
            }));

        var result = await service.SubmitAsync(
            Guid.NewGuid(), Guid.NewGuid(), ValidRequest(), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.Forbidden, result.StatusCode);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task Malformed_success_body_fails_closed_as_service_unavailable()
    {
        var service = CreateService(new StubHandler(_ =>
            new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("not-json", Encoding.UTF8, "application/json")
            }));

        var result = await service.SubmitAsync(
            Guid.NewGuid(), Guid.NewGuid(), ValidRequest(), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, result.StatusCode);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task Network_failure_fails_closed_as_service_unavailable()
    {
        var service = CreateService(new StubHandler(_ =>
            throw new HttpRequestException("simulated upstream outage")));

        var result = await service.SubmitAsync(
            Guid.NewGuid(), Guid.NewGuid(), ValidRequest(), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, result.StatusCode);
        Assert.Null(result.Data);
    }


    [Fact]
    public async Task Decision_service_posts_to_the_decision_rpc_with_server_credentials()
    {
        string? capturedUri = null;
        string? capturedBody = null;
        string? capturedAuthorization = null;
        var service = new SupabaseObservationDecisionService(
            new TestHttpClientFactory(new StubHandler(request =>
            {
                capturedUri = request.RequestUri!.ToString();
                capturedBody = request.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
                capturedAuthorization = request.Headers.Authorization?.ToString();
                return Ok("{\"decision\":\"approved\"}");
            })),
            new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = SupabaseUrl,
                ["Supabase:ServiceRoleKey"] = ServiceKey
            }).Build());

        var userId = Guid.Parse("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
        var stationId = Guid.Parse("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
        var observationId = Guid.Parse("cccccccc-cccc-4ccc-8ccc-cccccccccccc");
        var result = await service.DecideAsync(
            userId, stationId, observationId,
            new ObservationDecisionRequest("approve", "verified"),
            CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.True(result.Succeeded);
        Assert.Equal(HttpStatusCode.OK, result.StatusCode);
        Assert.Equal($"{SupabaseUrl}/rest/v1/rpc/metra_decide_observation", capturedUri);
        Assert.Equal($"Bearer {ServiceKey}", capturedAuthorization);
        using var body = JsonDocument.Parse(capturedBody!);
        Assert.Equal(userId, body.RootElement.GetProperty("p_user_id").GetGuid());
        Assert.Equal(stationId, body.RootElement.GetProperty("p_station_id").GetGuid());
        Assert.Equal(observationId, body.RootElement.GetProperty("p_observation_id").GetGuid());
        Assert.Equal("approve", body.RootElement.GetProperty("p_decision").GetString());
        Assert.Equal("verified", body.RootElement.GetProperty("p_note").GetString());
    }

    [Fact]
    public async Task Decision_service_does_not_report_success_for_malformed_or_failed_upstream_responses()
    {
        var malformed = new SupabaseObservationDecisionService(
            new TestHttpClientFactory(new StubHandler(_ =>
                new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("not-json", Encoding.UTF8, "application/json")
                })),
            new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = SupabaseUrl,
                ["Supabase:ServiceRoleKey"] = ServiceKey
            }).Build());

        var malformedResult = await malformed.DecideAsync(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(),
            new ObservationDecisionRequest("approve", null), CancellationToken.None);
        Assert.False(malformedResult.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, malformedResult.StatusCode);

        var forbidden = new SupabaseObservationDecisionService(
            new TestHttpClientFactory(new StubHandler(_ =>
                new HttpResponseMessage(HttpStatusCode.Forbidden))),
            new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = SupabaseUrl,
                ["Supabase:ServiceRoleKey"] = ServiceKey
            }).Build());

        var forbiddenResult = await forbidden.DecideAsync(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(),
            new ObservationDecisionRequest("approve", null), CancellationToken.None);
        Assert.False(forbiddenResult.Succeeded);
        Assert.Equal(HttpStatusCode.Forbidden, forbiddenResult.StatusCode);
    }


    [Fact]
    public async Task Decision_service_network_failure_fails_closed_as_service_unavailable()
    {
        var service = new SupabaseObservationDecisionService(
            new TestHttpClientFactory(new StubHandler(_ =>
                throw new HttpRequestException("simulated decision upstream outage"))),
            new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = SupabaseUrl,
                ["Supabase:ServiceRoleKey"] = ServiceKey
            }).Build());

        var result = await service.DecideAsync(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(),
            new ObservationDecisionRequest("approve", null), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, result.StatusCode);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task Decision_service_without_server_configuration_does_not_call_upstream()
    {
        var upstreamCalls = 0;
        var service = new SupabaseObservationDecisionService(
            new TestHttpClientFactory(new StubHandler(_ =>
            {
                upstreamCalls++;
                return Ok();
            })),
            new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = SupabaseUrl,
                ["Supabase:ServiceRoleKey"] = " "
            }).Build());

        var result = await service.DecideAsync(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(),
            new ObservationDecisionRequest("approve", null), CancellationToken.None);

        Assert.False(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(0, upstreamCalls);
    }


    [Fact]
    public async Task Submit_timeout_fails_closed_as_service_unavailable()
    {
        var service = CreateService(new StubHandler(_ =>
            throw new TaskCanceledException("simulated upstream timeout")));

        var result = await service.SubmitAsync(
            Guid.NewGuid(), Guid.NewGuid(), ValidRequest(), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, result.StatusCode);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task Submit_without_server_configuration_does_not_call_upstream()
    {
        var upstreamCalls = 0;
        var service = CreateService(new StubHandler(_ =>
        {
            upstreamCalls++;
            return Ok();
        }), key: " ");

        var result = await service.SubmitAsync(
            Guid.NewGuid(), Guid.NewGuid(), ValidRequest(), CancellationToken.None);

        Assert.False(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Null(result.StatusCode);
        Assert.Equal(0, upstreamCalls);
    }

    [Fact]
    public async Task Decision_service_timeout_fails_closed_as_service_unavailable()
    {
        var service = new SupabaseObservationDecisionService(
            new TestHttpClientFactory(new StubHandler(_ =>
                throw new TaskCanceledException("simulated decision timeout"))),
            new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = SupabaseUrl,
                ["Supabase:ServiceRoleKey"] = ServiceKey
            }).Build());

        var result = await service.DecideAsync(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(),
            new ObservationDecisionRequest("approve", null), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, result.StatusCode);
        Assert.Null(result.Data);
    }

    private static HttpResponseMessage Ok(string json = "{\"accepted\":true}") =>
        new(HttpStatusCode.OK)
        {
            Content = new StringContent(json, Encoding.UTF8, "application/json")
        };

    private sealed class StubHandler(
        Func<HttpRequestMessage, HttpResponseMessage> send) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken) =>
            Task.FromResult(send(request));
    }

    private sealed class TestHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
    }
}
