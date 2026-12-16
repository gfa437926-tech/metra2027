using System.Security.Cryptography;
using System.Text;

namespace Metra.Api.Infrastructure;

/// <summary>Server-only settings for locally issued METRA access tokens.</summary>
public sealed class LocalJwtValidationOptions
{
    public const string Issuer = "metra-local";
    public const string DefaultAudience = "metra-api";
    private const int MinimumSigningKeyBytes = 32;

    private LocalJwtValidationOptions(byte[] signingKey, string audience, bool configured)
    {
        SigningKey = signingKey;
        Audience = audience;
        IsConfigured = configured;
    }

    public byte[] SigningKey { get; }
    public string Audience { get; }
    public bool IsConfigured { get; }

    public static LocalJwtValidationOptions Create(IConfiguration configuration)
    {
        ArgumentNullException.ThrowIfNull(configuration);
        var secret = configuration["Authentication:SigningKey"]
            ?? configuration["METRA_AUTH_SIGNING_KEY"];
        var audience = configuration["Authentication:Audience"];
        if (string.IsNullOrWhiteSpace(audience))
            audience = DefaultAudience;

        if (string.IsNullOrWhiteSpace(secret))
            return new(RandomNumberGenerator.GetBytes(MinimumSigningKeyBytes), audience, false);

        var bytes = Encoding.UTF8.GetBytes(secret);
        if (bytes.Length < MinimumSigningKeyBytes)
            return new(RandomNumberGenerator.GetBytes(MinimumSigningKeyBytes), audience, false);

        return new(bytes, audience, true);
    }
}
