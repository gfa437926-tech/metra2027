using System.Net;
using System.Text.Json;
using Metra.Api.Features.Users;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

public sealed class LocalPostgresStationAssignmentService : IStationAssignmentService
{
    private readonly string? _connectionString;

    public LocalPostgresStationAssignmentService(IConfiguration configuration) =>
        _connectionString = (LocalPostgresConnectionOptions.TryCreate(configuration, out var options) ? options!.ConnectionString : null);

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetAssignableRolesAsync(CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(jsonb_agg(jsonb_build_object(
                    'role_code', role_code,
                    'name_ar', name_ar,
                    'name_en', name_en
                ) ORDER BY role_code), '[]'::jsonb)::text
                FROM public.metra_role_catalogue
                WHERE role_code IN ('observer','station_auditor') AND is_active=true
                """, connection);
            var json = await command.ExecuteScalarAsync(cancellationToken) as string;
            if (json is null)
                return null;
            using var document = JsonDocument.Parse(json);
            return document.RootElement.Clone();
        }
        catch (NpgsqlException)
        {
            return null;
        }
        catch (JsonException)
        {
            return null;
        }
        catch (TimeoutException)
        {
            return null;
        }
    }

    public async Task<StationAssignmentOutcome> RequestAsync(
        Guid stationId, Guid actorUserId, StationAssignmentRequest request,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT result_status, assignment_id
                FROM public.request_station_assignment(
                    @user_id,@station_id,@role_code,@actor_user_id,
                    @reason,@valid_from,@valid_to
                )
                """, connection);
            command.Parameters.AddWithValue("user_id", request.UserId!.Value);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("role_code", request.RoleCode!);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("reason", request.Reason!);
            command.Parameters.AddWithValue("valid_from", request.ValidFrom!.Value.ToUniversalTime());
            command.Parameters.Add("valid_to", NpgsqlDbType.TimestampTz).Value =
                request.ValidTo is null ? DBNull.Value : request.ValidTo.Value.ToUniversalTime();
            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);
            var result = reader.GetString(0);
            var assignmentId = reader.IsDBNull(1) ? (Guid?)null : reader.GetGuid(1);
            return Outcome(new { result_status = result, assignment_id = assignmentId });
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (PostgresException exception) when (exception.SqlState is "23P01" or "23505")
        {
            return Outcome(new { result_status = "conflict", assignment_id = (Guid?)null });
        }
        catch (NpgsqlException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
        catch (TimeoutException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
    }

    public Task<StationAssignmentOutcome> DecideAsync(
        Guid stationId, Guid assignmentId, Guid actorUserId,
        StationAssignmentDecisionRequest request, CancellationToken cancellationToken) =>
        ExecuteDecisionAsync(
            "SELECT result_status,resulting_status FROM public.decide_station_assignment(@assignment_id,@station_id,'pending',@actor_user_id,@decision,@note,@occurred_at)",
            stationId, assignmentId, actorUserId, request.Decision!, request.Note,
            cancellationToken);

    public Task<StationAssignmentOutcome> RevokeAsync(
        Guid stationId, Guid assignmentId, Guid actorUserId,
        StationAssignmentRevocationRequest request, CancellationToken cancellationToken) =>
        ExecuteDecisionAsync(
            "SELECT result_status,resulting_status FROM public.revoke_station_assignment(@assignment_id,@station_id,@actor_user_id,@reason,@occurred_at)",
            stationId, assignmentId, actorUserId, null, request.Reason,
            cancellationToken);

    private async Task<StationAssignmentOutcome> ExecuteDecisionAsync(
        string sql, Guid stationId, Guid assignmentId, Guid actorUserId,
        string? decision, string? noteOrReason, CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection);
            command.Parameters.AddWithValue("assignment_id", assignmentId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            if (decision is not null)
            {
                command.Parameters.AddWithValue("decision", decision);
                command.Parameters.AddWithValue("note", (object?)noteOrReason ?? DBNull.Value);
            }
            else
            {
                command.Parameters.AddWithValue("reason", noteOrReason!);
            }
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);
            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);
            return Outcome(new
            {
                result_status = reader.GetString(0),
                resulting_status = reader.IsDBNull(1) ? null : reader.GetString(1)
            });
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (NpgsqlException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
        catch (TimeoutException)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
    }

    private static StationAssignmentOutcome Outcome(object value)
    {
        using var document = JsonDocument.Parse(JsonSerializer.Serialize(value));
        return new(true, true, HttpStatusCode.OK, document.RootElement.Clone());
    }
}
