using System.Data;
using System.Net;
using System.Text.Json;
using Metra.Api.Features.Observations;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Direct PostgreSQL persistence for the local observation workflow.
/// All connections are restricted to the explicitly local metra_local database.
/// </summary>
internal static class LocalPostgresConnectionOptions
{
    public static string? TryGetConnectionString(IConfiguration configuration)
    {
        var raw = configuration["ConnectionStrings:MetraLocal"]
            ?? configuration["METRA_POSTGRES_CONNECTION_STRING"];
        if (string.IsNullOrWhiteSpace(raw))
            return null;

        try
        {
            var candidate = new NpgsqlConnectionStringBuilder(raw)
            {
                Timeout = 5,
                CommandTimeout = 5,
                Pooling = true,
                MaxPoolSize = 10
            };
            var loopback = IPAddress.TryParse(candidate.Host, out var address)
                && IPAddress.IsLoopback(address);
            if (!loopback ||
                !string.Equals(candidate.Database, "metra_local", StringComparison.Ordinal) ||
                string.IsNullOrWhiteSpace(candidate.Username) ||
                string.IsNullOrWhiteSpace(candidate.Password))
                return null;

            return candidate.ConnectionString;
        }
        catch (ArgumentException)
        {
            return null;
        }
    }
}

internal static class LocalPostgresObservationJson
{
    public static JsonElement Element(object value)
    {
        using var document = JsonDocument.Parse(JsonSerializer.Serialize(value));
        return document.RootElement.Clone();
    }
}

public sealed class LocalPostgresObservationSubmissionService : IObservationSubmissionService
{
    private readonly string? _connectionString;

