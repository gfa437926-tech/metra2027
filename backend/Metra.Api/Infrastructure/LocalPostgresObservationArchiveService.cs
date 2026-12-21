using System.Text.Json;
using Metra.Api.Features.Observations;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Reads only already-approved observations from the existing local PostgreSQL
/// operational table. It does not create an archive table or alter source data.
/// </summary>
public sealed class LocalPostgresObservationArchiveService : IObservationArchiveService
{
    private readonly string? _connectionString;

    public LocalPostgresObservationArchiveService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<ObservationArchiveReadResult<ObservationArchivePageDto>> ListAsync(
        Guid actorUserId,
        Guid stationId,
        DateTimeOffset? fromUtc,
        DateTimeOffset? toUtc,
        string? observationType,
        int limit,
        string? cursor,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured || actorUserId == Guid.Empty || stationId == Guid.Empty || limit is < 1 or > 100 ||
            ObservationArchiveRequestGuard.GetListError(
                stationId, fromUtc, toUtc, observationType, limit, cursor) is not null)
            return ObservationArchiveReadResult<ObservationArchivePageDto>.Unavailable();

        ObservationArchiveCursorValue? decodedCursor = null;
        if (cursor is not null)
        {
            if (!ObservationArchiveCursor.TryDecode(cursor, out var parsed))
                return ObservationArchiveReadResult<ObservationArchivePageDto>.Unavailable();
            decodedCursor = parsed;
        }

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(
                """
                SELECT id, station_id, observation_type, observed_at, created_at, payload::text
                FROM public.metra_observations
                WHERE public.metra_user_has_station_permission(
                        @actor_user_id, @station_id, 'observation.review') IS TRUE
                  AND station_id = @station_id
                  AND status = 'approved'
                  AND (@from_utc IS NULL OR observed_at >= @from_utc)
                  AND (@to_utc IS NULL OR observed_at < @to_utc)
                  AND (@observation_type IS NULL OR observation_type = @observation_type)
                  AND (
                    @cursor_observed_at IS NULL OR
                    (observed_at, id) < (@cursor_observed_at, @cursor_id)
                  )
                ORDER BY observed_at DESC, id DESC
                LIMIT @take
                """,
                connection)
            {
                CommandTimeout = 5
            };

            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.Add("from_utc", NpgsqlDbType.TimestampTz).Value =
                fromUtc is null ? DBNull.Value : fromUtc.Value.UtcDateTime;
            command.Parameters.Add("to_utc", NpgsqlDbType.TimestampTz).Value =
                toUtc is null ? DBNull.Value : toUtc.Value.UtcDateTime;
            command.Parameters.Add("observation_type", NpgsqlDbType.Text).Value =
                (object?)observationType ?? DBNull.Value;
            command.Parameters.Add("cursor_observed_at", NpgsqlDbType.TimestampTz).Value =
                decodedCursor is null ? DBNull.Value : decodedCursor.Value.ObservedAtUtc;
            command.Parameters.Add("cursor_id", NpgsqlDbType.Uuid).Value =
                decodedCursor is null ? DBNull.Value : decodedCursor.Value.Id;
            command.Parameters.AddWithValue("take", limit + 1);

            var items = new List<ObservationArchiveItemDto>(limit + 1);
            await using (var reader = await command.ExecuteReaderAsync(cancellationToken))
            {
                while (await reader.ReadAsync(cancellationToken))
                {
                    var id = reader.GetGuid(0);
                    var station = reader.GetGuid(1);
                    var observationTypeValue = reader.GetString(2);
                    var observedAt = DateTime.SpecifyKind(reader.GetDateTime(3), DateTimeKind.Utc);
                    var createdAt = DateTime.SpecifyKind(reader.GetDateTime(4), DateTimeKind.Utc);
                    using var payloadDocument = JsonDocument.Parse(reader.GetString(5));
                    var payload = payloadDocument.RootElement.Clone();

                    items.Add(new ObservationArchiveItemDto(
                        id.ToString("D"),
                        station.ToString("D"),
                        observationTypeValue,
                        observedAt,
                        createdAt,
                        "metra_local_postgresql",
                        "public.metra_observations",
                        id.ToString("D"),
                        payload));
                }
            }

            var hasMore = items.Count > limit;
            if (hasMore)
                items.RemoveAt(items.Count - 1);

            var nextCursor = hasMore && items.Count > 0
                ? ObservationArchiveCursor.Encode(
                    items[^1].ObservedAtUtc,
                    Guid.Parse(items[^1].Id))
                : null;

            return ObservationArchiveReadResult<ObservationArchivePageDto>.Success(
                new ObservationArchivePageDto(items, hasMore, nextCursor));
        }
        catch (NpgsqlException)
        {
            return ObservationArchiveReadResult<ObservationArchivePageDto>.Unavailable();
        }
        catch (JsonException)
        {
            return ObservationArchiveReadResult<ObservationArchivePageDto>.Unavailable();
        }
        catch (TimeoutException)
        {
            return ObservationArchiveReadResult<ObservationArchivePageDto>.Unavailable();
        }
    }

    public async Task<ObservationArchiveReadResult<ObservationArchiveItemDto>> GetAsync(
        Guid actorUserId,
        Guid stationId,
        Guid observationId,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured || actorUserId == Guid.Empty || stationId == Guid.Empty || observationId == Guid.Empty)
            return ObservationArchiveReadResult<ObservationArchiveItemDto>.Unavailable();

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(
                """
                SELECT id, station_id, observation_type, observed_at, created_at, payload::text
                FROM public.metra_observations
                WHERE public.metra_user_has_station_permission(
                        @actor_user_id, @station_id, 'observation.review') IS TRUE
                  AND id = @observation_id
                  AND station_id = @station_id
                  AND status = 'approved'
                LIMIT 1
                """,
                connection)
            {
                CommandTimeout = 5
            };
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("observation_id", observationId);
            command.Parameters.AddWithValue("station_id", stationId);

            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
                return ObservationArchiveReadResult<ObservationArchiveItemDto>.Success(null);

            var id = reader.GetGuid(0);
            var station = reader.GetGuid(1);
            var observationTypeValue = reader.GetString(2);
            var observedAt = DateTime.SpecifyKind(reader.GetDateTime(3), DateTimeKind.Utc);
            var createdAt = DateTime.SpecifyKind(reader.GetDateTime(4), DateTimeKind.Utc);
            using var payloadDocument = JsonDocument.Parse(reader.GetString(5));
            var payload = payloadDocument.RootElement.Clone();

            return ObservationArchiveReadResult<ObservationArchiveItemDto>.Success(
                new ObservationArchiveItemDto(
                    id.ToString("D"),
                    station.ToString("D"),
                    observationTypeValue,
                    observedAt,
                    createdAt,
                    "metra_local_postgresql",
                    "public.metra_observations",
                    id.ToString("D"),
                    payload));
        }
        catch (NpgsqlException)
        {
            return ObservationArchiveReadResult<ObservationArchiveItemDto>.Unavailable();
        }
        catch (JsonException)
        {
            return ObservationArchiveReadResult<ObservationArchiveItemDto>.Unavailable();
        }
        catch (TimeoutException)
        {
            return ObservationArchiveReadResult<ObservationArchiveItemDto>.Unavailable();
        }
    }
}
