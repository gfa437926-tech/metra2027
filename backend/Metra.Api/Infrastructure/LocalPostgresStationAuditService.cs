using System.Text.Json;
using Metra.Api.Features.Users;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>Read-only local PostgreSQL station audit projection.</summary>
public sealed class LocalPostgresStationAuditService : IStationAuditService
{
    private readonly string? _connectionString;

    public LocalPostgresStationAuditService(IConfiguration configuration)
    {
        if (LocalPostgresConnectionOptions.TryCreate(configuration, out var options))
            _connectionString = options!.ConnectionString;
    }

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetAuditAsync(
        Guid stationId, int limit, CancellationToken cancellationToken)
    {
        if (!IsConfigured || stationId == Guid.Empty || limit is < 1 or > 250)
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(jsonb_agg(event), '[]'::jsonb)::text
                FROM public.get_station_audit_log(@station_id, @limit) AS audit_events(event)
                """, connection);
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
