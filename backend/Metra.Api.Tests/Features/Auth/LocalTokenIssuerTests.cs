using System.IdentityModel.Tokens.Jwt;
using Metra.Api.Features.Auth;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Features.Auth;

public sealed class LocalTokenIssuerTests
{
    private const string SigningKey = "metra-local-test-signing-key-at-least-32-bytes";
    private const string Password = "local-test-password-with-strong-length";
    private const string UserId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";

    private static LocalTokenIssuer CreateIssuer(
        string? signingKey = SigningKey,
        string? password = Password,
        string? userId = UserId)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:Local:SigningKey"] = signingKey,
                ["Authentication:Local:BootstrapPassword"] = password,
                ["Authentication:Local:BootstrapUserId"] = userId,
                ["Authentication:Local:Issuer"] = "metra-local-test",
                ["Authentication:Local:Audience"] = "metra-mobile-test"
            })
            .Build();
        return new LocalTokenIssuer(configuration);
    }

    [Fact]
    public void Issues_short_lived_token_for_the_configured_bootstrap_identity()
    {
        var issuer = CreateIssuer();

        Assert.True(issuer.IsConfigured);
        Assert.Equal(Guid.Parse(UserId), issuer.BootstrapUserId);
        var response = issuer.TryIssue(Password);

        Assert.NotNull(response);
        Assert.Equal("Bearer", response.TokenType);
        Assert.Equal(1800, response.ExpiresIn);

        var token = new JwtSecurityTokenHandler().ReadJwtToken(response.AccessToken);
        Assert.Equal("metra-local-test", token.Issuer);
        Assert.Contains("metra-mobile-test", token.Audiences);
        Assert.Equal(UserId, token.Subject);
        Assert.True(token.ValidTo <= DateTime.UtcNow.AddMinutes(31));
        Assert.True(token.ValidTo > DateTime.UtcNow.AddMinutes(29));
    }

    [Fact]
    public void Rejects_wrong_password()
    {
        var issuer = CreateIssuer();

        Assert.Null(issuer.TryIssue("incorrect-password"));
    }

    [Fact]
    public void Rejects_bootstrap_passwords_longer_than_256_characters()
    {
        Assert.False(CreateIssuer(password: new string('x', 257)).IsConfigured);
    }

    [Fact]
    public void Rejects_supplied_passwords_longer_than_256_characters()
    {
        var issuer = CreateIssuer();
        Assert.Null(issuer.TryIssue(new string('x', 257)));
    }

    [Fact]
    public void Exposes_only_presence_flags_for_each_local_authentication_component()
    {
        var missingBootstrapId = CreateIssuer(userId: null);

        Assert.True(missingBootstrapId.HasSigningKey);
        Assert.True(missingBootstrapId.HasBootstrapPassword);
        Assert.False(missingBootstrapId.HasBootstrapUserId);
        Assert.True(missingBootstrapId.HasValidIssuerAndAudience);
        Assert.False(missingBootstrapId.IsConfigured);
        Assert.Null(missingBootstrapId.BootstrapUserId);

        var missingSigningKey = CreateIssuer(signingKey: null);
        Assert.False(missingSigningKey.HasSigningKey);
        Assert.True(missingSigningKey.HasBootstrapPassword);
        Assert.True(missingSigningKey.HasBootstrapUserId);
        Assert.False(missingSigningKey.IsConfigured);
        Assert.Equal(Guid.Parse(UserId), missingSigningKey.BootstrapUserId);
    }

    [Theory]
    [InlineData("short", Password, UserId)]
    [InlineData(SigningKey, "short", UserId)]
    [InlineData(SigningKey, Password, "not-a-guid")]
    public void Fails_closed_when_required_local_credentials_are_invalid(
        string signingKey, string password, string userId)
    {
        var issuer = CreateIssuer(signingKey, password, userId);
        Assert.False(issuer.IsConfigured);
        Assert.Null(issuer.BootstrapUserId);
    }
}
