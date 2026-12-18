using System.Net;
using Metra.Api.Security;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Local PostgreSQL implementation of the existing station permission contract.
/// It invokes the reviewed database predicate and never falls back to a permissive
/// application-side interpretation. The database role must already have EXECUTE.
/// </summary>
public sealed class LocalPostgresStationAuthorizationService : IStationAuthorizationService
{
    private readonly string? _connectionString;

    public LocalPostgresStationAuthorizationService(IConfiguration configuration)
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

    public Task<bool> HasStationPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default) =>
        EvaluateAsync(
            "SELECT public.metra_user_has_station_permission(@user_id, @station_id, @permission_code)",
            userId, stationId, permissionCode, cancellationToken);

    // Keep the owner-authority check bound to its separately reviewed SQL
    // predicate. A missing EXECUTE grant, missing function, or database error
    // is denied by EvaluateAsync; no role grants are created or broadened here.
    public Task<bool> HasStationOwnerAuthorityPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default) =>
        EvaluateAsync(
            "SELECT public.metra_user_has_station_owner_authority_permission(@user_id, @station_id, @permission_code)",
            userId, stationId, permissionCode, cancellationToken);

    private async Task<bool> EvaluateAsync(
        string sql, Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured || userId == Guid.Empty || stationId == Guid.Empty ||
            string.IsNullOrWhiteSpace(permissionCode) || permissionCode.Length > 128)
            return false;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection)
            {
                CommandTimeout = 5
            };
            command.Parameters.AddWithValue("user_id", userId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("permission_code", permissionCode);
            var result = await command.ExecuteScalarAsync(cancellationToken);
            return result is true;
        }
        catch (NpgsqlException)
        {
            // Missing function, denied EXECUTE, connection failure, and SQL errors deny.
            return false;
        }
        catch (TimeoutException)
        {
            return false;
        }
    }
}
