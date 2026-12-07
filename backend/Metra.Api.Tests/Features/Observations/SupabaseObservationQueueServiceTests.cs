using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using Metra.Api.Features.Observations;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class SupabaseObservationQueueServiceTests
{
    private static readonly Guid StationId =
        Guid.Parse("11111111-1111-4111-8111-111111111111");

    [Fact]
    public async Task Reads_only_submitted_rows_for_requested_station_with_bounded_limit()
    {
        string? pathAndQuery = null;
        string? apiKey = null;
        string? authorization = null;
        var service = CreateService(request =>
        {
            pathAndQuery = request.RequestUri!.PathAndQuery;
            apiKey = request.Headers.GetValues("apikey").Single();
            authorization = request.Headers.Authorization!.ToString();
            return JsonResponse(HttpStatusCode.OK, "[]");
        });

        var result = await service.GetSubmittedAsync(StationId, 25, CancellationToken.None);

        Assert.NotNull(result);
        Assert.Equal(JsonValueKind.Array, result!.Value.ValueKind);
        Assert.Contains("/rest/v1/metra_observations?", pathAndQuery);
        Assert.Contains($"station_id=eq.{StationId:D}", pathAndQuery);
        Assert.Contains("status=eq.submitted", pathAndQuery);
        Assert.Contains("limit=25", pathAndQuery);
        Assert.Equal("server-test-key", apiKey);
        Assert.Equal("Bearer server-test-key", authorization);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("null")]
    [InlineData("true")]
    [InlineData("\"not-an-array\"")]
    [InlineData("not-json")]
    public async Task Non_array_or_malformed_success_body_is_unavailable(string body)
    {
        var service = CreateService(_ => JsonResponse(HttpStatusCode.OK, body));

        var result = await service.GetSubmittedAsync(StationId, 10, CancellationToken.None);

        Assert.Null(result);
    }

    [Fact]
    public async Task Invalid_identity_or_limit_does_not_call_database()
    {
        var service = CreateService(_ =>
            throw new InvalidOperationException("Invalid queue request must not reach the database."));

        Assert.Null(await service.GetSubmittedAsync(Guid.Empty, 10, CancellationToken.None));
        Assert.Null(await service.GetSubmittedAsync(StationId, 0, CancellationToken.None));
        Assert.Null(await service.GetSubmittedAsync(StationId, 101, CancellationToken.None));
    }

    [Fact]
    public async Task Upstream_http_failure_is_unavailable()
    {
        var service = CreateService(_ => new HttpResponseMessage(HttpStatusCode.Forbidden));

        var result = await service.GetSubmittedAsync(StationId, 10, CancellationToken.None);

        Assert.Null(result);
    }

    [Fact]
    public async Task Upstream_timeout_is_unavailable()
    {
        var service = CreateService(_ => throw new TaskCanceledException("upstream timeout"));

        var result = await service.GetSubmittedAsync(StationId, 10, CancellationToken.None);

        Assert.Null(result);
    }

    [Fact]
    public async Task Caller_cancellation_is_not_swallowed()
    {
        var service = CreateService(_ => throw new TaskCanceledException("caller canceled"));
        using var cancellation = new CancellationTokenSource();
        cancellation.Cancel();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            service.GetSubmittedAsync(StationId, 10, cancellation.Token));
    }

    private static SupabaseObservationQueueService CreateService(
        Func<HttpRequestMessage, HttpResponseMessage> responseFactory)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = "https://example.supabase.co",
                ["Supabase:ServiceRoleKey"] = "server-test-key"
            })
            .Build();

        return new SupabaseObservationQueueService(
            new StubHttpClientFactory(new StubHandler(responseFactory)), configuration);
    }

    private static HttpResponseMessage JsonResponse(HttpStatusCode status, string json) =>
        new(status) { Content = new StringContent(json, Encoding.UTF8, "application/json") };

    private sealed class StubHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
    }

    private sealed class StubHandler(Func<HttpRequestMessage, HttpResponseMessage> responseFactory)
        : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(responseFactory(request));
    }
}
