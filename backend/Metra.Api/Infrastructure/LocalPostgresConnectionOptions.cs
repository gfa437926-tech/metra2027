using System.Net;
using Npgsql;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Validates the development database boundary for the local METRA trial.
/// The API accepts only a loopback PostgreSQL endpoint and the dedicated
/// metra_local database. Production/network deployments require a separately
/// reviewed configuration policy; credentials must never be shipped to clients.
/// </summary>
public sealed class LocalPostgresConnectionOptions
{
    public const string DatabaseName = "metra_local";
    private const int ConnectionTimeoutSeconds = 5;
    private const int CommandTimeoutSeconds = 10;

    private LocalPostgresConnectionOptions(string connectionString) =>
        ConnectionString = connectionString;

    /// <summary>The validated connection string. Keep this value server-side.</summary>
    public string ConnectionString { get; }

    public static bool TryCreate(IConfiguration configuration, out LocalPostgresConnectionOptions? options)
    {
        ArgumentNullException.ThrowIfNull(configuration);
        options = null;

        var raw = configuration.GetConnectionString("MetraLocal")
            ?? configuration["METRA_POSTGRES_CONNECTION_STRING"];
        if (string.IsNullOrWhiteSpace(raw))
            return false;

        try
        {
            var candidate = new NpgsqlConnectionStringBuilder(raw)
            {
                Timeout = ConnectionTimeoutSeconds,
                CommandTimeout = CommandTimeoutSeconds,
                Pooling = true,
                MaxPoolSize = 10,
                IncludeErrorDetail = false
            };

            var host = candidate.Host?.Trim() ?? string.Empty;
            var isLoopback = string.Equals(host, "localhost", StringComparison.OrdinalIgnoreCase)
                || (IPAddress.TryParse(host, out var address) && IPAddress.IsLoopback(address));

            if (!isLoopback
                || !string.Equals(candidate.Database, DatabaseName, StringComparison.Ordinal)
                || string.IsNullOrWhiteSpace(candidate.Username)
                || string.IsNullOrWhiteSpace(candidate.Password))
                return false;

            options = new LocalPostgresConnectionOptions(candidate.ConnectionString);
            return true;
        }
        catch (ArgumentException)
        {
            return false;
        }
    }
}
