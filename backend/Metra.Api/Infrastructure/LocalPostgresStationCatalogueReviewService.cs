using System.Data;
using System.Net;
using System.Text.Json;
using Metra.Api.Features.Stations;
using Npgsql;
using NpgsqlTypes;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Local PostgreSQL station-catalogue review. Authorization, state transition,
/// and append-only audit insertion execute in one transaction.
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
            await using var transaction = await connection.BeginTransactionAsync(
                IsolationLevel.ReadCommitted, cancellationToken);

            string beforeJson;
            Guid authorityId;
            string currentStatus;

            await using (var station = new NpgsqlCommand("""
                SELECT station.approval_status, station.owner_authority_id,
                       to_jsonb(station)::text
                  FROM public.station_catalogue AS station
                  JOIN public.meteorological_authorities AS authority
                    ON authority.id = station.owner_authority_id
                   AND authority.country_id = station.country_id
                  JOIN public.countries AS country
                    ON country.id = station.country_id
                 WHERE station.id = @station_id
                   AND station.is_demo = FALSE
                   AND authority.is_active = TRUE
                   AND country.is_active = TRUE
                 FOR UPDATE OF station
                 FOR SHARE OF authority, country
                """, connection, transaction))
            {
                station.Parameters.AddWithValue("station_id", stationId);
                await using var reader = await station.ExecuteReaderAsync(cancellationToken);
                if (!await reader.ReadAsync(cancellationToken))
                    return new(true, false, HttpStatusCode.NotFound, null);

                currentStatus = reader.GetString(0);
                authorityId = reader.GetGuid(1);
                beforeJson = reader.GetString(2);
            }

            if (!string.Equals(currentStatus, "pending", StringComparison.Ordinal))
                return new(true, false, HttpStatusCode.Conflict, null);

            if (!await HasActiveAccountAsync(connection, transaction, actorUserId, cancellationToken) ||
                !await HasReviewMembershipAsync(connection, transaction, actorUserId, authorityId, cancellationToken) ||
                !await HasReviewGrantAsync(connection, transaction, actorUserId, cancellationToken))
                return new(true, false, HttpStatusCode.Forbidden, null);

            string? afterJson;
            await using (var update = new NpgsqlCommand("""
                UPDATE public.station_catalogue
                   SET approval_status = @decision,
                       updated_at = clock_timestamp()
                 WHERE id = @station_id
                   AND approval_status = 'pending'
                RETURNING to_jsonb(station_catalogue)::text
                """, connection, transaction))
            {
                update.Parameters.AddWithValue("decision", request.Decision!);
                update.Parameters.AddWithValue("station_id", stationId);
                afterJson = await update.ExecuteScalarAsync(cancellationToken) as string;
            }

            if (afterJson is null)
                return new(true, false, HttpStatusCode.Conflict, null);

            await using (var audit = new NpgsqlCommand("""
                INSERT INTO public.station_audit_log
                    (entity_type, entity_id, action, actor_id, reason,
                     before_data, after_data, occurred_at)
                VALUES
                    ('station', @station_id, @action, @actor_user_id, @reason,
                     @before_data, @after_data, clock_timestamp())
                """, connection, transaction))
            {
                audit.Parameters.AddWithValue("station_id", stationId);
                audit.Parameters.AddWithValue("action", "catalogue_review_" + request.Decision);
                audit.Parameters.AddWithValue("actor_user_id", actorUserId);
                audit.Parameters.AddWithValue("reason", request.Reason!);
                audit.Parameters.Add("before_data", NpgsqlDbType.Jsonb).Value = beforeJson;
                audit.Parameters.Add("after_data", NpgsqlDbType.Jsonb).Value = afterJson;
                await audit.ExecuteNonQueryAsync(cancellationToken);
            }

            await transaction.CommitAsync(cancellationToken);
            using var result = JsonDocument.Parse(JsonSerializer.Serialize(new
            {
                result_status = "updated",
                resulting_status = request.Decision
            }));
            return new(true, true, HttpStatusCode.OK, result.RootElement.Clone());
        }
        catch (PostgresException exception) when (exception.SqlState == "42501")
        {
            return new(true, false, HttpStatusCode.Forbidden, null);
        }
        catch (PostgresException exception) when (exception.SqlState == "22023")
        {
            return new(true, false, HttpStatusCode.BadRequest, null);
        }
        catch (PostgresException exception) when (exception.SqlState is "40001" or "40P01")
        {
            return new(true, false, HttpStatusCode.Conflict, null);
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

    private static async Task<bool> HasActiveAccountAsync(
        NpgsqlConnection connection, NpgsqlTransaction transaction,
        Guid actorUserId, CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand("""
            SELECT 1
              FROM public.metra_account_states
             WHERE user_id = @actor_user_id
               AND account_state = 'active'
             FOR SHARE
            """, connection, transaction);
        command.Parameters.AddWithValue("actor_user_id", actorUserId);
        return await command.ExecuteScalarAsync(cancellationToken) is not null;
    }

    private static async Task<bool> HasReviewMembershipAsync(
        NpgsqlConnection connection, NpgsqlTransaction transaction,
        Guid actorUserId, Guid authorityId, CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand("""
            SELECT membership.id
              FROM public.authority_memberships AS membership
              JOIN public.metra_role_catalogue AS role
                ON role.role_code = membership.membership_role_code
               AND role.is_active = TRUE
              JOIN public.metra_role_permissions AS role_permission
                ON role_permission.role_code = role.role_code
               AND role_permission.permission_code = 'stations.catalogue.review'
             WHERE membership.user_id = @actor_user_id
               AND membership.authority_id = @authority_id
               AND membership.approval_status = 'approved'
               AND membership.valid_from <= statement_timestamp()
               AND (membership.valid_to IS NULL OR membership.valid_to > statement_timestamp())
             LIMIT 1
             FOR SHARE OF membership, role, role_permission
            """, connection, transaction);
        command.Parameters.AddWithValue("actor_user_id", actorUserId);
        command.Parameters.AddWithValue("authority_id", authorityId);
        return await command.ExecuteScalarAsync(cancellationToken) is not null;
    }

    private static async Task<bool> HasReviewGrantAsync(
        NpgsqlConnection connection, NpgsqlTransaction transaction,
        Guid actorUserId, CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand("""
            SELECT id
              FROM public.permission_grants
             WHERE user_id = @actor_user_id
               AND permission_code = 'stations.catalogue.review'
               AND approval_status = 'approved'
               AND revoked_at IS NULL
               AND valid_from <= statement_timestamp()
               AND (valid_to IS NULL OR valid_to > statement_timestamp())
             LIMIT 1
             FOR SHARE
            """, connection, transaction);
        command.Parameters.AddWithValue("actor_user_id", actorUserId);
        return await command.ExecuteScalarAsync(cancellationToken) is not null;
    }
}
