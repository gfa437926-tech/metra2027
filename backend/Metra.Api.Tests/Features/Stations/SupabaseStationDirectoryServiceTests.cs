using System.Net;
using System.Text;
using Metra.Api.Features.Stations;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Features.Stations;

public sealed class SupabaseStationDirectoryServiceTests
{
    private const string SupabaseUrl = "https://metra-test.supabase.co";
    private const string ServiceKey = "server-only-service-role-test-key";

    [Fact]
    public void IsConfigured_requires_https_and_a_non_empty_server_key()
    {
        Assert.True(CreateService(new StubHandler(_ => Ok("[]"))).IsConfigured);
        Assert.False(CreateService(new StubHandler(_ => Ok("[]")),
            url: "http://metra-test.supabase.co").IsConfigured);
        Assert.False(CreateService(new StubHandler(_ => Ok("[]")), key: " ").IsConfigured);
        Assert.False(CreateService(new StubHandler(_ => Ok("[]")),
            url: "not-a-url").IsConfigured);
    }

    [Fact]
    public async Task GetStations_sends_bounded_catalogue_query_with_server_credentials()
    {
        string? capturedUri = null;
        string? capturedAuthorization = null;
        string? capturedApiKey = null;
        var service = CreateService(new StubHandler(request =>
        {
            capturedUri = request.RequestUri!.ToString();
            capturedAuthorization = request.Headers.Authorization?.ToString();
            capturedApiKey = request.Headers.GetValues("apikey").Single();
            return Ok("[{\\"id\\":\\"station-1\\"}]");
        }));

        var result = await service.GetStationsAsync(100, 200, "automatic", CancellationToken.None);

        Assert.NotNull(result);
        Assert.Equal(1, result.Value.GetArrayLength());
        Assert.Equal(
            $"{SupabaseUrl}/rest/v1/station_catalogue?select=id,local_station_code,wmo_station_id,name_ar,name_en,station_type,operational_status,approval_status,is_demo,elevation_m,station_coordinates(latitude,longitude,coordinate_source,accuracy_m)&is_demo=eq.false&station_coordinates.valid_to=is.null&order=name_ar.asc&limit=100&offset=200&station_type=eq.automatic",
            capturedUri);
        Assert.Equal($"Bearer {ServiceKey}", capturedAuthorization);
        Assert.Equal(ServiceKey, capturedApiKey);
    }

    [Fact]
    public async Task Invalid_pagination_or_missing_configuration_never_calls_upstream()
    {
        var calls = 0;
        var handler = new StubHandler(_ =>
        {
            calls++;
            return Ok("[]");
        });
        var configured = CreateService(handler);
        var unconfigured = CreateService(handler, key: " ");

        Assert.Null(await configured.GetStationsAsync(0, 0, null, CancellationToken.None));
        Assert.Null(await configured.GetStationsAsync(501, 0, null, CancellationToken.None));
        Assert.Null(await configured.GetStationsAsync(10, -1, null, CancellationToken.None));
        Assert.Null(await unconfigured.GetStationsAsync(10, 0, null, CancellationToken.None));
        Assert.Equal(0, calls);
    }

    [Fact]
    public async Task Upstream_http_and_malformed_json_fail_closed()
    {
        var forbidden = CreateService(new StubHandler(_ =>
            new HttpResponseMessage(HttpStatusCode.Forbidden)));
        var malformed = CreateService(new StubHandler(_ =>
            new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("not-json", Encoding.UTF8, "application/json")
            }));

        Assert.Null(await forbidden.GetStationsAsync(10, 0, null, CancellationToken.None));
        Assert.Null(await malformed.GetStationsAsync(10, 0, null, CancellationToken.None));
    }

    [Fact]
    public async Task Network_failure_and_timeout_fail_closed()
    {
        var networkFailure = CreateService(new StubHandler(_ =>
            throw new HttpRequestException("simulated catalogue outage")));
        var timeout = CreateService(new StubHandler(_ =>
            throw new TaskCanceledException("simulated catalogue timeout")));

        Assert.Null(await networkFailure.GetStationsAsync(10, 0, null, CancellationToken.None));
        Assert.Null(await timeout.GetStationsAsync(10, 0, null, CancellationToken.None));
    }

    private static SupabaseStationDirectoryService CreateService(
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
        return new SupabaseStationDirectoryService(new TestHttpClientFactory(handler), configuration);
    }

    private static HttpResponseMessage Ok(string json) =>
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
