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
            SELECT public.get_metra_account_access_context(@user_id)::text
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
