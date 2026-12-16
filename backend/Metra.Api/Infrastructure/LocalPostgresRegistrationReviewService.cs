using System.Net;
using System.Text.Json;
using Metra.Api.Features.Users;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Local two-stage registration review. Mutations are delegated to a
/// SECURITY DEFINER transaction in the local baseline, not ad-hoc table writes.
/// </summary>
public sealed class LocalPostgresRegistrationReviewService : IRegistrationReviewService
{
    private readonly string? _connectionString;

    public LocalPostgresRegistrationReviewService(IConfiguration configuration) =>
        _connectionString = (LocalPostgresConnectionOptions.TryCreate(configuration, out var options) ? options!.ConnectionString : null);

    public bool IsConfigured => _connectionString is not null;

    public Task<JsonElement?> GetPendingForStationAsync(
        Guid stationId, string expectedStatus, int limit, Guid actorUserId,
        CancellationToken cancellationToken) =>
        ReadArrayAsync(
            expectedStatus == "pending_system_approval"
                ? "SELECT COALESCE(jsonb_agg(item), '[]'::jsonb)::text FROM public.get_station_system_registration_queue(@station_id, @expected_status, @limit, @actor_user_id) AS result_rows(item)"
                : "SELECT COALESCE(jsonb_agg(item), '[]'::jsonb)::text FROM public.get_station_registration_queue(@station_id, @expected_status, @limit) AS result_rows(item)",
            stationId, limit, actorUserId, expectedStatus, cancellationToken);

    public Task<JsonElement?> GetAuditForStationAsync(
        Guid stationId, int limit, Guid actorUserId, bool systemStage,
        CancellationToken cancellationToken) =>
        ReadArrayAsync(
            systemStage
                ? "SELECT COALESCE(jsonb_agg(item), '[]'::jsonb)::text FROM public.get_station_system_registration_audit(@station_id, @limit, @actor_user_id) AS result_rows(item)"
                : "SELECT COALESCE(jsonb_agg(item), '[]'::jsonb)::text FROM public.get_station_registration_audit(@station_id, @limit) AS result_rows(item)",
            stationId, limit, actorUserId, null, cancellationToken);

    public async Task<RegistrationDecisionOutcome> DecideAsync(
        Guid stationId, string expectedStatus, Guid requestId, Guid actorUserId,
        RegistrationDecisionRequest request, CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (stationId == Guid.Empty || requestId == Guid.Empty || actorUserId == Guid.Empty ||
            expectedStatus is not ("pending_station_approval" or "pending_system_approval") ||
            request.Decision is not ("approve" or "reject"))
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT result_status, resulting_status
                FROM public.decide_metra_registration_for_station(
                    @request_id, @station_id, @expected_status, @actor_user_id,
                    @decision, @note, @occurred_at
                )
                """, connection);
            command.Parameters.AddWithValue("request_id", requestId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("expected_status", expectedStatus);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("decision", request.Decision);
            command.Parameters.AddWithValue("note", (object?)request.Note ?? DBNull.Value);
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);
            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);

            var resultStatus = reader.GetString(0);
            var resultingStatus = reader.IsDBNull(1) ? null : reader.GetString(1);
            return new(true, true, HttpStatusCode.OK,
                LocalPostgresObservationJson.Element(new
                {
                    result_status = resultStatus,
                    resulting_status = resultingStatus
                }));
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "23505")
        {
            return new(true, false, HttpStatusCode.Conflict, null);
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

    private async Task<JsonElement?> ReadArrayAsync(
        string sql, Guid stationId, int limit, Guid actorUserId,
        string? expectedStatus, CancellationToken cancellationToken)
    {
        if (!IsConfigured || stationId == Guid.Empty || actorUserId == Guid.Empty ||
            limit is < 1 or > 200 ||
            (expectedStatus is not null &&
             expectedStatus is not ("pending_station_approval" or "pending_system_approval")))
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("limit", limit);
            if (sql.Contains("@actor_user_id", StringComparison.Ordinal))
                command.Parameters.AddWithValue("actor_user_id", actorUserId);
            if (expectedStatus is not null)
                command.Parameters.AddWithValue("expected_status", expectedStatus);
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
}
