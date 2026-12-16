using System.Net;
using System.Security.Claims;
using System.Text.Encodings.Web;
using System.Text.Json;
using Metra.Api.Features.Users;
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

public sealed class AuthorityAccessCapabilitiesEndpointTests
{
    [Fact]
    public async Task Capabilities_are_computed_for_the_requested_authority_and_current_actor()
    {
        var userId = Guid.NewGuid();
        var authorityId = Guid.NewGuid();
        var service = new FakeAuthorityAccessService();

        await using var factory = CreateFactory(service);
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-User", userId.ToString());

        using var response = await client.GetAsync($"/api/v1/authorities/{authorityId}/capabilities");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"authority.access.review\":true", body);
        Assert.Contains("\"authority.access.revoke\":false", body);
        Assert.Contains(authorityId.ToString(), body);
        Assert.Equal(2, service.Calls.Count);
        Assert.All(service.Calls, call =>
        {
            Assert.Equal("metra_user_has_authority_permission", call.RpcName);
            Assert.Equal(userId, call.Payload.GetProperty("p_user_id").GetGuid());
            Assert.Equal(authorityId, call.Payload.GetProperty("p_authority_id").GetGuid());
        });
        Assert.Contains(service.Calls, call =>
            call.Payload.GetProperty("p_permission_code").GetString() == "authority.access.review");
        Assert.Contains(service.Calls, call =>
            call.Payload.GetProperty("p_permission_code").GetString() == "authority.access.revoke");
    }

    [Fact]
    public async Task Capability_lookup_fails_closed_when_authority_rpc_is_unavailable()
    {
        var service = new FakeAuthorityAccessService { Fail = true };
        await using var factory = CreateFactory(service);
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-User", Guid.NewGuid().ToString());

        using var response = await client.GetAsync($"/api/v1/authorities/{Guid.NewGuid()}/capabilities");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    private static WebApplicationFactory<Program> CreateFactory(FakeAuthorityAccessService service) =>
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
                services.RemoveAll<IAuthorityAccessService>();
                services.AddSingleton<IAuthorityAccessService>(service);
            });
        });

    private sealed class FakeAuthorityAccessService : IAuthorityAccessService
    {
        public bool IsConfigured { get; set; } = true;
        public bool Fail { get; set; }
        public List<(string RpcName, JsonElement Payload)> Calls { get; } = [];

        public Task<AuthorityAccessRpcOutcome> CallAsync(
            string rpcName, object payload, CancellationToken cancellationToken)
        {
            var json = JsonSerializer.SerializeToElement(payload);
            Calls.Add((rpcName, json));
            if (Fail)
                return Task.FromResult(new AuthorityAccessRpcOutcome(
                    true, false, HttpStatusCode.ServiceUnavailable, null));

            var permission = json.GetProperty("p_permission_code").GetString();
            var allowed = permission == "authority.access.review";
            using var document = JsonDocument.Parse(allowed ? "true" : "false");
            return Task.FromResult(new AuthorityAccessRpcOutcome(
                true, true, HttpStatusCode.OK, document.RootElement.Clone()));
        }
    }

    private sealed class TestAuthenticationHandler(
        IOptionsMonitor<AuthenticationSchemeOptions> options,
        ILoggerFactory logger,
        UrlEncoder encoder)
        : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
    {
        public const string Scheme = "AuthorityCapabilitiesTest";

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
