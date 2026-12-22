using Metra.Api.Features.Observations;
using Metra.Api.Features.Auth;
using Metra.Api.Infrastructure;
using System.Net;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.RateLimiting;
using Metra.Api.Security;
using Metra.Api.Features.Stations;
using Metra.Api.Features.Users;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.IdentityModel.Tokens;

var builder = WebApplication.CreateBuilder(args);

// Load machine-protected local trial credentials before selecting the backend.
WindowsTrialSecretConfiguration.LoadInto(builder.Configuration);

// Direct local PostgreSQL is the only operational backend in this build.
// The connection manager can validate external targets separately; it does
// not switch API persistence to a remote host.
var backendMode = BackendModeConfiguration.Apply(builder.Configuration);
var localMode = backendMode == "local";

// Windows deployments run under the Service Control Manager when installed as a service.
// Local mode is deliberately bound to IPv4 loopback only; phone pairing is a separate,
// explicitly authorized future operation and must not expose this bootstrap API to a LAN.
if (OperatingSystem.IsWindows())
    builder.Host.UseWindowsService();

if (localMode)
{
    builder.WebHost.ConfigureKestrel(options =>
        options.Listen(IPAddress.Loopback, 5000));
}

// Register direct PostgreSQL readiness and local identity services.
builder.Services.AddSingleton<ILocalPostgresReadiness, LocalPostgresReadiness>();
builder.Services.AddSingleton<ILocalTokenIssuer, LocalTokenIssuer>();

builder.Services.AddProblemDetails();

builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddFixedWindowLimiter("local-auth", limiter =>
    {
        limiter.PermitLimit = 5;
        limiter.Window = TimeSpan.FromMinutes(1);
        limiter.QueueLimit = 0;
        limiter.AutoReplenishment = true;
    });
});

// Register the local PostgreSQL/Npgsql implementations directly.
builder.Services.AddScoped<IStationAuthorizationService, LocalPostgresStationAuthorizationService>();
builder.Services.AddScoped<IObservationSubmissionService, LocalPostgresObservationSubmissionService>();
builder.Services.AddScoped<IObservationDecisionService, LocalPostgresObservationDecisionService>();
builder.Services.AddScoped<IObservationQueueService, LocalPostgresObservationQueueService>();
builder.Services.AddScoped<IObservationResubmissionService, LocalPostgresObservationResubmissionService>();
builder.Services.AddScoped<IObservationArchiveService, LocalPostgresObservationArchiveService>();
builder.Services.AddScoped<IStationDirectoryService, LocalPostgresStationDirectoryService>();
builder.Services.AddScoped<IStationCatalogueReviewService, LocalPostgresStationCatalogueReviewService>();
builder.Services.AddScoped<IRegistrationReviewService, LocalPostgresRegistrationReviewService>();
builder.Services.AddScoped<IRegistrationSubmissionService, LocalPostgresRegistrationSubmissionService>();
builder.Services.AddScoped<IStationUserDirectoryService, LocalPostgresStationUserDirectoryService>();
builder.Services.AddScoped<IStationAssignmentService, LocalPostgresStationAssignmentService>();
builder.Services.AddScoped<IStationAuditService, LocalPostgresStationAuditService>();
builder.Services.AddScoped<IAuthorityAccessService, LocalPostgresAuthorityAccessService>();
builder.Services.AddOpenApi();

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.RequireHttpsMetadata = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = LocalTokenIssuer.Issuer(builder.Configuration),
            ValidateAudience = true,
            ValidAudience = LocalTokenIssuer.Audience(builder.Configuration),
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = LocalTokenIssuer.SigningKey(builder.Configuration),
            NameClaimType = "sub",
            ClockSkew = TimeSpan.FromSeconds(30)
        };
    });

builder.Services.AddAuthorization(options =>
{
    // All operational endpoints require a verified local METRA token unless explicitly anonymous.
    options.FallbackPolicy = new AuthorizationPolicyBuilder()
        .RequireAuthenticatedUser()
        .Build();
});

builder.Services.AddCors(options =>
{
    options.AddPolicy("MetraClients", policy =>
    {
        var origins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
        if (origins.Length > 0)
        {
            policy.WithOrigins(origins).AllowAnyHeader().AllowAnyMethod();
        }
    });
});

var app = builder.Build();

