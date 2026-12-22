using System.Data;
using System.Net;
using System.Text.Json;
using Metra.Api.Features.Observations;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Read/submit support for observations returned to their original creator.
/// The row update and append-only resubmission audit event share one transaction.
/// </summary>
public sealed class LocalPostgresObservationResubmissionService : IObservationResubmissionService
{
    private readonly string? _connectionString;

    public LocalPostgresObservationResubmissionService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<ObservationResubmissionOutcome> GetReturnedAsync(
        Guid actorUserId,
        Guid stationId,
        int limit,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (actorUserId == Guid.Empty || stationId == Guid.Empty || limit is < 1 or > 100)
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(
                IsolationLevel.ReadCommitted, cancellationToken);

            if (!await HasRequiredPermissionsAsync(
                    connection, transaction, actorUserId, stationId, cancellationToken))
                return new(true, false, HttpStatusCode.Forbidden, null);

            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(
                    jsonb_agg(to_jsonb(returned_rows)
                        ORDER BY returned_rows.updated_at DESC, returned_rows.id DESC),
                    '[]'::jsonb
                )::text
                FROM (
                    SELECT id, station_id, observation_type, observed_at, payload,
                           status, review_note, created_at, updated_at
                    FROM public.metra_observations
                    WHERE station_id = @station_id
                      AND created_by = @actor_user_id
                      AND status = 'returned'
                      AND public.metra_user_has_station_permission(
                          @actor_user_id, @station_id, 'observation.create') IS TRUE
                      AND public.metra_user_has_station_permission(
                          @actor_user_id, @station_id, 'observation.submit') IS TRUE
                    ORDER BY updated_at DESC, id DESC
                    LIMIT @limit
                ) AS returned_rows
                """, connection, transaction);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("limit", limit);

            var json = await command.ExecuteScalarAsync(cancellationToken) as string;
            if (json is null)
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);

            using var document = JsonDocument.Parse(json);
            var data = document.RootElement.Clone();
            await transaction.CommitAsync(cancellationToken);
            return new(true, true, HttpStatusCode.OK, data);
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

    public async Task<ObservationResubmissionOutcome> ResubmitAsync(
        Guid actorUserId,
        Guid stationId,
        Guid observationId,
        ObservationResubmissionRequest request,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (actorUserId == Guid.Empty || stationId == Guid.Empty || observationId == Guid.Empty ||
            ObservationResubmissionRequestGuard.GetError(request) is not null)
            return new(true, false, HttpStatusCode.BadRequest, null);

        var payloadJson = request.Payload!.Value.GetRawText();
        var observedAtUtc = request.ObservedAt!.Value.ToUniversalTime();

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(
                IsolationLevel.ReadCommitted, cancellationToken);

            if (!await HasRequiredPermissionsAsync(
                    connection, transaction, actorUserId, stationId, cancellationToken))
                return new(true, false, HttpStatusCode.Forbidden, null);

            string currentStatus;
            string currentType;
            string latestEventType;
            Guid? latestEventActor;
            bool samePayload;
            bool sameObservedAt;

            // Restrict the row to the authenticated creator and station before
            // locking it. The permission predicate is repeated in this SELECT.
            await using (var select = new NpgsqlCommand("""
                SELECT observation.observation_type,
                       observation.status,
                       (observation.payload = @payload) AS same_payload,
                       (observation.observed_at = @observed_at) AS same_observed_at,
                       latest_event.event_type,
                       latest_event.actor_user_id
                FROM public.metra_observations AS observation
                LEFT JOIN LATERAL (
                    SELECT event_type, actor_user_id
                    FROM public.metra_observation_audit_events
                    WHERE observation_id = observation.id
                    ORDER BY occurred_at DESC, id DESC
                    LIMIT 1
                ) AS latest_event ON TRUE
                WHERE observation.id = @observation_id
                  AND observation.station_id = @station_id
                  AND observation.created_by = @actor_user_id
                  AND public.metra_user_has_station_permission(
                      @actor_user_id, @station_id, 'observation.create') IS TRUE
                  AND public.metra_user_has_station_permission(
                      @actor_user_id, @station_id, 'observation.submit') IS TRUE
                FOR UPDATE OF observation
                """, connection, transaction))
            {
                select.Parameters.AddWithValue("observation_id", observationId);
                select.Parameters.AddWithValue("station_id", stationId);
                select.Parameters.AddWithValue("actor_user_id", actorUserId);
                select.Parameters.Add("payload", NpgsqlDbType.Jsonb).Value = payloadJson;
                select.Parameters.AddWithValue("observed_at", observedAtUtc);

                await using var reader = await select.ExecuteReaderAsync(cancellationToken);
                if (!await reader.ReadAsync(cancellationToken))
                    return new(true, false, HttpStatusCode.NotFound, null);

                currentType = reader.GetString(0);
                currentStatus = reader.GetString(1);
                samePayload = reader.GetBoolean(2);
                sameObservedAt = reader.GetBoolean(3);
                latestEventType = reader.IsDBNull(4) ? string.Empty : reader.GetString(4);
                latestEventActor = reader.IsDBNull(5) ? null : reader.GetGuid(5);
            }

            if (!string.Equals(currentType, request.ObservationType, StringComparison.Ordinal))
                return new(true, false, HttpStatusCode.Conflict, null);

            // A network retry after the first transaction committed must not
            // create a second audit event or turn a successful result into an
            // ambiguous failure. Only the creator's latest resubmission with
            // the exact same payload/time is treated as an idempotent replay.
            if (currentStatus == "submitted" &&
                latestEventType == "resubmitted" &&
                latestEventActor == actorUserId &&
                samePayload &&
                sameObservedAt)
            {
                await transaction.CommitAsync(cancellationToken);
                return new(true, true, HttpStatusCode.OK,
                    LocalPostgresObservationJson.Element(new
                    {
                        id = observationId,
                        status = "submitted",
                        replayed = true
                    }));
            }

            if (currentStatus != "returned")
                return new(true, false, HttpStatusCode.Conflict, null);

            // The status guard is repeated in the UPDATE so concurrent state
            // changes cannot overwrite a newer reviewer decision.
            await using (var update = new NpgsqlCommand("""
                UPDATE public.metra_observations
                SET payload = @payload,
                    observed_at = @observed_at,
                    status = 'submitted',
                    submitted_at = statement_timestamp(),
                    reviewed_by = NULL,
                    reviewed_at = NULL,
                    review_note = NULL,
                    updated_at = statement_timestamp()
                WHERE id = @observation_id
                  AND station_id = @station_id
                  AND created_by = @actor_user_id
                  AND status = 'returned'
                  AND public.metra_user_has_station_permission(
                      @actor_user_id, @station_id, 'observation.create') IS TRUE
                  AND public.metra_user_has_station_permission(
                      @actor_user_id, @station_id, 'observation.submit') IS TRUE
                """, connection, transaction))
            {
                update.Parameters.Add("payload", NpgsqlDbType.Jsonb).Value = payloadJson;
                update.Parameters.AddWithValue("observed_at", observedAtUtc);
                update.Parameters.AddWithValue("observation_id", observationId);
                update.Parameters.AddWithValue("station_id", stationId);
                update.Parameters.AddWithValue("actor_user_id", actorUserId);

                if (await update.ExecuteNonQueryAsync(cancellationToken) != 1)
                    return new(true, false, HttpStatusCode.Conflict, null);
            }

            await using (var audit = new NpgsqlCommand("""
                INSERT INTO public.metra_observation_audit_events
                    (observation_id, station_id, actor_user_id, event_type,
                     from_status, to_status)
                VALUES
                    (@observation_id, @station_id, @actor_user_id, 'resubmitted',
                     'returned', 'submitted')
                """, connection, transaction))
            {
                audit.Parameters.AddWithValue("observation_id", observationId);
                audit.Parameters.AddWithValue("station_id", stationId);
                audit.Parameters.AddWithValue("actor_user_id", actorUserId);
                await audit.ExecuteNonQueryAsync(cancellationToken);
            }

            await transaction.CommitAsync(cancellationToken);
            return new(true, true, HttpStatusCode.OK,
                LocalPostgresObservationJson.Element(new
                {
                    id = observationId,
                    status = "submitted",
                    replayed = false
                }));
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

    private static async Task<bool> HasRequiredPermissionsAsync(
        NpgsqlConnection connection,
        NpgsqlTransaction transaction,
        Guid actorUserId,
        Guid stationId,
        CancellationToken cancellationToken)
    {
        return await HasPermissionAsync(
                connection, transaction, actorUserId, stationId,
                "observation.create", cancellationToken) &&
            await HasPermissionAsync(
                connection, transaction, actorUserId, stationId,
                "observation.submit", cancellationToken);
    }

    private static async Task<bool> HasPermissionAsync(
        NpgsqlConnection connection,
        NpgsqlTransaction transaction,
        Guid actorUserId,
        Guid stationId,
        string permissionCode,
        CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand(
            "SELECT public.metra_user_has_station_permission(@actor_user_id, @station_id, @permission_code)",
            connection, transaction);
        command.Parameters.AddWithValue("actor_user_id", actorUserId);
        command.Parameters.AddWithValue("station_id", stationId);
        command.Parameters.AddWithValue("permission_code", permissionCode);
        return await command.ExecuteScalarAsync(cancellationToken) is true;
    }
}
