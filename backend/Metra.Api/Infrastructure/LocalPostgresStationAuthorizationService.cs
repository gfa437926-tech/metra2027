using System.Net;
using Metra.Api.Security;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Local PostgreSQL implementation of the existing station permission contract.
/// Station-scoped checks invoke the reviewed database predicate; owner-authority
/// checks evaluate the same active-account, membership, role, and individual-grant
/// conditions directly with parameterized SQL. Missing data or database errors deny.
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

    public Task<bool> HasStationOwnerAuthorityPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default) =>
        EvaluateAsync("""
            SELECT COALESCE(EXISTS (
                SELECT 1
                  FROM public.metra_account_states AS account
                  JOIN public.station_catalogue AS station
                    ON station.id = @station_id
                  JOIN public.meteorological_authorities AS authority
                    ON authority.id = station.owner_authority_id
                   AND authority.country_id = station.country_id
                  JOIN public.countries AS country
                    ON country.id = station.country_id
                  JOIN public.authority_memberships AS membership
                    ON membership.user_id = account.user_id
                   AND membership.authority_id = authority.id
                  JOIN public.metra_role_catalogue AS role
                    ON role.role_code = membership.membership_role_code
                   AND role.is_active = TRUE
                  JOIN public.metra_role_permissions AS role_permission
                    ON role_permission.role_code = role.role_code
                   AND role_permission.permission_code = @permission_code
                  JOIN public.permission_grants AS permission
                    ON permission.user_id = account.user_id
                   AND permission.authority_id = authority.id
                   AND permission.permission_code = @permission_code
                 WHERE account.user_id = @user_id
                   AND account.account_state = 'active'
                   AND station.is_demo = FALSE
                   AND authority.is_active = TRUE
                   AND country.is_active = TRUE
                   AND membership.approval_status = 'approved'
                   AND membership.valid_from <= statement_timestamp()
                   AND (membership.valid_to IS NULL OR membership.valid_to > statement_timestamp())
                   AND permission.approval_status = 'approved'
                   AND permission.revoked_at IS NULL
                   AND permission.valid_from <= statement_timestamp()
                   AND (permission.valid_to IS NULL OR permission.valid_to > statement_timestamp())
            ), FALSE)
            """,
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
