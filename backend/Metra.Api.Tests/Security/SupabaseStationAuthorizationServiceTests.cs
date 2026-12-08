using System.Net;
using Metra.Api.Security;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Security;

public sealed class SupabaseStationAuthorizationServiceTests
{
    [Fact]
    public async Task Missing_server_key_disables_authorization()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = "https://example.supabase.co"
            })
            .Build();
        var service = new SupabaseStationAuthorizationService(
            new StubHttpClientFactory(new StubHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("true")
            })),
            configuration);

        Assert.False(service.IsConfigured);
        Assert.False(await service.HasStationPermissionAsync(Guid.NewGuid(), Guid.NewGuid(), "observation.create"));
    }

    [Theory]
    [InlineData(HttpStatusCode.Forbidden, "false")]
    [InlineData(HttpStatusCode.InternalServerError, "false")]
    [InlineData(HttpStatusCode.OK, "not-json")]
    public async Task Authorization_fails_closed_for_errors_and_malformed_rpc_responses(
        HttpStatusCode statusCode,
        string body)
    {
        var service = CreateService(_ => new HttpResponseMessage(statusCode)
        {
            Content = new StringContent(body)
        });

        Assert.True(service.IsConfigured);
        Assert.False(await service.HasStationPermissionAsync(Guid.NewGuid(), Guid.NewGuid(), "observation.create"));
    }

    [Fact]
    public async Task Explicit_true_from_permission_rpc_is_accepted()
    {
        var service = CreateService(_ => new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent("true", System.Text.Encoding.UTF8, "application/json")
        });

        Assert.True(await service.HasStationPermissionAsync(Guid.NewGuid(), Guid.NewGuid(), "observation.create"));
    }

    [Fact]
    public async Task Authority_permission_uses_the_station_owner_authority_rpc()
    {
        var service = CreateService(request =>
        {
            Assert.Equal(
                "/rest/v1/rpc/metra_user_has_station_owner_authority_permission",
                request.RequestUri!.AbsolutePath);
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("true", System.Text.Encoding.UTF8, "application/json")
            };
        });

        Assert.True(await service.HasStationOwnerAuthorityPermissionAsync(
            Guid.NewGuid(), Guid.NewGuid(), "stations.catalogue.review"));
    }

    [Fact]
    public async Task Authority_permission_fails_closed_for_empty_identity_or_station()
    {
        var service = CreateService(_ => throw new InvalidOperationException("RPC must not be called"));

        Assert.False(await service.HasStationOwnerAuthorityPermissionAsync(
            Guid.Empty, Guid.NewGuid(), "stations.catalogue.review"));
        Assert.False(await service.HasStationOwnerAuthorityPermissionAsync(
            Guid.NewGuid(), Guid.Empty, "stations.catalogue.review"));
    }

    [Fact]
    public async Task Network_failure_and_upstream_timeout_fail_closed()
    {
        var network = CreateService(_ => throw new HttpRequestException("simulated outage"));
        Assert.False(await network.HasStationPermissionAsync(
            Guid.NewGuid(), Guid.NewGuid(), "observation.create"));

        var timeout = CreateService(_ => throw new TaskCanceledException("simulated timeout"));
        Assert.False(await timeout.HasStationPermissionAsync(
            Guid.NewGuid(), Guid.NewGuid(), "observation.create"));
    }

    [Theory]
    [InlineData(true, false, "observation.create")]
    [InlineData(false, true, "observation.create")]
    [InlineData(false, false, " ")]
    public async Task Invalid_identity_or_permission_does_not_call_rpc(
        bool emptyUser, bool emptyStation, string permission)
    {
        var calls = 0;
        var service = CreateService(_ =>
        {
            calls++;
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("true", System.Text.Encoding.UTF8, "application/json")
            };
        });

        var allowed = await service.HasStationPermissionAsync(
            emptyUser ? Guid.Empty : Guid.NewGuid(),
            emptyStation ? Guid.Empty : Guid.NewGuid(),
            permission);

        Assert.False(allowed);
        Assert.Equal(0, calls);
    }

    [Fact]
    public async Task Permission_rpc_receives_the_exact_user_station_and_permission()
    {
        var userId = Guid.Parse("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
        var stationId = Guid.Parse("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
        var service = CreateService(request =>
        {
            Assert.Equal("Bearer", request.Headers.Authorization?.Scheme);
            Assert.Equal("server-only-test-key", request.Headers.Authorization?.Parameter);
            Assert.Equal("server-only-test-key", request.Headers.GetValues("apikey").Single());
            using var body = System.Text.Json.JsonDocument.Parse(
                request.Content!.ReadAsStringAsync().GetAwaiter().GetResult());
            Assert.Equal(userId, body.RootElement.GetProperty("p_user_id").GetGuid());
            Assert.Equal(stationId, body.RootElement.GetProperty("p_station_id").GetGuid());
            Assert.Equal("observation.approve",
                body.RootElement.GetProperty("p_permission_code").GetString());
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("true", System.Text.Encoding.UTF8, "application/json")
            };
        });

        Assert.True(await service.HasStationPermissionAsync(
            userId, stationId, "observation.approve"));
    }

    [Fact]
    public async Task Caller_cancellation_is_not_converted_to_a_permission_denial()
    {
        var service = CreateService(_ => throw new TaskCanceledException("caller cancelled"));
        using var cancellation = new CancellationTokenSource();
        cancellation.Cancel();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            service.HasStationPermissionAsync(
                Guid.NewGuid(), Guid.NewGuid(), "observation.create", cancellation.Token));
    }

    private static SupabaseStationAuthorizationService CreateService(
        Func<HttpRequestMessage, HttpResponseMessage> responseFactory)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = "https://example.supabase.co",
                ["Supabase:ServiceRoleKey"] = "server-only-test-key"
            })
            .Build();

        return new SupabaseStationAuthorizationService(
            new StubHttpClientFactory(new StubHandler(responseFactory)),
            configuration);
    }

    private sealed class StubHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
    }

    private sealed class StubHandler(
        Func<HttpRequestMessage, HttpResponseMessage> responseFactory) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken)
            => Task.FromResult(responseFactory(request));
    }
}
