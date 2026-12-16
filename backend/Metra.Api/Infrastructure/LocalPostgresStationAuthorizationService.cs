using Metra.Api.Security;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Fail-closed station authorization using the reviewed local PostgreSQL predicates.
/// Identity and permission inputs are supplied by the API's trusted authorization layer.
/// </summary>
public sealed class LocalPostgresStationAuthorizationService : IStationAuthorizationService
{
    private readonly string? _connectionString;

    public LocalPostgresStationAuthorizationService(IConfiguration configuration)
    {
        if (LocalPostgresConnectionOptions.TryCreate(configuration, out var options))
            _connectionString = options!.ConnectionString;
    }

    public bool IsConfigured => _connectionString is not null;

    public Task<bool> HasStationPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default) =>
        EvaluateAsync(
            "public.metra_user_has_station_permission",
            userId, stationId, permissionCode, cancellationToken);

    public Task<bool> HasStationOwnerAuthorityPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default) =>
        EvaluateAsync(
            "public.metra_user_has_station_owner_authority_permission",
            userId, stationId, permissionCode, cancellationToken);

    private async Task<bool> EvaluateAsync(
        string predicate, Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken)
    {
        if (!IsConfigured || userId == Guid.Empty || stationId == Guid.Empty ||
            string.IsNullOrWhiteSpace(permissionCode) || permissionCode.Length > 128)
            return false;

        // Predicate names are private constants selected by the two public methods.
        var sql = $"SELECT {predicate}(@user_id, @station_id, @permission_code)";
        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection);
            command.Parameters.AddWithValue("user_id", userId);
            command.Parameters.AddWithValue("station_id", stationId);
            command.Parameters.AddWithValue("permission_code", permissionCode);

            var result = await command.ExecuteScalarAsync(cancellationToken);
            return result is true;
        }
        catch (NpgsqlException)
        {
            // Missing functions, denied EXECUTE, and database failures deny access.
            return false;
        }
        catch (TimeoutException)
        {
            return false;
        }
    }
}
