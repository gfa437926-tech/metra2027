using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using Metra.Api.Infrastructure;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Npgsql;
using Xunit;

namespace Metra.Api.Tests.Security;

/// <summary>
/// Exercises the real local-auth HTTP pipeline against the disposable PostgreSQL
/// service provisioned by backend-ci.yml. Never point this suite at a user database.
/// </summary>
public sealed class LocalAuthenticationPostgresIntegrationTests
{
    private const string SigningKey = "METRA-CI-ONLY-SIGNING-KEY-DO-NOT-USE-IN-PRODUCTION-2026";
    private readonly string _connectionString =
        Environment.GetEnvironmentVariable("METRA_TEST_POSTGRES_CONNECTION")
        ?? throw new InvalidOperationException(
            "METRA_TEST_POSTGRES_CONNECTION must target the disposable CI metra_local database.");

    [Fact]
    public async Task Login_refresh_rotation_replay_and_logout_are_enforced_by_postgres()
    {
        var user = await CreateUserAsync("active");
        using var factory = CreateFactory();
        using var client = factory.CreateClient();

        var login = await LoginAsync(client, user.Email, user.Password);
        Assert.Equal(HttpStatusCode.OK, login.Status);
        Assert.False(string.IsNullOrWhiteSpace(login.AccessToken));
        Assert.False(string.IsNullOrWhiteSpace(login.RefreshToken));

        var rotated = await RefreshAsync(client, login.RefreshToken!);
        Assert.Equal(HttpStatusCode.OK, rotated.Status);
        Assert.NotEqual(login.RefreshToken, rotated.RefreshToken);
        Assert.False(string.IsNullOrWhiteSpace(rotated.AccessToken));

        var replay = await RefreshAsync(client, login.RefreshToken!);
        Assert.Equal(HttpStatusCode.Unauthorized, replay.Status);

        // Reuse detection revokes every still-active session for this account.
        var rotatedReplay = await RefreshAsync(client, rotated.RefreshToken!);
        Assert.Equal(HttpStatusCode.Unauthorized, rotatedReplay.Status);

        var secondLogin = await LoginAsync(client, user.Email, user.Password);
        Assert.Equal(HttpStatusCode.OK, secondLogin.Status);
        using var logoutRequest = new HttpRequestMessage(HttpMethod.Post, "/api/v1/auth/logout")
        {
            Content = JsonContent(new { refreshToken = secondLogin.RefreshToken })
        };
        logoutRequest.Headers.Authorization =
            new AuthenticationHeaderValue("Bearer", secondLogin.AccessToken);
        using var logout = await client.SendAsync(logoutRequest);
        Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);

        var afterLogout = await RefreshAsync(client, secondLogin.RefreshToken!);
        Assert.Equal(HttpStatusCode.Unauthorized, afterLogout.Status);

