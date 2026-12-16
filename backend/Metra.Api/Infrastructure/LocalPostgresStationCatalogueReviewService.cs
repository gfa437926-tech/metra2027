using System.Net;
using System.Text.Json;
using Metra.Api.Features.Stations;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Executes the local, transactional station catalogue review function.
/// The database function performs owner-authority authorization and append-only audit.
/// </summary>
public sealed class LocalPostgresStationCatalogueReviewService : IStationCatalogueReviewService
{
    private readonly string? _connectionString;

    public LocalPostgresStationCatalogueReviewService(IConfiguration configuration)
    {
        if (LocalPostgresConnectionOptions.TryCreate(configuration, out var options))
            _connectionString = options!.ConnectionString;
    }

    public bool IsConfigured => _connectionString is not null;

    public async Task<StationCatalogueReviewOutcome> DecideAsync(
        Guid stationId, Guid actorUserId, StationCatalogueReviewRequest request,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (stationId == Guid.Empty || actorUserId == Guid.Empty ||
            request.ExpectedStatus != "pending" ||
            request.Decision is not ("approved" or "rejected" or "changes_requested") ||
            string.IsNullOrWhiteSpace(request.Reason) ||
            request.Reason != request.Reason.Trim() ||
            request.Reason.Length is < 5 or > 2000 ||
            request.Reason.Any(char.IsControl))
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT result_status, resulting_status
                FROM public.decide_station_catalogue_review(
                    @station_id, @expected_status, @actor_user_id,
                    @decision, @reason, @occurred_at
                )
                """, connection);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("expected_status", request.ExpectedStatus);
            command.Parameters.AddWithValue("actor_user_id", actorUserId);
            command.Parameters.AddWithValue("decision", request.Decision);
            command.Parameters.AddWithValue("reason", request.Reason);
            command.Parameters.AddWithValue("occurred_at", DateTimeOffset.UtcNow);

            await using var reader = await command.ExecuteReaderAsync(cancellationToken);
            if (!await reader.ReadAsync(cancellationToken))
                return new(true, false, HttpStatusCode.ServiceUnavailable, null);

            using var document = JsonDocument.Parse(JsonSerializer.Serialize(new
            {
                result_status = reader.GetString(0),
                resulting_status = reader.GetString(1)
            }));
            return new(true, true, HttpStatusCode.OK, document.RootElement.Clone());
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "P0002")
        {
            return new(true, false, HttpStatusCode.NotFound, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "40001")
        {
            return new(true, false, HttpStatusCode.Conflict, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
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
}
