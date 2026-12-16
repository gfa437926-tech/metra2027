using Metra.Api.Features.Observations;
using Metra.Api.Security;
using Metra.Api.Features.Stations;
using Metra.Api.Features.Users;
using Metra.Api.Infrastructure;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.IdentityModel.Tokens;

var builder = WebApplication.CreateBuilder(args);

var authority = builder.Configuration["Authentication:Authority"];
var audience = builder.Configuration["Authentication:Audience"] ?? "metra-api";
// The standalone METRA identity provider is not implemented yet. Keep readiness closed.
const bool LocalAuthenticationProviderImplemented = false;

builder.Services.AddProblemDetails();
builder.Services.AddScoped<IStationAuthorizationService, LocalPostgresStationAuthorizationService>();
builder.Services.AddScoped<IObservationSubmissionService, LocalPostgresObservationSubmissionService>();
builder.Services.AddScoped<IObservationDecisionService, LocalPostgresObservationDecisionService>();
builder.Services.AddScoped<IObservationQueueService, LocalPostgresObservationQueueService>();
builder.Services.AddScoped<IStationDirectoryService, LocalPostgresStationDirectoryService>();
builder.Services.AddScoped<IStationAssignmentService, LocalPostgresStationAssignmentService>();
builder.Services.AddScoped<IAuthorityAccessService, LocalPostgresAuthorityAccessService>();
builder.Services.AddScoped<IStationUserDirectoryService, LocalPostgresStationUserDirectoryService>();
builder.Services.AddScoped<IStationAuditService, LocalPostgresStationAuditService>();
builder.Services.AddScoped<IRegistrationSubmissionService, LocalPostgresRegistrationSubmissionService>();
builder.Services.AddScoped<IRegistrationReviewService, LocalPostgresRegistrationReviewService>();
builder.Services.AddScoped<IStationCatalogueReviewService, LocalPostgresStationCatalogueReviewService>();
builder.Services.AddOpenApi();

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.Authority = authority;
        options.Audience = audience;
        options.RequireHttpsMetadata = true;
        options.MapInboundClaims = false;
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
    });

builder.Services.AddAuthorization(options =>
{
    // All endpoints require a valid authenticated access token unless explicitly anonymous.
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
app.UseHttpsRedirection();
app.UseCors("MetraClients");
app.UseAuthentication();
app.UseAuthorization();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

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

// Readiness remains fail-closed until every dependency has moved to local PostgreSQL.
// The station-directory probe now exercises the local PostgreSQL connection.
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
    var configured = LocalAuthenticationProviderImplemented &&
        string.Equals(builder.Configuration["Authentication:Provider"], "MetraLocal", StringComparison.OrdinalIgnoreCase) &&
        !string.IsNullOrWhiteSpace(builder.Configuration["Authentication:SigningKey"]) &&
        authorization.IsConfigured &&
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

    // Verify a real local PostgreSQL round trip only after standalone authentication is implemented.
    var probe = await directory.GetStationsAsync(1, 0, null, cancellationToken);
    return probe is not null
        ? Results.Ok(new { status = "ready", service = "metra-api" })
        : Results.Problem(
            title: "Local PostgreSQL readiness probe failed",
            statusCode: StatusCodes.Status503ServiceUnavailable);
})
.AllowAnonymous()
.WithName("GetApiReadiness");

app.Run();

public partial class Program;
