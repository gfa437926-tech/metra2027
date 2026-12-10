using System.Net;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Connectivity-only probe for the explicitly local METRA database.
/// It never creates databases, schemas, tables, or migrations.
/// </summary>
public interface ILocalPostgresReadiness
{
    bool IsConfigured { get; }
    Task<bool> ProbeAsync(CancellationToken cancellationToken);
    Task<bool> IsActiveAccountAsync(Guid userId, CancellationToken cancellationToken);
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

            // Local mode must never silently connect to a remote database.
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
}
