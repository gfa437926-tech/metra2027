using System.Net;
using System.Security.Cryptography;
using System.Text;
using Npgsql;

var builder = WebApplication.CreateBuilder(args);
builder.Services.ConfigureHttpJsonOptions(options =>
{
    options.SerializerOptions.PropertyNamingPolicy = System.Text.Json.JsonNamingPolicy.CamelCase;
});

builder.Services.AddHttpClient("ApiHostAgent", client => client.Timeout = TimeSpan.FromSeconds(10))
    .ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler { AllowAutoRedirect = false });

var app = builder.Build();
app.Use(async (context, next) =>
{
    context.Response.Headers["Cache-Control"] = "no-store";
    context.Response.Headers["X-Content-Type-Options"] = "nosniff";
    context.Response.Headers["X-Frame-Options"] = "DENY";
    context.Response.Headers["Content-Security-Policy"] = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'";
    await next();
});
app.UseDefaultFiles();
app.UseStaticFiles();

app.MapGet("/health", () => Results.Ok(new { status = "healthy", service = "metra-connection-manager" }));

app.MapPost("/api/manager/v1/api-host/validate", async (
    HttpContext context,
    IConfiguration configuration,
    IHttpClientFactory clients,
    CancellationToken cancellationToken) =>
{
    if (!IsAuthorized(context)) return Results.Unauthorized();
    var baseUrl = configuration["ApiHostAgent:BaseUrl"];
    if (!Uri.TryCreate(baseUrl, UriKind.Absolute, out var agentUri) ||
        (agentUri.Scheme != Uri.UriSchemeHttps && agentUri.Scheme != Uri.UriSchemeHttp) ||
        !string.IsNullOrEmpty(agentUri.UserInfo) || !string.IsNullOrEmpty(agentUri.Query) ||
        !string.IsNullOrEmpty(agentUri.Fragment) || agentUri.AbsolutePath != "/")
        return Results.Problem(statusCode: 503, title: "API host agent endpoint is not configured safely.");
    var allowedHosts = configuration.GetSection("ApiHostAgent:AllowedHosts").Get<string[]>() ?? [];
    if (!allowedHosts.Contains(agentUri.IdnHost, StringComparer.OrdinalIgnoreCase))
        return Results.Problem(statusCode: 503, title: "API host agent host is not allow-listed.");
    var loopback = IPAddress.TryParse(agentUri.Host, out var address) && IPAddress.IsLoopback(address);
    if (agentUri.Scheme != Uri.UriSchemeHttps &&
        !(loopback && configuration.GetValue<bool>("ApiHostAgent:AllowLoopbackHttp")))
        return Results.Problem(statusCode: 503, title: "API host agent must use HTTPS.");
    var token = Environment.GetEnvironmentVariable("METRA_API_HOST_AGENT_TOKEN");
    if (string.IsNullOrWhiteSpace(token) || token.Length < 32)
        return Results.Problem(statusCode: 503, title: "API host agent credential is unavailable.");
    try
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, new Uri(agentUri, "/api/agent/v1/database/validate"));
        request.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", token);
        using var response = await clients.CreateClient("ApiHostAgent").SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellationToken);
        if (!response.IsSuccessStatusCode)
            return Results.Problem(statusCode: 503, title: "API host database validation failed.");
        await using var stream = await response.Content.ReadAsStreamAsync(cancellationToken);
        using var document = await System.Text.Json.JsonDocument.ParseAsync(stream, cancellationToken: cancellationToken);
        var root = document.RootElement;
        if (!root.TryGetProperty("status", out var status) || status.GetString() != "reachable" ||
            !root.TryGetProperty("postgresVersionNumber", out var version) || !version.TryGetInt32(out var versionNumber) ||
            !root.TryGetProperty("database", out var database) || database.ValueKind != System.Text.Json.JsonValueKind.String)
            return Results.Problem(statusCode: 503, title: "API host agent returned an invalid response.");
        return Results.Ok(new { status = "reachable", source = "metra-api-host", database = database.GetString(), postgresVersionNumber = versionNumber, validatedAtUtc = DateTimeOffset.UtcNow });
    }
    catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { throw; }
    catch (Exception exception) when (exception is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException)
    {
        return Results.Problem(statusCode: 503, title: "API host agent is unavailable.");
    }
});
app.MapGet("/api/manager/v1/targets", (HttpContext context, IConfiguration configuration) =>
{
    if (!IsAuthorized(context)) return Results.Unauthorized();
    var targets = ReadTargets(configuration);
    return Results.Ok(new
    {
        items = targets.Select(target => new
        {
            target.Id,
            target.DisplayName,
            target.AllowLoopbackInsecure
        })
    });
});

