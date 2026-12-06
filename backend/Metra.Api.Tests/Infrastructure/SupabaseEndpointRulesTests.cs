using Metra.Api.Infrastructure;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public class SupabaseEndpointRulesTests
{
    [Theory]
    [InlineData("https://example.supabase.co")]
    [InlineData("https://127.0.0.1:54321")]
    [InlineData("http://127.0.0.1:54321")]
    [InlineData("http://localhost:54321")]
    public void Allows_https_and_loopback_http(string url)
    {
        Assert.True(SupabaseEndpointRules.IsAllowedBaseUrl(url));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("not-a-url")]
    [InlineData("http://example.supabase.co")]
    [InlineData("http://192.168.1.10:54321")]
    [InlineData("ftp://127.0.0.1:54321")]
    public void Rejects_missing_remote_http_and_non_http_schemes(string? url)
    {
        Assert.False(SupabaseEndpointRules.IsAllowedBaseUrl(url));
    }
}
