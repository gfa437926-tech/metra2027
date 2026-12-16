using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalJwtValidationOptionsTests
{
    [Fact]
    public void Missing_signing_secret_is_not_configured_and_uses_unpredictable_key()
    {
        var options = LocalJwtValidationOptions.Create(new ConfigurationBuilder().Build());

        Assert.False(options.IsConfigured);
        Assert.Equal(LocalJwtValidationOptions.DefaultAudience, options.Audience);
        Assert.Equal(32, options.SigningKey.Length);
    }

    [Fact]
    public void Rejects_short_signing_secret()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:SigningKey"] = "too-short"
            }).Build();

        var options = LocalJwtValidationOptions.Create(configuration);

        Assert.False(options.IsConfigured);
    }

    [Fact]
    public void Accepts_a_32_byte_or_longer_signing_secret()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:SigningKey"] = new string('K', 48),
                ["Authentication:Audience"] = "metra-api"
            }).Build();

        var options = LocalJwtValidationOptions.Create(configuration);

        Assert.True(options.IsConfigured);
        Assert.Equal("metra-api", options.Audience);
        Assert.Equal(48, options.SigningKey.Length);
    }
}
