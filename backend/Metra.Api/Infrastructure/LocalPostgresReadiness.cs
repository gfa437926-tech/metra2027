using System.Net;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Connectivity and schema checks against the explicitly local METRA database.
/// This service never creates databases, schemas, tables, or migrations.
/// </summary>
public interface ILocalPostgresReadiness
{
    bool IsConfigured { get; }
    Task<bool> ProbeAsync(CancellationToken cancellationToken);
    Task<bool> IsOperationalSchemaReadyAsync(CancellationToken cancellationToken);
    Task<bool> IsActiveAccountAsync(Guid userId, CancellationToken cancellationToken);
}

public sealed class LocalPostgresReadiness : ILocalPostgresReadiness
{
    private readonly NpgsqlConnectionStringBuilder? _connection;

    public LocalPostgresReadiness(IConfiguration configuration)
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
            if (!loopback ||
                !string.Equals(candidate.Database, "metra_local", StringComparison.Ordinal) ||
                string.IsNullOrWhiteSpace(candidate.Username) ||
                string.IsNullOrWhiteSpace(candidate.Password))
                return;

            _connection = candidate;
        }
        catch (ArgumentException)
        {
            _connection = null;
        }
    }

    public bool IsConfigured => _connection is not null;

    public async Task<bool> ProbeAsync(CancellationToken cancellationToken)
    {
        if (_connection is null)
            return false;

        try
        {
            await using var connection = new NpgsqlConnection(_connection.ConnectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("SELECT 1", connection)
            {
                CommandTimeout = 5
            };
            var result = await command.ExecuteScalarAsync(cancellationToken);
            return result is int value && value == 1;
        }
        catch (NpgsqlException)
        {
            return false;
        }
        catch (TimeoutException)
        {
            return false;
        }
    }

    public async Task<bool> IsOperationalSchemaReadyAsync(CancellationToken cancellationToken)
    {
        if (_connection is null)
            return false;

        try
        {
            await using var connection = new NpgsqlConnection(_connection.ConnectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT
                    current_database() = 'metra_local'
                    AND to_regclass('public.countries') IS NOT NULL
                    AND to_regclass('public.meteorological_authorities') IS NOT NULL
                    AND to_regclass('public.metra_account_states') IS NOT NULL
                    AND to_regclass('public.metra_role_catalogue') IS NOT NULL
                    AND to_regclass('public.metra_role_permissions') IS NOT NULL
                    AND to_regclass('public.station_catalogue') IS NOT NULL
                    AND to_regclass('public.station_coordinates') IS NOT NULL
                    AND to_regclass('public.authority_memberships') IS NOT NULL
                    AND to_regclass('public.station_assignments') IS NOT NULL
                    AND to_regclass('public.permission_grants') IS NOT NULL
                    AND to_regclass('public.metra_user_profiles') IS NOT NULL
                    AND to_regclass('public.registration_requests') IS NOT NULL
                    AND to_regclass('public.registration_audit_events') IS NOT NULL
                    AND to_regclass('public.metra_observations') IS NOT NULL
                    AND to_regclass('public.metra_observation_audit_events') IS NOT NULL
                    AND to_regprocedure('public.metra_user_has_station_permission(uuid,uuid,text)') IS NOT NULL
                    AND to_regprocedure('public.metra_user_has_station_owner_authority_permission(uuid,uuid,text)') IS NOT NULL
                    AND to_regprocedure('public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamp with time zone)') IS NOT NULL
                    AND has_function_privilege(current_user, 'public.metra_user_has_station_owner_authority_permission(uuid,uuid,text)', 'EXECUTE')
                    AND has_function_privilege(current_user, 'public.decide_station_catalogue_review(uuid,text,uuid,text,text,timestamp with time zone)', 'EXECUTE')
                    AND to_regprocedure('public.get_station_audit_log(uuid,integer)') IS NOT NULL
                    AND to_regprocedure('public.get_station_registration_queue(uuid,text,integer)') IS NOT NULL
                    AND to_regprocedure('public.get_station_registration_audit(uuid,integer)') IS NOT NULL
                    AND to_regprocedure('public.get_station_system_registration_queue(uuid,text,integer,uuid)') IS NOT NULL
                    AND to_regprocedure('public.get_station_system_registration_audit(uuid,integer,uuid)') IS NOT NULL
                    AND to_regprocedure('public.decide_metra_registration_for_station(uuid,uuid,text,uuid,text,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.request_station_assignment(uuid,uuid,text,uuid,text,timestamptz,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.decide_station_assignment(uuid,uuid,text,uuid,text,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.revoke_station_assignment(uuid,uuid,uuid,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.request_authority_membership(uuid,uuid,text,uuid,text,timestamptz,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.decide_authority_membership(uuid,uuid,uuid,text,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.revoke_authority_membership(uuid,uuid,uuid,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.request_authority_permission_grant(uuid,uuid,text,text,timestamptz,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.decide_authority_permission_grant(uuid,uuid,uuid,text,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.revoke_authority_permission_grant(uuid,uuid,uuid,text,timestamptz)') IS NOT NULL
                    AND to_regprocedure('public.get_authority_catalogue()') IS NOT NULL
                    AND to_regprocedure('public.get_authority_membership_roles(uuid)') IS NOT NULL
                    AND to_regprocedure('public.get_authority_permission_options(uuid,uuid)') IS NOT NULL
                    AND to_regprocedure('public.get_authority_access_audit(uuid,uuid,integer)') IS NOT NULL
                    AND to_regprocedure('public.get_authority_access_queue(uuid,text,uuid,integer)') IS NOT NULL
                """, connection)
            {
                CommandTimeout = 5
            };
            return await command.ExecuteScalarAsync(cancellationToken) is true;
        }
        catch (NpgsqlException)
        {
            return false;
        }
        catch (TimeoutException)
        {
            return false;
        }
    }

    public async Task<bool> IsActiveAccountAsync(Guid userId, CancellationToken cancellationToken)
    {
        if (_connection is null || userId == Guid.Empty)
            return false;

        try
        {
            await using var connection = new NpgsqlConnection(_connection.ConnectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand(
                "SELECT EXISTS (SELECT 1 FROM public.metra_account_states WHERE user_id = @user_id AND account_state = 'active')",
                connection)
            {
                CommandTimeout = 5
            };
            command.Parameters.AddWithValue("user_id", userId);
            var result = await command.ExecuteScalarAsync(cancellationToken);
            return result is true;
        }
        catch (NpgsqlException)
        {
            return false;
        }
        catch (TimeoutException)
        {
            return false;
        }
    }
}
