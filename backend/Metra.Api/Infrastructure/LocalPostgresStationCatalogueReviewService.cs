using System.Data;
using System.Net;
using System.Text.Json;
using Metra.Api.Features.Stations;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Local PostgreSQL implementation of station catalogue review. It uses only
/// the existing local baseline tables and permission predicate; it creates no
/// schema objects and never falls back to Supabase.
/// </summary>
public sealed class LocalPostgresStationCatalogueReviewService
    : IStationCatalogueReviewService
{
    private readonly string? _connectionString;

    public LocalPostgresStationCatalogueReviewService(IConfiguration configuration)
    {
        var raw = configuration["ConnectionStrings:MetraLocal"]
            ?? configuration["METRA_POSTGRES_CONNECTION_STRING"];
        if (string.IsNullOrWhiteSpace(raw))
            return;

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
            if (loopback &&
                string.Equals(candidate.Database, "metra_local", StringComparison.Ordinal) &&
                !string.IsNullOrWhiteSpace(candidate.Username) &&
                !string.IsNullOrWhiteSpace(candidate.Password))
                _connectionString = candidate.ConnectionString;
        }
        catch (ArgumentException)
        {
            _connectionString = null;
        }
    }

    public bool IsConfigured => _connectionString is not null;

    public async Task<StationCatalogueReviewOutcome> DecideAsync(
        Guid stationId,
        Guid actorUserId,
        StationCatalogueReviewRequest request,
        CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        if (!IsConfigured)
            return new(false, false, null, null);

        if (stationId == Guid.Empty || actorUserId == Guid.Empty ||
            StationCatalogueReviewRequestGuard.GetError(request) is not null)
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(
                IsolationLevel.Serializable, cancellationToken);

            string? currentStatus;
            bool isDemo;
            await using (var read = new NpgsqlCommand("""
                SELECT approval_status, is_demo
                FROM public.station_catalogue
                WHERE id = @station_id
                FOR UPDATE
                """, connection, transaction))
            {
                read.Parameters.Add("station_id", NpgsqlDbType.Uuid).Value = stationId;
                await using var reader = await read.ExecuteReaderAsync(cancellationToken);
                if (!await reader.ReadAsync(cancellationToken))
                {
                    await transaction.RollbackAsync(cancellationToken);
                    return new(true, false, HttpStatusCode.NotFound, null);
                }
                currentStatus = reader.GetString(0);
                isDemo = reader.GetBoolean(1);
            }

            if (isDemo)
            {
                await transaction.RollbackAsync(cancellationToken);
                return new(true, false, HttpStatusCode.Forbidden, null);
            }

            await using (var permission = new NpgsqlCommand("""
                SELECT public.metra_user_has_station_owner_authority_permission(
                    @actor_user_id, @station_id, @permission_code
                )
                """, connection, transaction))
            {
                permission.Parameters.Add("actor_user_id", NpgsqlDbType.Uuid).Value = actorUserId;
                permission.Parameters.Add("station_id", NpgsqlDbType.Uuid).Value = stationId;
                permission.Parameters.Add("permission_code", NpgsqlDbType.Text).Value =
                    "stations.catalogue.review";
                if (await permission.ExecuteScalarAsync(cancellationToken) is not true)
                {
                    await transaction.RollbackAsync(cancellationToken);
                    return new(true, false, HttpStatusCode.Forbidden, null);
                }
            }

            if (!string.Equals(currentStatus, request.ExpectedStatus, StringComparison.Ordinal))
            {
                await transaction.RollbackAsync(cancellationToken);
                return new(true, false, HttpStatusCode.Conflict, null);
            }

            DateTime updatedAt;
            await using (var update = new NpgsqlCommand("""
                UPDATE public.station_catalogue
                SET approval_status = @decision,
                    updated_at = clock_timestamp()
                WHERE id = @station_id
                  AND approval_status = @expected_status
                  AND is_demo = false
                RETURNING updated_at
                """, connection, transaction))
            {
                update.Parameters.Add("decision", NpgsqlDbType.Text).Value = request.Decision!;
                update.Parameters.Add("station_id", NpgsqlDbType.Uuid).Value = stationId;
                update.Parameters.Add("expected_status", NpgsqlDbType.Text).Value =
                    request.ExpectedStatus!;
                var value = await update.ExecuteScalarAsync(cancellationToken);
                if (value is not DateTime timestamp)
                {
                    await transaction.RollbackAsync(cancellationToken);
                    return new(true, false, HttpStatusCode.Conflict, null);
                }
                updatedAt = DateTime.SpecifyKind(timestamp, DateTimeKind.Utc);
            }

            long auditId;
            await using (var audit = new NpgsqlCommand("""
                INSERT INTO public.station_audit_log (
                    entity_type, entity_id, action, actor_id, reason,
                    before_data, after_data
                )
                VALUES (
                    'station', @station_id, 'station_catalogue_review',
                    @actor_user_id, @reason,
                    jsonb_build_object('approval_status', @expected_status),
                    jsonb_build_object('approval_status', @decision)
                )
                RETURNING id
                """, connection, transaction))
            {
                audit.Parameters.Add("station_id", NpgsqlDbType.Uuid).Value = stationId;
                audit.Parameters.Add("actor_user_id", NpgsqlDbType.Uuid).Value = actorUserId;
                audit.Parameters.Add("reason", NpgsqlDbType.Text).Value = request.Reason!;
                audit.Parameters.Add("expected_status", NpgsqlDbType.Text).Value =
                    request.ExpectedStatus!;
                audit.Parameters.Add("decision", NpgsqlDbType.Text).Value = request.Decision!;
                var value = await audit.ExecuteScalarAsync(cancellationToken);
                if (value is not long id)
                    throw new NpgsqlException("Station review audit insert returned no identifier.");
                auditId = id;
            }

            await transaction.CommitAsync(cancellationToken);
            using var document = JsonDocument.Parse(JsonSerializer.Serialize(new
            {
                station_id = stationId,
                previous_status = currentStatus,
                approval_status = request.Decision,
                audit_id = auditId,
                updated_at = updatedAt
            }));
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
        catch (PostgresException exception) when (exception.SqlState is "40001" or "40P01")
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
        catch (TaskCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            return new(true, false, HttpStatusCode.ServiceUnavailable, null);
        }
    }
}
