using System.Net;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Metra.Api.Infrastructure;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Npgsql;
using Xunit;

namespace Metra.Api.Tests.Security;

/// <summary>
/// Verifies that the account access-context read model returns only effective,
/// approved, time-valid PostgreSQL grants for the authenticated subject.
/// Uses only the disposable CI metra_local database.
/// </summary>
public sealed class AccountAccessContextPostgresIntegrationTests
{
    private const string SigningKey = "METRA-CI-ONLY-SIGNING-KEY-DO-NOT-USE-IN-PRODUCTION-2026";
    private readonly string _connectionString =
        Environment.GetEnvironmentVariable("METRA_TEST_POSTGRES_CONNECTION")
        ?? throw new InvalidOperationException(
            "METRA_TEST_POSTGRES_CONNECTION must target the disposable CI metra_local database.");

    [Fact]
    public async Task Access_context_returns_only_effective_station_and_authority_permissions()
    {
        var userId = Guid.NewGuid();
        var authorityId = Guid.NewGuid();
        var stationId = Guid.NewGuid();
        var email = $"ci-access-{userId:N}@example.test";
        const string password = "Metra-CI-Access-2026!";
        var passwordHash = LocalPasswordHasher.Hash(password);

        await using (var connection = new NpgsqlConnection(_connectionString))
        {
            await connection.OpenAsync();
            await using var transaction = await connection.BeginTransactionAsync();

            await using (var country = new NpgsqlCommand("""
                INSERT INTO public.countries(country_code,name_ar,name_en)
                VALUES ('TST','اختبار','Test')
                ON CONFLICT (country_code) DO UPDATE SET name_en=EXCLUDED.name_en
                RETURNING id
                """, connection, transaction))
            {
                var countryId = (Guid)(await country.ExecuteScalarAsync())!;
                await using (var authority = new NpgsqlCommand("""
                    INSERT INTO public.meteorological_authorities
                      (id,country_id,authority_code,name_ar,name_en,is_national,is_active)
                    VALUES (@id,@country_id,@code,'سلطة اختبار','Test Authority',false,true)
                    """, connection, transaction))
                {
                    authority.Parameters.AddWithValue("id", authorityId);
                    authority.Parameters.AddWithValue("country_id", countryId);
                    authority.Parameters.AddWithValue("code", $"CI-{authorityId:N}");
                    await authority.ExecuteNonQueryAsync();
                }

                await using (var station = new NpgsqlCommand("""
                    INSERT INTO public.station_catalogue
                      (id,owner_authority_id,country_id,local_station_code,name_ar,name_en,
                       station_type,operational_status,approval_status,is_demo)
                    VALUES
                      (@id,@authority_id,@country_id,@code,'محطة اختبار','Test Station',
                       'classic','active','approved',false)
                    """, connection, transaction))
                {
                    station.Parameters.AddWithValue("id", stationId);
                    station.Parameters.AddWithValue("authority_id", authorityId);
                    station.Parameters.AddWithValue("country_id", countryId);
                    station.Parameters.AddWithValue("code", $"CI-{stationId:N}");
                    await station.ExecuteNonQueryAsync();
                }
            }

            await using (var account = new NpgsqlCommand("""
                INSERT INTO public.metra_account_states(user_id,account_state)
                VALUES (@user_id,'active')
                """, connection, transaction))
            {
                account.Parameters.AddWithValue("user_id", userId);
                await account.ExecuteNonQueryAsync();
            }

            await using (var credential = new NpgsqlCommand("""
                INSERT INTO public.metra_auth_credentials
                  (user_id,normalized_email,password_hash,is_enabled)
                VALUES (@user_id,@email,@password_hash,true)
                """, connection, transaction))
            {
                credential.Parameters.AddWithValue("user_id", userId);
                credential.Parameters.AddWithValue("email", email);
                credential.Parameters.AddWithValue("password_hash", passwordHash);
                await credential.ExecuteNonQueryAsync();
            }

            await using (var membership = new NpgsqlCommand("""
                INSERT INTO public.authority_memberships
                  (user_id,authority_id,membership_role_code,approval_status,valid_from,
                   requested_by,reason,approved_by,reviewed_at)
                VALUES (@user_id,@authority_id,'station_head','approved',
                        statement_timestamp()-interval '1 minute',
                        @user_id,'CI access-context approved membership',@user_id,statement_timestamp())
                """, connection, transaction))
            {
                membership.Parameters.AddWithValue("user_id", userId);
                membership.Parameters.AddWithValue("authority_id", authorityId);
                await membership.ExecuteNonQueryAsync();
            }

            await using (var assignment = new NpgsqlCommand("""
                INSERT INTO public.station_assignments
                  (user_id,station_id,authority_id,assignment_role_code,approval_status,
                   valid_from,requested_by,reason,approved_by,reviewed_at)
                VALUES (@user_id,@station_id,@authority_id,'station_head','approved',
                        statement_timestamp()-interval '1 minute',
                        @user_id,'CI access-context approved assignment',@user_id,statement_timestamp())
                """, connection, transaction))
            {
                assignment.Parameters.AddWithValue("user_id", userId);
                assignment.Parameters.AddWithValue("station_id", stationId);
                assignment.Parameters.AddWithValue("authority_id", authorityId);
                await assignment.ExecuteNonQueryAsync();
            }

            await using (var grant = new NpgsqlCommand("""
                INSERT INTO public.permission_grants
                  (user_id,authority_id,permission_code,approval_status,valid_from,
                   requested_by,reason,approved_by,reviewed_at)
                VALUES (@user_id,@authority_id,'users.station.view','approved',
                        statement_timestamp()-interval '1 minute',
                        @user_id,'CI access-context approved permission',@user_id,statement_timestamp())
                """, connection, transaction))
            {
                grant.Parameters.AddWithValue("user_id", userId);
                grant.Parameters.AddWithValue("authority_id", authorityId);
                await grant.ExecuteNonQueryAsync();
            }

            // A pending and an expired grant must never appear in the access context.
            await using (var inactiveGrant = new NpgsqlCommand("""
                INSERT INTO public.permission_grants
                  (user_id,authority_id,permission_code,approval_status,valid_from,valid_to,
                   requested_by,reason)
                VALUES
                  (@user_id,@authority_id,'users.station.manage','pending',
                   statement_timestamp()-interval '1 minute',NULL,@user_id,'pending CI grant'),
                  (@user_id,@authority_id,'authority.access.review','approved',
                   statement_timestamp()-interval '2 days',statement_timestamp()-interval '1 day',
                   @user_id,'expired CI grant')
                """, connection, transaction))
            {
                inactiveGrant.Parameters.AddWithValue("user_id", userId);
                inactiveGrant.Parameters.AddWithValue("authority_id", authorityId);
                await inactiveGrant.ExecuteNonQueryAsync();
            }

            await transaction.CommitAsync();
        }

        using var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.ConfigureAppConfiguration((_, configuration) =>
                configuration.AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["Authentication:Provider"] = "MetraLocal",
                    ["Authentication:SigningKey"] = SigningKey,
                    ["Authentication:Audience"] = "metra-api",
                    ["ConnectionStrings:MetraLocal"] = _connectionString
                }));
        });
        using var client = factory.CreateClient();

        using var login = await client.PostAsync("/api/v1/auth/login",
            new StringContent(JsonSerializer.Serialize(new { email, password }),
                Encoding.UTF8, "application/json"));
        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
        using var tokenJson = await JsonDocument.ParseAsync(await login.Content.ReadAsStreamAsync());
        var accessToken = tokenJson.RootElement.GetProperty("access_token").GetString();
        Assert.False(string.IsNullOrWhiteSpace(accessToken));

        using var request = new HttpRequestMessage(HttpMethod.Get, "/api/v1/account/access-context");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        using var response = await client.SendAsync(request);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);

        using var result = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync());
        var root = result.RootElement;
        Assert.Equal("active", root.GetProperty("account_state").GetString());

        var stationScopes = root.GetProperty("station_scopes");
        var stationScope = Assert.Single(stationScopes.EnumerateArray());
        Assert.Equal(stationId, stationScope.GetProperty("station_id").GetGuid());
        Assert.Equal("station_head", stationScope.GetProperty("role_code").GetString());
        var stationPermissions = stationScope.GetProperty("permissions")
            .EnumerateArray().Select(item => item.GetString()).ToHashSet();
        Assert.Contains("users.station.view", stationPermissions);
        Assert.DoesNotContain("users.station.manage", stationPermissions);
        Assert.DoesNotContain("authority.access.review", stationPermissions);
        Assert.DoesNotContain("observation.review", stationPermissions);

        var authorityScopes = root.GetProperty("authority_scopes");
        var authorityScope = Assert.Single(authorityScopes.EnumerateArray());
        Assert.Equal(authorityId, authorityScope.GetProperty("authority_id").GetGuid());
        Assert.Equal("station_head", authorityScope.GetProperty("role_code").GetString());
        var authorityPermissions = authorityScope.GetProperty("permissions")
            .EnumerateArray().Select(item => item.GetString()).ToHashSet();
        Assert.Contains("users.station.view", authorityPermissions);
        Assert.DoesNotContain("authority.access.review", authorityPermissions);
    }
}
