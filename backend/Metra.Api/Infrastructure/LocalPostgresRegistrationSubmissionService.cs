using System.Net;
using System.Text.Json;
using Metra.Api.Features.Users;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Direct local PostgreSQL implementation of self-registration. The authenticated
/// subject is supplied by the API; the client cannot choose another user ID.
/// </summary>
public sealed class LocalPostgresRegistrationSubmissionService : IRegistrationSubmissionService
{
    private readonly string? _connectionString;

    public LocalPostgresRegistrationSubmissionService(IConfiguration configuration) =>
        _connectionString = (LocalPostgresConnectionOptions.TryCreate(configuration, out var options) ? options!.ConnectionString : null);

    public bool IsConfigured => _connectionString is not null;

    public async Task<JsonElement?> GetRequestableRolesAsync(CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT COALESCE(
                    jsonb_agg(jsonb_build_object(
                        'role_code', role_code,
                        'name_ar', name_ar,
                        'name_en', name_en
                    ) ORDER BY role_code),
                    '[]'::jsonb
                )::text
                FROM public.metra_role_catalogue
                WHERE is_active = true AND is_requestable = true
                """, connection);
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

    public async Task<JsonElement?> GetStatusAsync(Guid userId, CancellationToken cancellationToken)
    {
        if (!IsConfigured || userId == Guid.Empty)
            return null;

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("""
                SELECT jsonb_build_object(
                    'account_state', account.account_state,
                    'state_reason', account.state_reason,
                    'request_id', latest.id,
                    'request_status', latest.status,
                    'submitted_at', latest.submitted_at,
                    'review_note', latest.review_note
                )::text
                FROM (SELECT @user_id::uuid AS user_id) caller
                LEFT JOIN public.metra_account_states account
                  ON account.user_id = caller.user_id
                LEFT JOIN LATERAL (
                    SELECT request.id, request.status, request.submitted_at, request.review_note
                    FROM public.registration_requests request
                    WHERE request.user_id = caller.user_id
                    ORDER BY request.submitted_at DESC, request.id DESC
                    LIMIT 1
                ) latest ON true
                """, connection);
            command.Parameters.AddWithValue("user_id", userId);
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

    public async Task<RegistrationSubmissionOutcome> SubmitAsync(
        Guid userId, RegistrationSubmissionRequest request, CancellationToken cancellationToken)
    {
        if (!IsConfigured)
            return new(false, false, null, null);
        if (userId == Guid.Empty || request.StationId is null ||
            request.StationId == Guid.Empty || request.RoleCode is null ||
            request.IdempotencyKey is null || request.FirstName is null ||
            request.FatherName is null || request.LastName is null ||
            request.TermsVersion != RegistrationSubmissionRequestGuard.TermsVersion)
            return new(true, false, HttpStatusCode.BadRequest, null);

        try
        {
            await using var connection = new NpgsqlConnection(_connectionString);
            await connection.OpenAsync(cancellationToken);
            await using var transaction = await connection.BeginTransactionAsync(cancellationToken);

            // An exact replay returns the original request; reusing a key for a
            // different payload is a conflict and never overwrites user data.
            await using (var replay = new NpgsqlCommand("""
                SELECT request.id, request.requested_station_id, request.requested_role_code,
                       request.phone_snapshot, request.terms_version,
                       profile.first_name, profile.father_name, profile.last_name
                FROM public.registration_requests request
                JOIN public.metra_user_profiles profile ON profile.user_id = request.user_id
                WHERE request.user_id = @user_id AND request.idempotency_key = @idempotency_key
                FOR UPDATE
                """, connection, transaction))
            {
                replay.Parameters.AddWithValue("user_id", userId);
                replay.Parameters.AddWithValue("idempotency_key", request.IdempotencyKey);
                await using var reader = await replay.ExecuteReaderAsync(cancellationToken);
                if (await reader.ReadAsync(cancellationToken))
                {
                    var sameRequest =
                        reader.GetGuid(1) == request.StationId.Value &&
                        string.Equals(reader.GetString(2), request.RoleCode, StringComparison.Ordinal) &&
                        (reader.IsDBNull(3) ? null : reader.GetString(3)) == request.Phone &&
                        reader.GetString(4) == request.TermsVersion &&
                        reader.GetString(5) == request.FirstName &&
                        reader.GetString(6) == request.FatherName &&
                        reader.GetString(7) == request.LastName;
                    var requestId = reader.GetGuid(0);
                    await reader.DisposeAsync();
                    await transaction.CommitAsync(cancellationToken);
                    return sameRequest
                        ? Outcome("already_created", userId, requestId)
                        : Outcome("conflict", userId, requestId);
                }
            }

            await using (var station = new NpgsqlCommand("""
                SELECT EXISTS (
                    SELECT 1
                    FROM public.station_catalogue s
                    JOIN public.meteorological_authorities a
                      ON a.id = s.owner_authority_id AND a.country_id = s.country_id
                    JOIN public.countries c ON c.id = s.country_id
                    WHERE s.id = @station_id
                      AND s.approval_status = 'approved'
                      AND s.operational_status = 'active'
                      AND s.is_demo = false
                      AND a.is_active = true
                      AND c.is_active = true
                )
                """, connection, transaction))
            {
                station.Parameters.AddWithValue("station_id", request.StationId.Value);
                if (await station.ExecuteScalarAsync(cancellationToken) is not true)
                    return Outcome("station_not_available", userId, null);
            }

            await using (var role = new NpgsqlCommand("""
                SELECT EXISTS (
                    SELECT 1 FROM public.metra_role_catalogue
                    WHERE role_code = @role_code AND is_active = true AND is_requestable = true
                )
                """, connection, transaction))
            {
                role.Parameters.AddWithValue("role_code", request.RoleCode);
                if (await role.ExecuteScalarAsync(cancellationToken) is not true)
                    return Outcome("role_not_requestable", userId, null);
            }

            await using (var existingAccount = new NpgsqlCommand("""
                SELECT account_state FROM public.metra_account_states
                WHERE user_id = @user_id FOR UPDATE
                """, connection, transaction))
            {
                existingAccount.Parameters.AddWithValue("user_id", userId);
                var accountState = await existingAccount.ExecuteScalarAsync(cancellationToken) as string;
                if (accountState == "active")
                    return Outcome("auth_user_already_linked", userId, null);
                if (accountState is not null)
                {
                    var pending = await HasPendingRequestAsync(connection, transaction, userId, cancellationToken);
                    return Outcome(pending ? "existing_pending" : "auth_user_already_linked", userId, null);
                }
            }

            await using (var profile = new NpgsqlCommand("""
                INSERT INTO public.metra_user_profiles
                    (user_id, first_name, father_name, last_name, phone)
                VALUES (@user_id, @first_name, @father_name, @last_name, @phone)
                ON CONFLICT (user_id) DO NOTHING
                """, connection, transaction))
            {
                profile.Parameters.AddWithValue("user_id", userId);
                profile.Parameters.AddWithValue("first_name", request.FirstName);
                profile.Parameters.AddWithValue("father_name", request.FatherName);
                profile.Parameters.AddWithValue("last_name", request.LastName);
                profile.Parameters.AddWithValue("phone", (object?)request.Phone ?? DBNull.Value);
                if (await profile.ExecuteNonQueryAsync(cancellationToken) != 1)
                    return Outcome("auth_user_already_linked", userId, null);
            }

            await using (var account = new NpgsqlCommand("""
                INSERT INTO public.metra_account_states(user_id, account_state, state_reason)
                VALUES (@user_id, 'pending', 'registration_submitted')
                ON CONFLICT (user_id) DO NOTHING
                """, connection, transaction))
            {
                account.Parameters.AddWithValue("user_id", userId);
                if (await account.ExecuteNonQueryAsync(cancellationToken) != 1)
                    return Outcome("auth_user_already_linked", userId, null);
            }

            Guid registrationId;
            await using (var insert = new NpgsqlCommand("""
                INSERT INTO public.registration_requests
                    (user_id, requested_station_id, requested_role_code, status,
                     phone_snapshot, terms_version, submitted_at, idempotency_key)
                VALUES
                    (@user_id, @station_id, @role_code, 'pending_station_approval',
                     @phone, @terms_version, statement_timestamp(), @idempotency_key)
                RETURNING id
                """, connection, transaction))
            {
                insert.Parameters.AddWithValue("user_id", userId);
                insert.Parameters.AddWithValue("station_id", request.StationId.Value);
                insert.Parameters.AddWithValue("role_code", request.RoleCode);
                insert.Parameters.AddWithValue("phone", (object?)request.Phone ?? DBNull.Value);
                insert.Parameters.AddWithValue("terms_version", request.TermsVersion);
                insert.Parameters.AddWithValue("idempotency_key", request.IdempotencyKey);
                registrationId = (Guid)(await insert.ExecuteScalarAsync(cancellationToken)
                    ?? throw new NpgsqlException("Registration insert returned no identifier."));
            }

            await using (var audit = new NpgsqlCommand("""
                INSERT INTO public.registration_audit_events
                    (request_id, user_id, actor_user_id, event_type, terms_version)
                VALUES
                    (@request_id, @user_id, @user_id, 'registration_submitted', @terms_version)
                """, connection, transaction))
            {
                audit.Parameters.AddWithValue("request_id", registrationId);
                audit.Parameters.AddWithValue("user_id", userId);
                audit.Parameters.AddWithValue("terms_version", request.TermsVersion);
                await audit.ExecuteNonQueryAsync(cancellationToken);
            }

            await transaction.CommitAsync(cancellationToken);
            return Outcome("created", userId, registrationId);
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

    private static async Task<bool> HasPendingRequestAsync(
        NpgsqlConnection connection, NpgsqlTransaction transaction,
        Guid userId, CancellationToken cancellationToken)
    {
        await using var command = new NpgsqlCommand("""
            SELECT EXISTS (
                SELECT 1 FROM public.registration_requests
                WHERE user_id = @user_id
                  AND status IN ('pending_station_approval','pending_system_approval')
            )
            """, connection, transaction);
        command.Parameters.AddWithValue("user_id", userId);
        return await command.ExecuteScalarAsync(cancellationToken) is true;
    }

    private static RegistrationSubmissionOutcome Outcome(
        string result, Guid userId, Guid? requestId)
    {
        var data = JsonDocument.Parse(JsonSerializer.Serialize(new
        {
            result_status = result,
            account_id = userId,
            request_id = requestId
        }));
        var element = data.RootElement.Clone();
        data.Dispose();
        return new(true, true, HttpStatusCode.OK, element);
    }
}