app.MapPost("/api/manager/v1/targets/{targetId}/validate", async (
    string targetId,
    HttpContext context,
    IConfiguration configuration,
    CancellationToken cancellationToken) =>
{
    if (!IsAuthorized(context)) return Results.Unauthorized();

    var target = ReadTargets(configuration).SingleOrDefault(
        item => string.Equals(item.Id, targetId, StringComparison.Ordinal));
    if (target is null) return Results.NotFound(new { error = "target_not_found" });

    if (string.IsNullOrWhiteSpace(target.ConnectionStringEnvironmentVariable) ||
        !IsSafeEnvironmentVariableName(target.ConnectionStringEnvironmentVariable))
        return Results.Problem(statusCode: 503, title: "Target secret reference is not configured.");

    var rawConnectionString = Environment.GetEnvironmentVariable(target.ConnectionStringEnvironmentVariable);
    if (string.IsNullOrWhiteSpace(rawConnectionString))
        return Results.Problem(statusCode: 503, title: "Target secret is unavailable.");

    try
    {
        var connection = new NpgsqlConnectionStringBuilder(rawConnectionString)
        {
            Timeout = 5,
            CommandTimeout = 5,
            Pooling = false,
            ApplicationName = "METRA Connection Manager"
        };

        var isLoopback = IPAddress.TryParse(connection.Host, out var address) &&
                         IPAddress.IsLoopback(address);
        if (isLoopback)
        {
            if (!target.AllowLoopbackInsecure)
                return Results.Problem(statusCode: 400, title: "Loopback target is not enabled for this profile.");
        }
        else if (connection.SslMode != SslMode.VerifyFull)
        {
            return Results.Problem(statusCode: 400, title: "Hosted database targets must use TLS certificate and hostname verification.");
        }

        await using var db = new NpgsqlConnection(connection.ConnectionString);
        await db.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(
            "SELECT 1, current_setting('server_version_num')::integer", db)
        {
            CommandTimeout = 5
        };
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        if (!await reader.ReadAsync(cancellationToken) || reader.GetInt32(0) != 1)
            return Results.Problem(statusCode: 503, title: "Database validation did not return the expected result.");

        return Results.Ok(new
        {
            targetId = target.Id,
            status = "reachable",
            postgresVersionNumber = reader.GetInt32(1),
            validatedAtUtc = DateTimeOffset.UtcNow
        });
    }
    catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
    {
        throw;
    }
    catch (Exception exception) when (exception is NpgsqlException or ArgumentException or InvalidOperationException)
    {
        // Deliberately do not return or log connection strings, hostnames, usernames, or provider errors.
        return Results.Problem(statusCode: 503, title: "Database target validation failed.");
    }
});

app.Run();

static bool IsAuthorized(HttpContext context)
{
    var expected = Environment.GetEnvironmentVariable("METRA_CONNECTION_MANAGER_ADMIN_TOKEN");
    if (string.IsNullOrWhiteSpace(expected) || expected.Length < 32)
        return false;

    var header = context.Request.Headers.Authorization.ToString();
    const string prefix = "Bearer ";
    if (!header.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
        return false;

    var supplied = header[prefix.Length..].Trim();
    if (supplied.Length == 0) return false;

    var expectedBytes = Encoding.UTF8.GetBytes(expected);
    var suppliedBytes = Encoding.UTF8.GetBytes(supplied);
    return expectedBytes.Length == suppliedBytes.Length &&
           CryptographicOperations.FixedTimeEquals(expectedBytes, suppliedBytes);
}

static bool IsSafeEnvironmentVariableName(string value) =>
    value.Length is > 0 and <= 128 &&
    value.All(character => char.IsAsciiLetterOrDigit(character) || character == '_');

static IReadOnlyList<TargetDefinition> ReadTargets(IConfiguration configuration)
{
    var targets = configuration.GetSection("ConnectionManager:Targets")
        .Get<List<TargetDefinition>>() ?? [];
    return targets
        .Where(target => !string.IsNullOrWhiteSpace(target.Id) &&
                         target.Id.Length <= 64 &&
                         target.Id.All(character => char.IsAsciiLetterOrDigit(character) || character is '-' or '_') &&
                         !string.IsNullOrWhiteSpace(target.DisplayName) &&
                         target.DisplayName.Length <= 100)
        .GroupBy(target => target.Id, StringComparer.Ordinal)
        .Where(group => group.Count() == 1)
        .Select(group => group.Single())
        .ToArray();
}

public sealed class TargetDefinition
{
    public string Id { get; set; } = "";
    public string DisplayName { get; set; } = "";
    public string ConnectionStringEnvironmentVariable { get; set; } = "";
    public bool AllowLoopbackInsecure { get; set; }
}

public partial class Program { }