    public LocalPostgresObservationSubmissionService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<ObservationSubmissionOutcome> SubmitAsync(
        Guid userId,
        Guid stationId,
        ObservationSubmissionRequest request,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (userId == Guid.Empty || stationId == Guid.Empty ||
            request.Payload is null || request.Payload.Value.ValueKind != JsonValueKind.Object ||
            request.ObservedAt is null ||
            request.IdempotencyKey is null || request.ObservationType is null)
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(
                IsolationLevel.ReadCommitted, cancellationToken);

            if (!await HasPermissionAsync(connection, transaction, userId, stationId,
                    "observation.create", cancellationToken))
                return new(true, false, HttpStatusCode.Forbidden, null);

            if (request.Submit &&
                !await HasPermissionAsync(connection, transaction, userId, stationId,
                    "observation.submit", cancellationToken))
                return new(true, false, HttpStatusCode.Forbidden, null);

            var initialStatus = request.Submit ? "submitted" : "draft";
            var payloadJson = request.Payload.Value.GetRawText();
            var observedAtUtc = request.ObservedAt.Value.ToUniversalTime();
            Guid observationId;
            string status;
            bool replayed;

            await using (var insert = new NpgsqlCommand("""
                INSERT INTO public.metra_observations
                    (station_id, created_by, observation_type, observed_at, payload,
                     status, initial_status, idempotency_key, submitted_at)
                VALUES
                    (@station_id, @user_id, @observation_type, @observed_at, @payload,
                     @status, @status, @idempotency_key,
                     CASE WHEN @submit THEN statement_timestamp() ELSE NULL END)
                ON CONFLICT (station_id, created_by, idempotency_key) DO NOTHING
                RETURNING id, status
                """, connection, transaction))
            {
                insert.Parameters.AddWithValue("station_id", stationId);
                insert.Parameters.AddWithValue("user_id", userId);
                insert.Parameters.AddWithValue("observation_type", request.ObservationType);
                insert.Parameters.AddWithValue("observed_at", observedAtUtc);
                insert.Parameters.Add("payload", NpgsqlDbType.Jsonb).Value = payloadJson;
                insert.Parameters.AddWithValue("status", initialStatus);
                insert.Parameters.AddWithValue("idempotency_key", request.IdempotencyKey);
                insert.Parameters.AddWithValue("submit", request.Submit);

                await using var reader = await insert.ExecuteReaderAsync(cancellationToken);
                if (await reader.ReadAsync(cancellationToken))
                {
                    observationId = reader.GetGuid(0);
                    status = reader.GetString(1);
                    replayed = false;
                }
                else
                {
                    observationId = Guid.Empty;
                    status = string.Empty;
                    replayed = true;
                }
            }

            if (replayed)
            {
                await using var existing = new NpgsqlCommand("""
                    SELECT id, status
                    FROM public.metra_observations
                    WHERE station_id = @station_id
                      AND created_by = @user_id
                      AND idempotency_key = @idempotency_key
                      AND observation_type = @observation_type
                      AND observed_at = @observed_at
                      AND payload = @payload
                      AND initial_status = @initial_status
                    FOR UPDATE
                    """, connection, transaction);
                existing.Parameters.AddWithValue("station_id", stationId);
                existing.Parameters.AddWithValue("user_id", userId);
                existing.Parameters.AddWithValue("idempotency_key", request.IdempotencyKey);
                existing.Parameters.AddWithValue("observation_type", request.ObservationType);
                existing.Parameters.AddWithValue("observed_at", observedAtUtc);
                existing.Parameters.Add("payload", NpgsqlDbType.Jsonb).Value = payloadJson;
                existing.Parameters.AddWithValue("initial_status", initialStatus);

                await using var reader = await existing.ExecuteReaderAsync(cancellationToken);
                if (!await reader.ReadAsync(cancellationToken))
                    return new(true, false, HttpStatusCode.Conflict, null);

                observationId = reader.GetGuid(0);
                status = reader.GetString(1);
            }
            else
            {
                await using var audit = new NpgsqlCommand("""
                    INSERT INTO public.metra_observation_audit_events
                        (observation_id, station_id, actor_user_id, event_type, from_status, to_status)
                    VALUES
                        (@observation_id, @station_id, @user_id, @event_type, NULL, @status)
                    """, connection, transaction);
                audit.Parameters.AddWithValue("observation_id", observationId);
                audit.Parameters.AddWithValue("station_id", stationId);
                audit.Parameters.AddWithValue("user_id", userId);
                audit.Parameters.AddWithValue("event_type", request.Submit ? "submitted" : "created_draft");
                audit.Parameters.AddWithValue("status", status);
                await audit.ExecuteNonQueryAsync(cancellationToken);
            }

            await transaction.CommitAsync(cancellationToken);
            return new(true, true, HttpStatusCode.OK,
                LocalPostgresObservationJson.Element(new { id = observationId, status, replayed }));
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

    private static async Task<bool> HasPermissionAsync(
        NpgsqlConnection connection,
        NpgsqlTransaction transaction,
        Guid userId,
        Guid stationId,
        string permission,
        CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand(
            "SELECT public.metra_user_has_station_permission(@user_id, @station_id, @permission_code)",
            connection, transaction);
        command.Parameters.AddWithValue("user_id", userId);
        command.Parameters.AddWithValue("station_id", stationId);
        command.Parameters.AddWithValue("permission_code", permission);
        return await command.ExecuteScalarAsync(cancellationToken) is true;
    }
}

public sealed class LocalPostgresObservationDecisionService : IObservationDecisionService
{
    private readonly string? _connectionString;

