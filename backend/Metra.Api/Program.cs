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

// Backend mode is an explicit isolation boundary. The legacy default remains
// Supabase for existing deployments. Local/unknown modes fail closed until a
// local PostgreSQL observation providers and authentication are registered; other local workflows remain fail-closed.
var backendMode = BackendModeConfiguration.Apply(builder.Configuration);
var localMode = backendMode == "local";

// Register local-only services in every mode so the local endpoints can return
// a controlled 404 when disabled instead of failing dependency resolution.
builder.Services.AddSingleton<ILocalPostgresReadiness, LocalPostgresReadiness>();
builder.Services.AddSingleton<ILocalTokenIssuer, LocalTokenIssuer>();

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

// Never silently select a remote database project. A missing URL must leave
// Supabase-backed services unconfigured and readiness closed (503).
var supabaseUrl = builder.Configuration["Supabase:Url"];
var authority = builder.Configuration["Authentication:Authority"]
    ?? (Uri.TryCreate(supabaseUrl, UriKind.Absolute, out var configuredSupabaseUri) &&
        configuredSupabaseUri.Scheme == Uri.UriSchemeHttps
            ? $"{configuredSupabaseUri.ToString().TrimEnd('/')}/auth/v1"
            : null);
var audience = builder.Configuration["Authentication:Audience"] ?? "authenticated";

builder.Services.AddProblemDetails();
// Bound every server-side Supabase request. A stalled dependency must not
// hold an API request or authorization decision open for HttpClient's 100s default.
static void AddBoundedSupabaseClient(IServiceCollection services, string name) =>
    services.AddHttpClient(name, client => client.Timeout = TimeSpan.FromSeconds(8))
        // Supabase service-role credentials must never be forwarded to a redirect target.
        .ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler
        {
            AllowAutoRedirect = false
        });

AddBoundedSupabaseClient(builder.Services, nameof(SupabaseStationAuthorizationService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseObservationSubmissionService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseObservationDecisionService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseObservationQueueService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseStationDirectoryService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseStationCatalogueReviewService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseRegistrationReviewService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseRegistrationSubmissionService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseStationUserDirectoryService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseStationAuditService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseStationAssignmentService));
AddBoundedSupabaseClient(builder.Services, nameof(SupabaseAuthorityAccessService));

builder.Services.AddScoped<IStationAuthorizationService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresStationAuthorizationService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseStationAuthorizationService>(services));
builder.Services.AddScoped<IObservationSubmissionService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresObservationSubmissionService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseObservationSubmissionService>(services));
builder.Services.AddScoped<IObservationDecisionService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresObservationDecisionService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseObservationDecisionService>(services));
builder.Services.AddScoped<IObservationQueueService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresObservationQueueService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseObservationQueueService>(services));
builder.Services.AddScoped<IStationDirectoryService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresStationDirectoryService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseStationDirectoryService>(services));
builder.Services.AddScoped<IStationAssignmentService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresStationAssignmentService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseStationAssignmentService>(services));
builder.Services.AddScoped<IAuthorityAccessService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresAuthorityAccessService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseAuthorityAccessService>(services));
builder.Services.AddScoped<IStationUserDirectoryService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresStationUserDirectoryService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseStationUserDirectoryService>(services));
builder.Services.AddScoped<IStationAuditService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresStationAuditService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseStationAuditService>(services));
builder.Services.AddScoped<IRegistrationSubmissionService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresRegistrationSubmissionService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseRegistrationSubmissionService>(services));
builder.Services.AddScoped<IRegistrationReviewService>(services => localMode
    ? ActivatorUtilities.CreateInstance<LocalPostgresRegistrationReviewService>(services)
    : ActivatorUtilities.CreateInstance<SupabaseRegistrationReviewService>(services));
builder.Services.AddScoped<IStationCatalogueReviewService, SupabaseStationCatalogueReviewService>();
builder.Services.AddOpenApi();

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.RequireHttpsMetadata = !localMode;
        if (localMode)
        {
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
        }
        else
        {
            options.Authority = authority;
            options.Audience = audience;
            options.TokenValidationParameters = new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidIssuer = authority,
                ValidateAudience = true,
                ValidAudience = audience,
                ValidateLifetime = true,
                ValidateIssuerSigningKey = true,
                NameClaimType = "sub",
                ClockSkew = TimeSpan.FromSeconds(60)
            };
        }
    });

builder.Services.AddAuthorization(options =>
{
    // All operational endpoints require a verified provider token unless explicitly anonymous.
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
if (localMode)
{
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
}
else
{
    app.UseHttpsRedirection();
}
app.UseCors("MetraClients");
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.MapLocalAuthenticationEndpoints(backendMode);

app.MapGet("/api/v1/health/local-postgres", async (
    HttpContext http,
    ILocalPostgresReadiness? postgres,
    ILocalTokenIssuer? localTokens,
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

    var providers = new LocalPostgresOperationalProviders(
        authorization.IsConfigured,
        submission.IsConfigured,
        decision.IsConfigured,
        queue.IsConfigured,
        directory.IsConfigured,
        stationReview.IsConfigured,
        registrationReview.IsConfigured,
        registrationSubmission.IsConfigured,
        stationUsers.IsConfigured,
        stationAssignments.IsConfigured,
        stationAudit.IsConfigured,
        authorityAccess.IsConfigured);

    if (!providers.IsConfigured)
        return Results.Problem(
            title: "Local PostgreSQL is reachable, but one or more required API providers are not configured",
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

// Readiness is separate from liveness: it verifies server configuration and a
// bounded, server-authenticated Supabase catalogue request without exposing secrets.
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

    // Verify an authenticated server-side PostgREST round trip, not merely
    // non-empty environment variables. A schema, credential, or network
    // failure must keep the instance out of service.
    var probe = await directory.GetStationsAsync(1, 0, null, cancellationToken);
    return probe is not null
        ? Results.Ok(new { status = "ready", service = "metra-api" })
        : Results.Problem(
            title: "Supabase readiness probe failed",
            statusCode: StatusCodes.Status503ServiceUnavailable);
})
.AllowAnonymous()
.WithName("GetApiReadiness");

app.Run();

public partial class Program;