app.UseExceptionHandler();
app.UseRouting();
// Local credentials and tokens must never be exposed on a LAN interface.
// TestServer has no socket peer address; permit that only in Development.
app.Use(async (context, next) =>
{
    var remoteAddress = context.Connection.RemoteIpAddress;
    if ((remoteAddress is null && !app.Environment.IsDevelopment()) ||
        (remoteAddress is not null && !IPAddress.IsLoopback(remoteAddress)))
    {
        context.Response.StatusCode = StatusCodes.Status404NotFound;
        return;
    }

    await next();
});
app.UseCors("MetraClients");
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.MapLocalAuthenticationEndpoints(backendMode);
app.MapLocalSetupStatusEndpoints(backendMode);

app.MapGet("/api/v1/health/local-postgres", async (
    HttpContext http,
    ILocalPostgresReadiness? postgres,
    ILocalTokenIssuer? localTokens,
    CancellationToken cancellationToken) =>
{
    if (!localMode ||
        http.Connection.RemoteIpAddress is not { } remoteAddress ||
        !IPAddress.IsLoopback(remoteAddress))
        return Results.NotFound();

    if (postgres is null || localTokens is null ||
        !postgres.IsConfigured || !localTokens.IsConfigured ||
        !await postgres.ProbeAsync(cancellationToken) ||
        !await postgres.IsOperationalSchemaReadyAsync(cancellationToken))
        return Results.Problem(
            title: "Local PostgreSQL or local authentication is not configured",
            statusCode: StatusCodes.Status503ServiceUnavailable);

    return Results.Ok(new
    {
        status = "connected",
        database = "metra_local",
        authentication = "configured",
        operationalAuthorization = "station_scoped_fail_closed",
        localObservationPersistence = "enabled",
        localStationDirectory = "read_only",
        localStationUserDirectory = "read_only",
        localStationAudit = "read_only"
    });
})
.AllowAnonymous()
.WithName("GetLocalPostgresHealth");

app.MapObservationValidationEndpoints();
app.MapObservationSubmissionEndpoints();
app.MapObservationDecisionEndpoints();
app.MapObservationQueueEndpoints();
app.MapObservationResubmissionEndpoints();
app.MapObservationArchiveEndpoints();
app.MapStationDirectoryEndpoints();
app.MapStationCatalogueReviewEndpoints();
app.MapRegistrationReviewEndpoints();
app.MapRegistrationSubmissionEndpoints();
app.MapStationUserDirectoryEndpoints();
app.MapStationAuditEndpoints();
app.MapStationAssignmentEndpoints();
app.MapAuthorityAccessEndpoints();

app.MapGet("/api/v1/health", () => Results.Ok(new
{
    status = "healthy",
    service = "metra-api",
    version = "v1"
}))
.AllowAnonymous()
.WithName("GetApiHealth");

// Readiness verifies local PostgreSQL configuration and performs a bounded
// station-catalogue round trip without exposing secrets.
app.MapGet("/api/v1/ready", async (
    IStationAuthorizationService authorization,
    IObservationSubmissionService submission,
    IObservationDecisionService decision,
    IObservationQueueService queue,
    IStationDirectoryService directory,
    IStationCatalogueReviewService stationReview,
    IRegistrationReviewService registrationReview,
    IRegistrationSubmissionService registrationSubmission,
    IStationUserDirectoryService stationUsers,
    IStationAssignmentService stationAssignments,
    IStationAuditService stationAudit,
    IAuthorityAccessService authorityAccess,
    CancellationToken cancellationToken) =>
{
    var configured = authorization.IsConfigured &&
        submission.IsConfigured &&
        decision.IsConfigured &&
        queue.IsConfigured &&
        directory.IsConfigured &&
        stationReview.IsConfigured &&
        registrationReview.IsConfigured &&
        registrationSubmission.IsConfigured &&
        stationUsers.IsConfigured &&
        stationAssignments.IsConfigured &&
        stationAudit.IsConfigured &&
        authorityAccess.IsConfigured;

    if (!configured)
        return Results.Problem(
            title: "API dependencies are not configured",
            statusCode: StatusCodes.Status503ServiceUnavailable);

    // Verify an actual station-catalogue round trip directly against PostgreSQL.
    var probe = await directory.GetStationsAsync(1, 0, null, cancellationToken);
    return probe is not null
        ? Results.Ok(new { status = "ready", service = "metra-api" })
        : Results.Problem(
            title: "PostgreSQL readiness probe failed",
            statusCode: StatusCodes.Status503ServiceUnavailable);
})
.AllowAnonymous()
.WithName("GetApiReadiness");

app.Run();

public partial class Program;
