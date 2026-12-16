using System.Text.Json;
using Npgsql;

namespace Metra.Api.Infrastructure;

public interface IAccountAccessContextService
{
    bool IsConfigured { get; }
    Task<JsonElement?> GetAsync(Guid userId, CancellationToken cancellationToken = default);
}

/// <summary>
/// Read-only projection of the authenticated user's currently effective
/// authority and station scopes. This mirrors the predicates used by the
/// permission functions; it never grants access and every operation is still
/// re-authorized by its own API endpoint.
/// </summary>
public sealed class LocalPostgresAccountAccessContextService : IAccountAccessContextService
{
    private readonly string? _connectionString;

    public LocalPostgresAccountAccessContextService(IConfiguration configuration)
    {
        if (LocalPostgresConnectionOptions.TryCreate(configuration, out var options))
            _connectionString = options!.ConnectionString;
    }

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetAsync(
        Guid userId, CancellationToken cancellationToken = default)
    {
        if (!IsConfigured || userId == Guid.Empty)
            return null;

        const string sql = """
            SELECT jsonb_build_object(
              'account_state', account.account_state,
              'authority_scopes',
                CASE WHEN account.account_state = 'active' THEN COALESCE((
                  SELECT jsonb_agg(
                    jsonb_build_object(
                      'authority_id', membership.authority_id,
                      'role_code', membership.membership_role_code,
                      'permissions', COALESCE((
                        SELECT jsonb_agg(DISTINCT role_permission.permission_code
                                         ORDER BY role_permission.permission_code)
                        FROM public.metra_role_permissions role_permission
                        JOIN public.permission_grants grant_row
                          ON grant_row.user_id = account.user_id
                         AND grant_row.authority_id = membership.authority_id
                         AND grant_row.permission_code = role_permission.permission_code
                         AND grant_row.approval_status = 'approved'
                         AND grant_row.revoked_at IS NULL
                         AND grant_row.valid_from <= statement_timestamp()
                         AND (grant_row.valid_to IS NULL OR grant_row.valid_to > statement_timestamp())
                        WHERE role_permission.role_code = membership.membership_role_code
                      ), '[]'::jsonb)
                    )
                    ORDER BY membership.authority_id
                  )
                  FROM public.authority_memberships membership
                  JOIN public.metra_role_catalogue role
                    ON role.role_code = membership.membership_role_code
                   AND role.is_active
                  JOIN public.meteorological_authorities authority
                    ON authority.id = membership.authority_id
                   AND authority.is_active
                  WHERE membership.user_id = account.user_id
                    AND membership.approval_status = 'approved'
                    AND membership.valid_from <= statement_timestamp()
                    AND (membership.valid_to IS NULL OR membership.valid_to > statement_timestamp())
                ), '[]'::jsonb) ELSE '[]'::jsonb END,
              'station_scopes',
                CASE WHEN account.account_state = 'active' THEN COALESCE((
                  SELECT jsonb_agg(
                    jsonb_build_object(
                      'station_id', station.id,
                      'station_code', station.local_station_code,
                      'station_name_ar', station.name_ar,
                      'station_type', station.station_type,
                      'authority_id', station.owner_authority_id,
                      'role_code', assignment.assignment_role_code,
                      'permissions', COALESCE((
                        SELECT jsonb_agg(DISTINCT role_permission.permission_code
                                         ORDER BY role_permission.permission_code)
                        FROM public.metra_role_permissions role_permission
                        JOIN public.permission_grants grant_row
                          ON grant_row.user_id = account.user_id
                         AND grant_row.authority_id = station.owner_authority_id
                         AND grant_row.permission_code = role_permission.permission_code
                         AND grant_row.approval_status = 'approved'
                         AND grant_row.revoked_at IS NULL
                         AND grant_row.valid_from <= statement_timestamp()
                         AND (grant_row.valid_to IS NULL OR grant_row.valid_to > statement_timestamp())
                        WHERE role_permission.role_code = assignment.assignment_role_code
                      ), '[]'::jsonb)
                    )
                    ORDER BY station.local_station_code
                  )
                  FROM public.station_assignments assignment
                  JOIN public.authority_memberships membership
                    ON membership.user_id = assignment.user_id
                   AND membership.authority_id = assignment.authority_id
                   AND membership.approval_status = 'approved'
                   AND membership.valid_from <= statement_timestamp()
                   AND (membership.valid_to IS NULL OR membership.valid_to > statement_timestamp())
                  JOIN public.metra_role_catalogue role
                    ON role.role_code = assignment.assignment_role_code
                   AND role.is_active
                  JOIN public.station_catalogue station
                    ON station.id = assignment.station_id
                   AND station.owner_authority_id = assignment.authority_id
                   AND station.approval_status = 'approved'
                   AND station.operational_status = 'active'
                   AND station.is_demo = false
                  JOIN public.meteorological_authorities authority
                    ON authority.id = station.owner_authority_id
                   AND authority.is_active
                  WHERE assignment.user_id = account.user_id
                    AND assignment.approval_status = 'approved'
                    AND assignment.valid_from <= statement_timestamp()
                    AND (assignment.valid_to IS NULL OR assignment.valid_to > statement_timestamp())
                ), '[]'::jsonb) ELSE '[]'::jsonb END
            )::text
            FROM public.metra_account_states account
            WHERE account.user_id = @user_id
            """;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection);
            command.Parameters.AddWithValue("user_id", userId);
            var value = await command.ExecuteScalarAsync(cancellationToken);
            if (value is not string json)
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
