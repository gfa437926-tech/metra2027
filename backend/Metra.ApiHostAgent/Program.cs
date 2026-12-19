using System.Net;
using System.Security.Cryptography;
using System.Text;
using Npgsql;

var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();

app.Use(async (context, next) =>
{
    context.Response.Headers["Cache-Control"] = "no-store";
    context.Response.Headers["X-Content-Type-Options"] = "nosniff";
    context.Response.Headers["X-Frame-Options"] = "DENY";
    await next();
});

app.MapGet("/health", () => Results.Ok(new
{
    status = "healthy",
    service = "metra-api-host-agent"
}));

app.MapPost("/api/agent/v1/database/validate", async (
    HttpContext context,
    IConfiguration configuration,
    CancellationToken cancellationToken) =>
{
    if (!IsAuthorized(context))
        return Results.Unauthorized();

    var variableName = configuration["ApiHostAgent:DatabaseConnectionStringEnvironmentVariable"]
        ?? "METRA_POSTGRES_CONNECTION_STRING";
    if (!IsSafeEnvironmentVariableName(variableName))
        return Results.Problem(statusCode: 503, title: "Database secret reference is invalid.");

    var raw = Environment.GetEnvironmentVariable(variableName);
    if (string.IsNullOrWhiteSpace(raw))
        return Results.Problem(statusCode: 503, title: "API host database secret is unavailable.");

    try
    {
        var connection = new NpgsqlConnectionStringBuilder(raw)
        {
            Timeout = 5,
            CommandTimeout = 5,
            Pooling = false,
            ApplicationName = "METRA API Host Agent"
        };
        var loopback = IPAddress.TryParse(connection.Host, out var address) &&
                       IPAddress.IsLoopback(address);
        var allowLoopback = configuration.GetValue<bool>("ApiHostAgent:AllowLoopbackInsecure");
        if (loopback)
        {
            if (!allowLoopback)
                return Results.Problem(statusCode: 400, title: "Loopback database is not enabled for this agent profile.");
        }
        else if (connection.SslMode != SslMode.VerifyFull)
        {
            return Results.Problem(statusCode: 400, title: "Hosted database must use verified TLS.");
        }

        await using var db = new NpgsqlConnection(connection.ConnectionString);
        await db.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(
            "SELECT 1, current_setting('server_version_num')::integer, current_database()", db)
        {
            CommandTimeout = 5
        };
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken) || reader.GetInt32(0) != 1)
            return Results.Problem(statusCode: 503, title: "API host database validation failed.");

        return Results.Ok(new
        {
            status = "reachable",
            postgresVersionNumber = reader.GetInt32(1),
            database = reader.GetString(2),
            validatedAtUtc = DateTimeOffset.UtcNow
        });
    }
    catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
    {
        throw;
    }
    catch (Exception exception) when (exception is NpgsqlException or ArgumentException or InvalidOperationException)
    {
        // Never expose provider exceptions, endpoint details, or connection secrets.
        return Results.Problem(statusCode: 503, title: "API host database validation failed.");
    }
});

app.Run();

static bool IsAuthorized(HttpContext context)
{
    var expected = Environment.GetEnvironmentVariable("METRA_API_HOST_AGENT_TOKEN");
    if (string.IsNullOrWhiteSpace(expected) || expected.Length < 32)
        return false;

    var header = context.Request.Headers.Authorization.ToString();
    const string prefix = "Bearer ";
    if (!header.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
        return false;

    var supplied = header[prefix.Length..].Trim();
    var expectedBytes = Encoding.UTF8.GetBytes(expected);
    var suppliedBytes = Encoding.UTF8.GetBytes(supplied);
    return suppliedBytes.Length > 0 &&
           expectedBytes.Length == suppliedBytes.Length &&
           CryptographicOperations.FixedTimeEquals(expectedBytes, suppliedBytes);
}

static bool IsSafeEnvironmentVariableName(string value) =>
    value.Length is > 0 and <= 128 &&
    value.All(character => char.IsAsciiLetterOrDigit(character) || character == '_');

public partial class Program { }
