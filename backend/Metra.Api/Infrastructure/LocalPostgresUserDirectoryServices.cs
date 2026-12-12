using System.Text.Json;
using Metra.Api.Features.Users;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Local read-only user directory and station audit projections.
/// Raw audit tables remain inaccessible to the API runtime role.
/// </summary>
public sealed class LocalPostgresStationUserDirectoryService : IStationUserDirectoryService
{
    private readonly string? _connectionString;

    public LocalPostgresStationUserDirectoryService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetUsersAsync(
        Guid stationId, int limit, CancellationToken cancellationToken)
    {
        if (!IsConfigured || stationId == Guid.Empty || limit is < 1 or > 500)
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(jsonb_agg(to_jsonb(user_row) ORDER BY
                    CASE user_row.assignment_status
                        WHEN 'approved' THEN 0
                        WHEN 'pending' THEN 1
                        ELSE 2
                    END,
                    user_row.last_name, user_row.first_name,
                    user_row.valid_from DESC), '[]'::jsonb)::text
                FROM (
                    SELECT
                        profile.user_id,
                        profile.first_name,
                        profile.father_name,
                        profile.last_name,
                        profile.phone,
                        account.account_state,
                        account.state_reason,
                        assignment.id AS assignment_id,
                        assignment.assignment_role_code,
                        assignment.approval_status AS assignment_status,
                        assignment.valid_from,
                        assignment.valid_to,
                        assignment.station_id,
                        role.name_ar AS role_name_ar,
                        role.name_en AS role_name_en
                    FROM public.station_assignments assignment
                    JOIN public.metra_user_profiles profile
                      ON profile.user_id = assignment.user_id
                    LEFT JOIN public.metra_account_states account
                      ON account.user_id = assignment.user_id
                    LEFT JOIN public.metra_role_catalogue role
                      ON role.role_code = assignment.assignment_role_code
                    WHERE assignment.station_id = @station_id
                    ORDER BY
                        CASE assignment.approval_status
                            WHEN 'approved' THEN 0
                            WHEN 'pending' THEN 1
                            ELSE 2
                        END,
                        profile.last_name, profile.first_name,
                        assignment.valid_from DESC
                    LIMIT @limit
                ) AS user_row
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

public sealed class LocalPostgresStationAuditService : IStationAuditService
{
    private readonly string? _connectionString;

    public LocalPostgresStationAuditService(IConfiguration configuration) =>
        _connectionString = LocalPostgresConnectionOptions.TryGetConnectionString(configuration);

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
                SELECT COALESCE(jsonb_agg(audit_row), '[]'::jsonb)::text
                FROM public.get_station_audit_log(@station_id, @limit) AS audit_row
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
