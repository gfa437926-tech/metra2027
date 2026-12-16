using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Metra.Api.Infrastructure;
using Microsoft.AspNetCore.Mvc;
using Microsoft.IdentityModel.Tokens;
using Npgsql;

namespace Metra.Api.Features.Users;

/// <summary>
/// Local password sign-in, refresh-token rotation, and authenticated logout.
/// Account provisioning and password recovery remain separate, gated workflows.
/// </summary>
public static class LocalAuthenticationEndpoints
{
    private static readonly string DummyPasswordHash = LocalPasswordHasher.Hash("metra-dummy-password-value");
    private static readonly TimeSpan AccessTokenLifetime = TimeSpan.FromMinutes(10);
    private static readonly TimeSpan RefreshTokenLifetime = TimeSpan.FromDays(30);
    private const int MaximumFailedAttempts = 5;
    private static readonly TimeSpan LockoutDuration = TimeSpan.FromMinutes(15);

    public static IEndpointRouteBuilder MapLocalAuthenticationEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapPost("/api/v1/auth/login", LoginAsync)
            .AllowAnonymous().WithName("LocalAuthLogin");
        endpoints.MapPost("/api/v1/auth/refresh", RefreshAsync)
            .AllowAnonymous().WithName("LocalAuthRefresh");
        endpoints.MapPost("/api/v1/auth/logout", LogoutAsync)
            .RequireAuthorization().WithName("LocalAuthLogout");
        return endpoints;
    }

    private static async Task<IResult> LoginAsync(
        LoginRequest request,
        IConfiguration configuration,
        LocalJwtValidationOptions jwt,
        ILogger<LocalAuthenticationEndpoints> logger,
        CancellationToken cancellationToken)
    {
        var email = request.Email?.Trim().ToLowerInvariant() ?? string.Empty;
        var password = request.Password ?? string.Empty;
        if (email.Length is < 3 or > 254 || password.Length > LocalPasswordHasher.MaximumPasswordLength)
            return Unauthorized();

        if (!IsLocalProviderEnabled(configuration, jwt) ||
            !LocalPostgresConnectionOptions.TryCreate(configuration, out var database))
            return Results.Problem(title: "Authentication service unavailable", statusCode: 503);

        await using var connection = new NpgsqlConnection(database!.ConnectionString);
        try
        {
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(cancellationToken);
            Guid? userId = null;
            string? passwordHash = null;
            bool enabled = false;
            int failedCount = 0;
            DateTimeOffset? lockoutUntil = null;
            string? accountState = null;

            await using (var command = new NpgsqlCommand("""
                SELECT credential.user_id, credential.password_hash, credential.is_enabled,
                       credential.failed_login_count, credential.lockout_until,
                       account.account_state
                FROM public.metra_auth_credentials credential
                LEFT JOIN public.metra_account_states account ON account.user_id = credential.user_id
                WHERE credential.normalized_email = @email
                FOR UPDATE OF credential
                """, connection, transaction))
            {
                command.Parameters.AddWithValue("email", email);
                await using var reader = await command.ExecuteReaderAsync(cancellationToken);
                if (await reader.ReadAsync(cancellationToken))
                {
                    userId = reader.GetGuid(0);
                    passwordHash = reader.GetString(1);
                    enabled = reader.GetBoolean(2);
                    failedCount = reader.GetInt32(3);
                    lockoutUntil = reader.IsDBNull(4) ? null : reader.GetFieldValue<DateTimeOffset>(4);
                    accountState = reader.IsDBNull(5) ? null : reader.GetString(5);
                }
            }

            var passwordMatches = LocalPasswordHasher.Verify(password, passwordHash ?? DummyPasswordHash);
            var now = DateTimeOffset.UtcNow;
            var locked = lockoutUntil.HasValue && lockoutUntil.Value > now;
            var active = enabled && string.Equals(accountState, "active", StringComparison.Ordinal);
            if (!passwordMatches || userId is null || !active || locked)
            {
                if (userId.HasValue)
                {
                    var nextFailures = passwordMatches ? failedCount : Math.Min(failedCount + 1, 1000);
                    var nextLockout = !passwordMatches && nextFailures >= MaximumFailedAttempts
                        ? now.Add(LockoutDuration)
                        : lockoutUntil;
                    await using var update = new NpgsqlCommand("""
                        UPDATE public.metra_auth_credentials
                        SET failed_login_count = @failed_count,
                            lockout_until = @lockout_until,
                            updated_at = clock_timestamp()
                        WHERE user_id = @user_id
                        """, connection, transaction);
                    update.Parameters.AddWithValue("failed_count", nextFailures);
                    update.Parameters.AddWithValue("lockout_until", (object?)nextLockout ?? DBNull.Value);
                    update.Parameters.AddWithValue("user_id", userId.Value);
                    await update.ExecuteNonQueryAsync(cancellationToken);
                    await AuditAsync(connection, transaction, userId, null,
                        nextLockout.HasValue && nextLockout > now ? "login_locked" : "login_failed",
                        cancellationToken);
                }
                await transaction.CommitAsync(cancellationToken);
                return Unauthorized();
            }

            var refresh = CreateRefreshToken();
            var sessionId = Guid.NewGuid();
            await using (var update = new NpgsqlCommand("""
                UPDATE public.metra_auth_credentials
                SET failed_login_count = 0, lockout_until = NULL,
                    last_login_at = clock_timestamp(), updated_at = clock_timestamp()
                WHERE user_id = @user_id
                """, connection, transaction))
            {
                update.Parameters.AddWithValue("user_id", userId.Value);
                await update.ExecuteNonQueryAsync(cancellationToken);
            }
            await InsertSessionAsync(connection, transaction, sessionId, userId.Value, refresh, cancellationToken);
            await AuditAsync(connection, transaction, userId, sessionId, "login_succeeded", cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return Results.Ok(CreateTokenResponse(userId.Value, email, sessionId, refresh, jwt));
        }
        catch (NpgsqlException exception)
        {
            logger.LogError(exception, "Local authentication database operation failed: login");
            return Results.Problem(title: "Authentication service unavailable", statusCode: 503);
        }
    }

    private static async Task<IResult> RefreshAsync(
        RefreshRequest request,
        IConfiguration configuration,
        LocalJwtValidationOptions jwt,
        ILogger<LocalAuthenticationEndpoints> logger,
        CancellationToken cancellationToken)
    {
        if (!TryHashRefreshToken(request.RefreshToken, out var tokenHash))
            return Unauthorized();
        if (!IsLocalProviderEnabled(configuration, jwt) ||
            !LocalPostgresConnectionOptions.TryCreate(configuration, out var database))
            return Results.Problem(title: "Authentication service unavailable", statusCode: 503);

        await using var connection = new NpgsqlConnection(database!.ConnectionString);
        try
        {
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(cancellationToken);
            Guid? sessionId = null;
            Guid? userId = null;
            DateTimeOffset? expiresAt = null;
            DateTimeOffset? revokedAt = null;
            bool enabled = false;
            string? accountState = null;

            await using (var command = new NpgsqlCommand("""
                SELECT session.session_id, session.user_id, session.expires_at, session.revoked_at,
                       credential.is_enabled, account.account_state
                FROM public.metra_auth_sessions session
                JOIN public.metra_auth_credentials credential ON credential.user_id = session.user_id
                LEFT JOIN public.metra_account_states account ON account.user_id = session.user_id
                WHERE session.refresh_token_hash = @token_hash
                FOR UPDATE OF session
                """, connection, transaction))
            {
                command.Parameters.AddWithValue("token_hash", tokenHash);
                await using var reader = await command.ExecuteReaderAsync(cancellationToken);
                if (await reader.ReadAsync(cancellationToken))
                {
                    sessionId = reader.GetGuid(0);
                    userId = reader.GetGuid(1);
                    expiresAt = reader.GetFieldValue<DateTimeOffset>(2);
                    revokedAt = reader.IsDBNull(3) ? null : reader.GetFieldValue<DateTimeOffset>(3);
                    enabled = reader.GetBoolean(4);
                    accountState = reader.IsDBNull(5) ? null : reader.GetString(5);
                }
            }

            var now = DateTimeOffset.UtcNow;
            if (sessionId is null || userId is null || expiresAt <= now || revokedAt.HasValue ||
                !enabled || !string.Equals(accountState, "active", StringComparison.Ordinal))
            {
                if (userId.HasValue)
                {
                    // A replayed, revoked, or expired refresh credential invalidates all
                    // outstanding sessions for this identity. Fail closed.
                    await using var revoke = new NpgsqlCommand("""
                        UPDATE public.metra_auth_sessions
                        SET revoked_at = COALESCE(revoked_at, clock_timestamp())
                        WHERE user_id = @user_id AND revoked_at IS NULL
                        """, connection, transaction);
                    revoke.Parameters.AddWithValue("user_id", userId.Value);
                    await revoke.ExecuteNonQueryAsync(cancellationToken);
                    await AuditAsync(connection, transaction, userId, sessionId, "refresh_rejected", cancellationToken);
                }
                await transaction.CommitAsync(cancellationToken);
                return Unauthorized();
            }

            var newRefresh = CreateRefreshToken();
            var newSessionId = Guid.NewGuid();
            await InsertSessionAsync(connection, transaction, newSessionId, userId.Value, newRefresh, cancellationToken);
            await using (var rotate = new NpgsqlCommand("""
                UPDATE public.metra_auth_sessions
                SET revoked_at = clock_timestamp(), replaced_by_session_id = @replacement,
                    last_used_at = clock_timestamp()
                WHERE session_id = @session_id AND revoked_at IS NULL
                """, connection, transaction))
            {
                rotate.Parameters.AddWithValue("replacement", newSessionId);
                rotate.Parameters.AddWithValue("session_id", sessionId.Value);
                if (await rotate.ExecuteNonQueryAsync(cancellationToken) != 1)
                    throw new NpgsqlException("Refresh session rotation lost its lock.");
            }
            await AuditAsync(connection, transaction, userId, newSessionId, "refresh_succeeded", cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return Results.Ok(CreateTokenResponse(userId.Value, null, newSessionId, newRefresh, jwt));
        }
        catch (NpgsqlException exception)
        {
            logger.LogError(exception, "Local authentication database operation failed: refresh");
            return Results.Problem(title: "Authentication service unavailable", statusCode: 503);
        }
    }

    private static async Task<IResult> LogoutAsync(
        LogoutRequest request,
        ClaimsPrincipal principal,
        IConfiguration configuration,
        ILogger<LocalAuthenticationEndpoints> logger,
        CancellationToken cancellationToken)
    {
        var subject = principal.FindFirstValue("sub");
        if (!Guid.TryParse(subject, out var userId) || userId == Guid.Empty ||
            !TryHashRefreshToken(request.RefreshToken, out var tokenHash))
            return Unauthorized();
        if (!LocalPostgresConnectionOptions.TryCreate(configuration, out var database))
            return Results.Problem(title: "Authentication service unavailable", statusCode: 503);

        await using var connection = new NpgsqlConnection(database!.ConnectionString);
        try
        {
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(cancellationToken);
            Guid? sessionId = null;
            await using (var revoke = new NpgsqlCommand("""
                UPDATE public.metra_auth_sessions
                SET revoked_at = COALESCE(revoked_at, clock_timestamp()),
                    last_used_at = clock_timestamp()
                WHERE user_id = @user_id AND refresh_token_hash = @token_hash
                RETURNING session_id
                """, connection, transaction))
            {
                revoke.Parameters.AddWithValue("user_id", userId);
                revoke.Parameters.AddWithValue("token_hash", tokenHash);
                var result = await revoke.ExecuteScalarAsync(cancellationToken);
                if (result is Guid id) sessionId = id;
            }
            if (sessionId.HasValue)
                await AuditAsync(connection, transaction, userId, sessionId, "logout_succeeded", cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return Results.NoContent();
        }
        catch (NpgsqlException exception)
        {
            logger.LogError(exception, "Local authentication database operation failed: logout");
            return Results.Problem(title: "Authentication service unavailable", statusCode: 503);
        }
    }

    private static async Task InsertSessionAsync(
        NpgsqlConnection connection, NpgsqlTransaction transaction,
        Guid sessionId, Guid userId, string refreshToken, CancellationToken cancellationToken)
    {
        if (!TryHashRefreshToken(refreshToken, out var hash))
            throw new InvalidOperationException("Generated refresh token was invalid.");
        await using var command = new NpgsqlCommand("""
            INSERT INTO public.metra_auth_sessions
                (session_id, user_id, refresh_token_hash, expires_at)
            VALUES (@session_id, @user_id, @token_hash, @expires_at)
            """, connection, transaction);
        command.Parameters.AddWithValue("session_id", sessionId);
        command.Parameters.AddWithValue("user_id", userId);
        command.Parameters.AddWithValue("token_hash", hash);
        command.Parameters.AddWithValue("expires_at", DateTimeOffset.UtcNow.Add(RefreshTokenLifetime));
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    private static async Task AuditAsync(
        NpgsqlConnection connection, NpgsqlTransaction transaction,
        Guid? userId, Guid? sessionId, string eventCode, CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand("""
            INSERT INTO public.metra_auth_audit_events(user_id, session_id, event_code, metadata)
            VALUES (@user_id, @session_id, @event_code, '{}'::jsonb)
            """, connection, transaction);
        command.Parameters.AddWithValue("user_id", (object?)userId ?? DBNull.Value);
        command.Parameters.AddWithValue("session_id", (object?)sessionId ?? DBNull.Value);
        command.Parameters.AddWithValue("event_code", eventCode);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    private static object CreateTokenResponse(
        Guid userId, string? email, Guid sessionId, string refreshToken, LocalJwtValidationOptions jwt)
    {
        var now = DateTime.UtcNow;
        var expires = now.Add(AccessTokenLifetime);
        var claims = new List<Claim>
        {
            new("sub", userId.ToString()),
            new("sid", sessionId.ToString()),
            new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N"))
        };
        if (!string.IsNullOrWhiteSpace(email))
            claims.Add(new Claim("email", email));
        var credentials = new SigningCredentials(
            new SymmetricSecurityKey(jwt.SigningKey), SecurityAlgorithms.HmacSha256);
        var token = new JwtSecurityToken(
            issuer: LocalJwtValidationOptions.Issuer,
            audience: jwt.Audience,
            claims: claims,
            notBefore: now,
            expires: expires,
            signingCredentials: credentials);
        return new
        {
            access_token = new JwtSecurityTokenHandler().WriteToken(token),
            refresh_token = refreshToken,
            token_type = "Bearer",
            expires_in = (int)AccessTokenLifetime.TotalSeconds,
            user_id = userId
        };
    }

    private static string CreateRefreshToken() =>
        Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(64));

    private static bool TryHashRefreshToken(string? token, out byte[] hash)
    {
        hash = [];
        if (string.IsNullOrWhiteSpace(token) || token.Length > 256 ||
            token.Any(char.IsWhiteSpace))
            return false;
        try
        {
            var decoded = Base64UrlEncoder.DecodeBytes(token);
            if (decoded.Length != 64) return false;
            hash = SHA256.HashData(Encoding.UTF8.GetBytes(token));
            return true;
        }
        catch (FormatException)
        {
            return false;
        }
    }

    private static bool IsLocalProviderEnabled(
        IConfiguration configuration, LocalJwtValidationOptions jwt) =>
        jwt.IsConfigured && string.Equals(
            configuration["Authentication:Provider"], "MetraLocal", StringComparison.OrdinalIgnoreCase);

    private static IResult Unauthorized() =>
        Results.Problem(title: "Invalid credentials", statusCode: StatusCodes.Status401Unauthorized);

    public sealed record LoginRequest(string? Email, string? Password);
    public sealed record RefreshRequest(string? RefreshToken);
    public sealed record LogoutRequest(string? RefreshToken);
}
