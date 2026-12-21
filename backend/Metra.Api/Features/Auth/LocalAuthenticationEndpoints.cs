using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.IdentityModel.Tokens;
using Metra.Api.Infrastructure;

namespace Metra.Api.Features.Auth;

public sealed record LocalTokenRequest(string? Password);
public sealed record LocalTokenResponse(string AccessToken, string TokenType, int ExpiresIn);

public interface ILocalTokenIssuer
{
    bool IsConfigured { get; }
    bool HasSigningKey { get; }
    bool HasBootstrapPassword { get; }
    bool HasBootstrapUserId { get; }
    bool HasValidIssuerAndAudience { get; }
    Guid? BootstrapUserId { get; }
    LocalTokenResponse? TryIssue(string? password);
}

/// <summary>
/// Issues short-lived local-development tokens for one explicitly configured
/// bootstrap identity. It does not create accounts or grant METRA permissions.
/// </summary>
public sealed class LocalTokenIssuer : ILocalTokenIssuer
{
    private static readonly TimeSpan TokenLifetime = TimeSpan.FromMinutes(30);
    private readonly byte[]? _signingKey;
    private readonly byte[]? _passwordDigest;
    private readonly string? _userId;
    private readonly string _issuer;
    private readonly string _audience;

    public LocalTokenIssuer(IConfiguration configuration)
    {
        var signingKey = configuration["Authentication:Local:SigningKey"];
        var password = configuration["Authentication:Local:BootstrapPassword"];
        var userId = configuration["Authentication:Local:BootstrapUserId"];

        _issuer = configuration["Authentication:Local:Issuer"] ?? "metra-local";
        _audience = configuration["Authentication:Local:Audience"] ?? "metra-mobile-local";

        if (!string.IsNullOrEmpty(signingKey) &&
            Encoding.UTF8.GetByteCount(signingKey) >= 32)
            _signingKey = Encoding.UTF8.GetBytes(signingKey);

        if (!string.IsNullOrEmpty(password) && password.Length is >= 16 and <= 256)
            _passwordDigest = SHA256.HashData(Encoding.UTF8.GetBytes(password));

        if (Guid.TryParse(userId, out var parsedUserId) && parsedUserId != Guid.Empty)
            _userId = parsedUserId.ToString("D");
    }

    // These flags expose configuration presence only; no secret or raw identity value
    // is returned by the setup diagnostics endpoint.
    public bool HasSigningKey => _signingKey is { Length: >= 32 };
    public bool HasBootstrapPassword => _passwordDigest is { Length: 32 };
    public bool HasBootstrapUserId => _userId is not null;
    public bool HasValidIssuerAndAudience =>
        !string.IsNullOrWhiteSpace(_issuer) &&
        !string.IsNullOrWhiteSpace(_audience);

    public Guid? BootstrapUserId =>
        Guid.TryParse(_userId, out var userId) && userId != Guid.Empty ? userId : null;

    public bool IsConfigured =>
        HasSigningKey &&
        HasBootstrapPassword &&
        HasBootstrapUserId &&
        HasValidIssuerAndAudience;

    public LocalTokenResponse? TryIssue(string? password)
    {
        if (!IsConfigured || password is null || password.Length > 256)
            return null;

        var suppliedDigest = SHA256.HashData(Encoding.UTF8.GetBytes(password));
        if (!CryptographicOperations.FixedTimeEquals(_passwordDigest!, suppliedDigest))
            return null;

        var now = DateTime.UtcNow;
        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, _userId!),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N"))
        };
        var token = new JwtSecurityToken(
            issuer: _issuer,
            audience: _audience,
            claims: claims,
            notBefore: now.AddSeconds(-5),
            expires: now.Add(TokenLifetime),
            signingCredentials: new SigningCredentials(
                new SymmetricSecurityKey(_signingKey!),
                SecurityAlgorithms.HmacSha256));

        return new LocalTokenResponse(
            new JwtSecurityTokenHandler().WriteToken(token),
            "Bearer",
            (int)TokenLifetime.TotalSeconds);
    }

    public static string Issuer(IConfiguration configuration) =>
        configuration["Authentication:Local:Issuer"] ?? "metra-local";

    public static string Audience(IConfiguration configuration) =>
        configuration["Authentication:Local:Audience"] ?? "metra-mobile-local";

    public static SymmetricSecurityKey? SigningKey(IConfiguration configuration)
    {
        var value = configuration["Authentication:Local:SigningKey"];
        return !string.IsNullOrEmpty(value) && Encoding.UTF8.GetByteCount(value) >= 32
            ? new SymmetricSecurityKey(Encoding.UTF8.GetBytes(value))
            : null;
    }
}

public static class LocalAuthenticationEndpoints
{
    public static IEndpointRouteBuilder MapLocalAuthenticationEndpoints(
        this IEndpointRouteBuilder endpoints,
        string backendMode)
    {
        endpoints.MapPost("/api/v1/auth/local/token", async (
            LocalTokenRequest? request,
            HttpContext http,
            ILocalTokenIssuer issuer,
            ILocalPostgresReadiness postgres,
            CancellationToken cancellationToken) =>
        {
            if (backendMode != "local" ||
                http.Connection.RemoteIpAddress is not { } remoteAddress ||
                !IPAddress.IsLoopback(remoteAddress))
                return Results.NotFound();

            if (!issuer.IsConfigured)
                return Results.Problem(
                    title: "Local authentication is not configured",
                    statusCode: StatusCodes.Status503ServiceUnavailable);

            var token = issuer.TryIssue(request?.Password);
            if (token is null)
                return Results.Unauthorized();
            if (issuer.BootstrapUserId is not { } userId ||
                !await postgres.IsActiveAccountAsync(userId, cancellationToken))
                return Results.Unauthorized();
            return Results.Ok(token);
        })
        .AllowAnonymous()
        .RequireRateLimiting("local-auth")
        .WithTags("Local Authentication")
        .WithName("CreateLocalAccessToken");

        return endpoints;
    }
}