    public LocalPostgresObservationDecisionService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<ObservationDecisionOutcome> DecideAsync(
        Guid userId,
        Guid stationId,
        Guid observationId,
        ObservationDecisionRequest request,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (userId == Guid.Empty || stationId == Guid.Empty || observationId == Guid.Empty ||
            request.Decision is not ("approve" or "return_for_correction"))
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(
                IsolationLevel.ReadCommitted, cancellationToken);

            var permission = request.Decision == "approve"
                ? "observation.approve"
                : "observation.return_for_correction";
            await using (var authorization = new NpgsqlCommand(
                "SELECT public.metra_user_has_station_permission(@user_id, @station_id, @permission_code)",
                connection, transaction))
            {
                authorization.Parameters.AddWithValue("user_id", userId);
                authorization.Parameters.AddWithValue("station_id", stationId);
                authorization.Parameters.AddWithValue("permission_code", permission);
                if (await authorization.ExecuteScalarAsync(cancellationToken) is not true)
                    return new(true, false, HttpStatusCode.Forbidden, null);
            }

            string currentStatus;
            Guid submitterUserId;
            await using (var select = new NpgsqlCommand("""
                SELECT status, created_by
                FROM public.metra_observations
                WHERE id = @observation_id AND station_id = @station_id
                FOR UPDATE
                """, connection, transaction))
            {
                select.Parameters.AddWithValue("observation_id", observationId);
                select.Parameters.AddWithValue("station_id", stationId);
                await using var reader = await select.ExecuteReaderAsync(cancellationToken);
                if (!await reader.ReadAsync(cancellationToken))
                    return new(true, false, HttpStatusCode.NotFound, null);
                currentStatus = reader.GetString(0);
                submitterUserId = reader.GetGuid(1);
            }

            // Separation of duties: a submitter cannot approve or return their own observation.
            if (ObservationReviewPolicy.IsSelfReview(submitterUserId, userId))
                return new(true, false, HttpStatusCode.Forbidden, null);

            if (currentStatus != "submitted")
                return new(true, false, HttpStatusCode.Conflict, null);

            var nextStatus = request.Decision == "approve" ? "approved" : "returned";
            await using (var update = new NpgsqlCommand("""
                UPDATE public.metra_observations
                SET status = @status,
                    reviewed_by = @user_id,
                    reviewed_at = statement_timestamp(),
                    review_note = NULLIF(btrim(@note), ''),
                    updated_at = statement_timestamp()
                WHERE id = @observation_id AND station_id = @station_id AND status = 'submitted'
                """, connection, transaction))
            {
                update.Parameters.AddWithValue("status", nextStatus);
                update.Parameters.AddWithValue("user_id", userId);
                update.Parameters.AddWithValue("note", (object?)request.Note ?? DBNull.Value);
                update.Parameters.AddWithValue("observation_id", observationId);
                update.Parameters.AddWithValue("station_id", stationId);
                if (await update.ExecuteNonQueryAsync(cancellationToken) != 1)
                    return new(true, false, HttpStatusCode.Conflict, null);
            }

            await using (var audit = new NpgsqlCommand("""
                INSERT INTO public.metra_observation_audit_events
                    (observation_id, station_id, actor_user_id, event_type,
                     from_status, to_status, note)
                VALUES
                    (@observation_id, @station_id, @user_id, @event_type,
                     'submitted', @status, NULLIF(btrim(@note), ''))
                """, connection, transaction))
            {
                audit.Parameters.AddWithValue("observation_id", observationId);
                audit.Parameters.AddWithValue("station_id", stationId);
                audit.Parameters.AddWithValue("user_id", userId);
                audit.Parameters.AddWithValue("event_type", nextStatus == "approved" ? "approved" : "returned");
                audit.Parameters.AddWithValue("status", nextStatus);
                audit.Parameters.AddWithValue("note", (object?)request.Note ?? DBNull.Value);
                await audit.ExecuteNonQueryAsync(cancellationToken);
            }

            await transaction.CommitAsync(cancellationToken);
            return new(true, true, HttpStatusCode.OK,
                LocalPostgresObservationJson.Element(new
                {
                    id = observationId,
                    status = nextStatus,
                    replayed = false
                }));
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
}

public sealed class LocalPostgresObservationQueueService : IObservationQueueService
{
    private readonly string? _connectionString;

    public LocalPostgresObservationQueueService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetSubmittedAsync(
        Guid actorUserId, Guid stationId, int limit, CancellationToken cancellationToken)
    {
        if (!IsConfigured || actorUserId == Guid.Empty || stationId == Guid.Empty || limit is < 1 or > 100)
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(
                    jsonb_agg(to_jsonb(queue_row) ORDER BY queue_row.observed_at DESC),
                    '[]'::jsonb
                )::text
                FROM (
                    SELECT id, station_id, created_by, observation_type, observed_at,
                           payload, status, submitted_at, created_at
                    FROM public.metra_observations
                    WHERE station_id = @station_id
                      AND status = 'submitted'
                      AND (
                        public.metra_user_has_station_permission(
                            @actor_user_id, @station_id, 'observation.review') IS TRUE
                        OR public.metra_user_has_station_permission(
                            @actor_user_id, @station_id, 'observation.approve') IS TRUE
                        OR public.metra_user_has_station_permission(
                            @actor_user_id, @station_id, 'observation.return_for_correction') IS TRUE
                      )
                    ORDER BY observed_at DESC, id DESC
                    LIMIT @limit
                ) AS queue_row
                """, connection);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("limit", limit);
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
