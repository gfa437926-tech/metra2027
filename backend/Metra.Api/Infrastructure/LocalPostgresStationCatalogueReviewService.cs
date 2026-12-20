using System.Net;
using System.Text.Json;
using Metra.Api.Features.Stations;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Executes the same reviewed station-catalogue decision function used by the
/// Supabase service, directly against the explicitly local metra_local database.
/// PostgreSQL remains the authority for reviewer permissions and state changes.
/// </summary>
public sealed class LocalPostgresStationCatalogueReviewService : IStationCatalogueReviewService
{
    private readonly string? _connectionString;

    public LocalPostgresStationCatalogueReviewService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<StationCatalogueReviewOutcome> DecideAsync(
        Guid stationId,
        Guid actorUserId,
        StationCatalogueReviewRequest request,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);

        if (stationId == Guid.Empty || actorUserId == Guid.Empty ||
            StationCatalogueReviewRequestGuard.GetError(request) is not null)
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT result_status, resulting_status
                FROM public.decide_station_catalogue_review(
                    @station_id,
                    @expected_status,
                    @actor_user_id,
                    @decision,
                    @reason,
                    @occurred_at)
                """, connection)
            {
                CommandTimeout = 5
            };
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("expected_status", request.ExpectedStatus!);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("decision", request.Decision!);
            command.Parameters.AddWithValue("reason", request.Reason!);
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);

            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);

            var resultStatus = reader.GetString(0);
            var resultingStatus = reader.GetString(1);
            if (resultStatus == "not_found")
                return new(true, false, HttpStatusCode.NotFound, null);
            if (resultStatus == "conflict")
                return new(true, false, HttpStatusCode.Conflict, null);
            if (resultStatus == "unauthorized")
                return new(true, false, HttpStatusCode.Forbidden, null);
            if (resultStatus != "success")
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);

            // Match PostgREST's table-function response shape (an array of rows).
            using var document = JsonDocument.Parse(JsonSerializer.Serialize(new[]
            {
                new
                {
                    result_status = resultStatus,
                    resulting_status = resultingStatus
                }
            }));
            return new(true, true, HttpStatusCode.OK, document.RootElement.Clone());
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            // This includes missing EXECUTE privilege and database-side permission
            // denials. Both remain closed; this service never grants privileges.
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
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
