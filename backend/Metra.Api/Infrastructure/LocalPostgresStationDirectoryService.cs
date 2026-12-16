using System.Text.Json;
using Metra.Api.Features.Stations;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// PostgreSQL-backed, read-only station directory.
/// Connection settings are validated centrally and remain server-side.
/// </summary>
public sealed class LocalPostgresStationDirectoryService : IStationDirectoryService
{
    private readonly string? _connectionString;

    public LocalPostgresStationDirectoryService(IConfiguration configuration)
    {
        if (LocalPostgresConnectionOptions.TryCreate(configuration, out var options))
            _connectionString = options!.ConnectionString;
    }

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetStationsAsync(
        int limit, int offset, string? stationType, CancellationToken cancellationToken)
    {
        if (!IsConfigured || limit is < 1 or > 500 || offset < 0 ||
            stationType is not (null or "classic" or "automatic" or "synoptic"))
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(
                    jsonb_agg(to_jsonb(station_row) ORDER BY station_row.name_ar, station_row.id),
                    '[]'::jsonb
                )::text
                FROM (
                    SELECT
                        station.id,
                        station.local_station_code,
                        station.wmo_station_id,
                        station.name_ar,
                        station.name_en,
                        station.station_type,
                        station.operational_status,
                        station.approval_status,
                        station.is_demo,
                        station.elevation_m,
                        COALESCE((
                            SELECT jsonb_agg(jsonb_build_object(
                                'latitude', coordinate.latitude,
                                'longitude', coordinate.longitude,
                                'coordinate_source', coordinate.coordinate_source,
                                'accuracy_m', coordinate.accuracy_m
                            ) ORDER BY coordinate.valid_from DESC)
                            FROM public.station_coordinates coordinate
                            WHERE coordinate.station_id = station.id
                              AND coordinate.valid_to IS NULL
                        ), '[]'::jsonb) AS station_coordinates
                    FROM public.station_catalogue station
                    WHERE station.is_demo = false
                      AND (@station_type IS NULL OR station.station_type = @station_type)
                    ORDER BY station.name_ar, station.id
                    LIMIT @limit OFFSET @offset
                ) AS station_row
                """, connection);
            command.Parameters.Add("station_type", NpgsqlDbType.Text).Value =
                (object?)stationType ?? DBNull.Value;
            command.Parameters.AddWithValue("limit", limit);
            command.Parameters.AddWithValue("offset", offset);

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
