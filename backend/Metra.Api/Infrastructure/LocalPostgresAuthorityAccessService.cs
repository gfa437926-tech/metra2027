using System.Net;
using System.Text.Json;
using Metra.Api.Features.Users;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Direct local PostgreSQL authority membership and permission-grant lifecycle.
/// The SQL functions are SECURITY DEFINER, permission-scoped and append-only audited.
/// </summary>
public sealed class LocalPostgresAuthorityAccessService : IAuthorityAccessService
{
    private readonly string? _connectionString;

    public LocalPostgresAuthorityAccessService(IConfiguration configuration) =>
        _connectionString = (LocalPostgresConnectionOptions.TryCreate(configuration, out var options) ? options!.ConnectionString : null);

    public bool IsConfigured => _connectionString is not null;

    public Task<AuthorityAccessRpcOutcome> CallAsync(
        string rpcName, object payload, CancellationToken cancellationToken)
    {
        if (!IsConfigured || string.IsNullOrWhiteSpace(rpcName))
            return Task.FromResult(new AuthorityAccessRpcOutcome(false, false, null, null));

        try
        {
            var json = JsonSerializer.SerializeToElement(payload);
            return rpcName switch
            {
                "request_authority_membership" => RequestMembershipAsync(json, cancellationToken),
                "decide_authority_membership" => DecideMembershipAsync(json, cancellationToken),
                "revoke_authority_membership" => RevokeMembershipAsync(json, cancellationToken),
                "request_authority_permission_grant" => RequestPermissionAsync(json, cancellationToken),
                "decide_authority_permission_grant" => DecidePermissionAsync(json, cancellationToken),
                "revoke_authority_permission_grant" => RevokePermissionAsync(json, cancellationToken),
                "get_authority_access_queue" => ReadJsonAsync("""
                    SELECT COALESCE(jsonb_agg(item),'[]'::jsonb)::text
                    FROM public.get_authority_access_queue(@authority_id,@target_kind,@actor_user_id,@limit) AS result_rows(item)
                    """, command => BindQueue(command, json), cancellationToken),
                "get_authority_access_audit" => ReadJsonAsync("""
                    SELECT COALESCE(jsonb_agg(item),'[]'::jsonb)::text
                    FROM public.get_authority_access_audit(@authority_id,@actor_user_id,@limit) AS result_rows(item)
                    """, command => BindAudit(command, json), cancellationToken),
                "get_authority_catalogue" => ReadJsonAsync("""
                    SELECT COALESCE(jsonb_agg(item),'[]'::jsonb)::text
                    FROM public.get_authority_catalogue() AS result_rows(item)
                    """, null, cancellationToken),
                "get_authority_membership_roles" => ReadJsonAsync("""
                    SELECT COALESCE(jsonb_agg(item),'[]'::jsonb)::text
                    FROM public.get_authority_membership_roles(@authority_id) AS result_rows(item)
                    """, command => command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id")), cancellationToken),
                "get_authority_permission_options" => ReadJsonAsync("""
                    SELECT COALESCE(jsonb_agg(item),'[]'::jsonb)::text
                    FROM public.get_authority_permission_options(@authority_id,@actor_user_id) AS result_rows(item)
                    """, command =>
                    {
                        command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
                        command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
                    }, cancellationToken),
                // Unsupported operation: service is configured, but no SQL is executed.
                _ => Task.FromResult(new AuthorityAccessRpcOutcome(true, false, null, null))
            };
        }
        catch (Exception exception) when (exception is JsonException or InvalidOperationException
                                          or KeyNotFoundException or FormatException)
        {
            return Task.FromResult(new AuthorityAccessRpcOutcome(true, false, HttpStatusCode.BadRequest, null));
        }
    }

    private Task<AuthorityAccessRpcOutcome> RequestMembershipAsync(
        JsonElement json, CancellationToken cancellationToken) =>
        ReadScalarAsync("""
            SELECT public.request_authority_membership(
                @user_id,@authority_id,@role_code,@requested_by,@reason,@valid_from,@valid_to
            )::text
            """, command =>
        {
            command.Parameters.AddWithValue("user_id", GuidValue(json, "p_user_id"));
            command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
            command.Parameters.AddWithValue("role_code", StringValue(json, "p_role_code"));
            command.Parameters.AddWithValue("requested_by", GuidValue(json, "p_requested_by"));
            command.Parameters.AddWithValue("reason", StringValue(json, "p_reason"));
            command.Parameters.AddWithValue("valid_from", DateValue(json, "p_valid_from"));
            command.Parameters.Add("valid_to", NpgsqlDbType.TimestampTz).Value = OptionalDateValue(json, "p_valid_to");
        }, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> DecideMembershipAsync(
        JsonElement json, CancellationToken cancellationToken) =>
        ReadScalarAsync("""
            SELECT public.decide_authority_membership(
                @membership_id,@authority_id,@actor_user_id,@decision,@reason,@occurred_at
            )::text
            """, command =>
        {
            command.Parameters.AddWithValue("membership_id", GuidValue(json, "p_membership_id"));
            command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
            command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
            command.Parameters.AddWithValue("decision", StringValue(json, "p_decision"));
            command.Parameters.AddWithValue("reason", StringValue(json, "p_reason"));
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);
        }, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> RevokeMembershipAsync(
        JsonElement json, CancellationToken cancellationToken) =>
        ReadScalarAsync("""
            SELECT public.revoke_authority_membership(
                @membership_id,@authority_id,@actor_user_id,@reason,@occurred_at
            )::text
            """, command =>
        {
            command.Parameters.AddWithValue("membership_id", GuidValue(json, "p_membership_id"));
            command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
            command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
            command.Parameters.AddWithValue("reason", StringValue(json, "p_reason"));
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);
        }, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> RequestPermissionAsync(
        JsonElement json, CancellationToken cancellationToken) =>
        ReadScalarAsync("""
            SELECT public.request_authority_permission_grant(
                @user_id,@authority_id,@permission_code,@reason,@valid_from,@valid_to
            )::text
            """, command =>
        {
            command.Parameters.AddWithValue("user_id", GuidValue(json, "p_user_id"));
            command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
            command.Parameters.AddWithValue("permission_code", StringValue(json, "p_permission_code"));
            command.Parameters.AddWithValue("reason", StringValue(json, "p_reason"));
            command.Parameters.AddWithValue("valid_from", DateValue(json, "p_valid_from"));
            command.Parameters.Add("valid_to", NpgsqlDbType.TimestampTz).Value = OptionalDateValue(json, "p_valid_to");
        }, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> DecidePermissionAsync(
        JsonElement json, CancellationToken cancellationToken) =>
        ReadScalarAsync("""
            SELECT public.decide_authority_permission_grant(
                @grant_id,@authority_id,@actor_user_id,@decision,@reason,@occurred_at
            )::text
            """, command =>
        {
            command.Parameters.AddWithValue("grant_id", GuidValue(json, "p_grant_id"));
            command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
            command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
            command.Parameters.AddWithValue("decision", StringValue(json, "p_decision"));
            command.Parameters.AddWithValue("reason", StringValue(json, "p_reason"));
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);
        }, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> RevokePermissionAsync(
        JsonElement json, CancellationToken cancellationToken) =>
        ReadScalarAsync("""
            SELECT public.revoke_authority_permission_grant(
                @grant_id,@authority_id,@actor_user_id,@reason,@occurred_at
            )::text
            """, command =>
        {
            command.Parameters.AddWithValue("grant_id", GuidValue(json, "p_grant_id"));
            command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
            command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
            command.Parameters.AddWithValue("reason", StringValue(json, "p_reason"));
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);
        }, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> ReadJsonAsync(
        string sql, Action<NpgsqlCommand>? bind, CancellationToken cancellationToken) =>
        ExecuteAsync(sql, bind, parseJson: true, cancellationToken);

    private Task<AuthorityAccessRpcOutcome> ReadScalarAsync(
        string sql, Action<NpgsqlCommand> bind, CancellationToken cancellationToken) =>
        ExecuteAsync(sql, bind, parseJson: false, cancellationToken);

    private async Task<AuthorityAccessRpcOutcome> ExecuteAsync(
        string sql, Action<NpgsqlCommand>? bind, bool parseJson, CancellationToken cancellationToken)
    {
        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection);
            bind?.Invoke(command);
            var value = await command.ExecuteScalarAsync(cancellationToken);
            if (value is not string text)
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);

            using var document = JsonDocument.Parse(parseJson ? text : JsonSerializer.Serialize(text));
            return new(true, true, HttpStatusCode.OK, document.RootElement.Clone());
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
        }
        catch (PostgresException exception) when (exception.SqlState is "23505" or "23P01" or "40001")
        {
            return new(true, false, HttpStatusCode.Conflict, null);
        }
        catch (NpgsqlException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
        catch (JsonException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
        catch (TimeoutException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
    }

    private static void BindQueue(NpgsqlCommand command, JsonElement json)
    {
        command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
        command.Parameters.AddWithValue("target_kind", StringValue(json, "p_target_kind"));
        command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
        command.Parameters.AddWithValue("limit", IntValue(json, "p_limit"));
    }

    private static void BindAudit(NpgsqlCommand command, JsonElement json)
    {
        command.Parameters.AddWithValue("authority_id", GuidValue(json, "p_authority_id"));
        command.Parameters.AddWithValue("actor_user_id", GuidValue(json, "p_actor_user_id"));
        command.Parameters.AddWithValue("limit", IntValue(json, "p_limit"));
    }

    private static Guid GuidValue(JsonElement json, string name) => json.GetProperty(name).GetGuid();
    private static string StringValue(JsonElement json, string name) => json.GetProperty(name).GetString()!;
    private static int IntValue(JsonElement json, string name) => json.GetProperty(name).GetInt32();
    private static DateTimeOffset DateValue(JsonElement json, string name) =>
        json.GetProperty(name).GetDateTimeOffset().ToUniversalTime();
    private static object OptionalDateValue(JsonElement json, string name)
    {
        var value = json.GetProperty(name);
        return value.ValueKind == JsonValueKind.Null
            ? DBNull.Value
            : value.GetDateTimeOffset().ToUniversalTime();
    }
}