        var auditCount = await ScalarAsync<long>(
            "SELECT count(*) FROM public.metra_auth_audit_events WHERE user_id = @user_id",
            ("user_id", user.UserId));
        Assert.True(auditCount >= 6);
    }

    [Fact]
    public async Task Invalid_password_locks_account_and_active_password_cannot_bypass_lockout()
    {
        var user = await CreateUserAsync("lockout");
        using var factory = CreateFactory();
        using var client = factory.CreateClient();

        for (var attempt = 0; attempt < 5; attempt++)
        {
            var failed = await LoginAsync(client, user.Email, "Wrong-password-2026");
            Assert.Equal(HttpStatusCode.Unauthorized, failed.Status);
        }

        var locked = await LoginAsync(client, user.Email, user.Password);
        Assert.Equal(HttpStatusCode.Unauthorized, locked.Status);

        var state = await ReadCredentialStateAsync(user.UserId);
        Assert.Equal(5, state.FailedCount);
        Assert.True(state.LockoutUntil > DateTimeOffset.UtcNow);
    }

    [Theory]
    [InlineData("pending", true)]
    [InlineData("suspended", true)]
    [InlineData("disabled", false)]
    public async Task Non_active_or_disabled_identity_cannot_login(
        string accountState, bool credentialEnabled)
    {
        var user = await CreateUserAsync(accountState, accountState, credentialEnabled);
        using var factory = CreateFactory();
        using var client = factory.CreateClient();

        var response = await LoginAsync(client, user.Email, user.Password);

        Assert.Equal(HttpStatusCode.Unauthorized, response.Status);
    }

    private WebApplicationFactory<Program> CreateFactory()
    {
        // Program creates LocalJwtValidationOptions immediately after CreateBuilder.
        // Set process environment first so the singleton sees the same values as a real deployment.
        var settings = new Dictionary<string, string?>
        {
            ["Authentication__Provider"] = "MetraLocal",
            ["Authentication__SigningKey"] = SigningKey,
            ["Authentication__Audience"] = "metra-api",
            ["ConnectionStrings__MetraLocal"] = _connectionString
        };
        var previous = settings.Keys.ToDictionary(
            key => key, Environment.GetEnvironmentVariable);
        try
        {
            foreach (var setting in settings)
                Environment.SetEnvironmentVariable(setting.Key, setting.Value);

            var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
                builder.ConfigureLogging(logging =>
                {
                    logging.AddConsole();
                    logging.SetMinimumLevel(LogLevel.Debug);
                }));

            // Force host startup while the test-only environment is installed.
            var configuration = factory.Services.GetRequiredService<IConfiguration>();
            Assert.Equal("MetraLocal", configuration["Authentication:Provider"]);
            Assert.True(LocalJwtValidationOptions.Create(configuration).IsConfigured);
            Assert.True(LocalPostgresConnectionOptions.TryCreate(configuration, out _));
            return factory;
        }
        finally
        {
            foreach (var setting in previous)
                Environment.SetEnvironmentVariable(setting.Key, setting.Value);
        }
    }

    private async Task<(Guid UserId, string Email, string Password)> CreateUserAsync(
        string suffix, string accountState = "active", bool credentialEnabled = true)
    {
        var userId = Guid.NewGuid();
        var email = $"ci-{suffix}-{userId:N}@example.test";
        const string password = "Metra-CI-Password-2026!";
        var hash = LocalPasswordHasher.Hash(password);

        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();
        await using var transaction = await connection.BeginTransactionAsync();
        await using (var account = new NpgsqlCommand("""
            INSERT INTO public.metra_account_states(user_id, account_state)
            VALUES (@user_id, @account_state)
            """, connection, transaction))
        {
            account.Parameters.AddWithValue("user_id", userId);
            account.Parameters.AddWithValue("account_state", accountState);
            await account.ExecuteNonQueryAsync();
        }
        await using (var credential = new NpgsqlCommand("""
            INSERT INTO public.metra_auth_credentials
                (user_id, normalized_email, password_hash, is_enabled)
            VALUES (@user_id, @email, @password_hash, @enabled)
            """, connection, transaction))
        {
            credential.Parameters.AddWithValue("user_id", userId);
            credential.Parameters.AddWithValue("email", email);
            credential.Parameters.AddWithValue("password_hash", hash);
            credential.Parameters.AddWithValue("enabled", credentialEnabled);
            await credential.ExecuteNonQueryAsync();
        }
        await transaction.CommitAsync();
        return (userId, email, password);
    }

    private static async Task<(HttpStatusCode Status, string? AccessToken, string? RefreshToken)>
        LoginAsync(HttpClient client, string email, string password)
    {
        using var response = await client.PostAsync("/api/v1/auth/login",
            JsonContent(new { email, password }));
        return await ReadTokenResponseAsync(response);
    }

    private static async Task<(HttpStatusCode Status, string? AccessToken, string? RefreshToken)>
        RefreshAsync(HttpClient client, string? refreshToken)
    {
        using var response = await client.PostAsync("/api/v1/auth/refresh",
            JsonContent(new { refreshToken }));
        return await ReadTokenResponseAsync(response);
    }

    private static async Task<(HttpStatusCode Status, string? AccessToken, string? RefreshToken)>
        ReadTokenResponseAsync(HttpResponseMessage response)
    {
        if (response.StatusCode != HttpStatusCode.OK)
            return (response.StatusCode, null, null);
        using var json = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync());
        var root = json.RootElement;
        return (response.StatusCode,
            root.GetProperty("access_token").GetString(),
            root.GetProperty("refresh_token").GetString());
    }

    private static StringContent JsonContent<T>(T value) =>
        new(JsonSerializer.Serialize(value), Encoding.UTF8, "application/json");

    private async Task<(int FailedCount, DateTimeOffset? LockoutUntil)> ReadCredentialStateAsync(
        Guid userId)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();
        await using var command = new NpgsqlCommand("""
            SELECT failed_login_count, lockout_until
            FROM public.metra_auth_credentials WHERE user_id = @user_id
            """, connection);
        command.Parameters.AddWithValue("user_id", userId);
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        return (reader.GetInt32(0),
            reader.IsDBNull(1) ? null : reader.GetFieldValue<DateTimeOffset>(1));
    }

    private async Task<T> ScalarAsync<T>(string sql, (string Name, object Value) parameter)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();
        await using var command = new NpgsqlCommand(sql, connection);
        command.Parameters.AddWithValue(parameter.Name, parameter.Value);
        return (T)(await command.ExecuteScalarAsync())!;
    }
}
