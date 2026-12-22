using System.Net;
using System.Security.Claims;
using System.Text;
using System.Text.Json;
using Metra.Api.Security;

namespace Metra.Api.Features.Observations;

public sealed record ObservationResubmissionRequest(
    string? ObservationType,
    DateTimeOffset? ObservedAt,
    JsonElement? Payload);

public sealed record ObservationResubmissionOutcome(
    bool IsConfigured,
    bool Succeeded,
    HttpStatusCode? StatusCode,
    JsonElement? Data);

public interface IObservationResubmissionService
{
    bool IsConfigured { get; }

    Task<ObservationResubmissionOutcome> ResubmitAsync(
        Guid actorUserId,
        Guid stationId,
        Guid observationId,
        ObservationResubmissionRequest request,
        CancellationToken cancellationToken);

    Task<ObservationResubmissionOutcome> GetReturnedAsync(
        Guid actorUserId,
        Guid stationId,
        int limit,
        CancellationToken cancellationToken);
}

public static class ObservationResubmissionRequestGuard
{
    public static string? GetError(ObservationResubmissionRequest? request)
    {
        if (request is null)
            return "invalid_observation_payload";

        // Reuse the same payload shape, UTF-8 size, duplicate-key and domain
        // validation contracts as an initial submission. The idempotency key
        // is synthetic here and is never written or changed by a resubmission.
        var submission = new ObservationSubmissionRequest(
            "resubmission-validation",
            request.ObservationType,
            request.ObservedAt,
            request.Payload,
            Submit: true);

        return ObservationSubmissionRequestGuard.GetError(submission)
            ?? ObservationSubmissionDomainValidator.GetError(submission);
    }
}

public static class ObservationResubmissionEndpoints
{
    public static IEndpointRouteBuilder MapObservationResubmissionEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet(
            "/api/v1/stations/{stationId:guid}/observations/returned",
            async (
                Guid stationId,
                int? limit,
                HttpContext http,
                IObservationResubmissionService service,
                CancellationToken cancellationToken) =>
            {
                if (!Guid.TryParse(http.User.FindFirstValue("sub"), out var actorUserId))
                    return Results.Unauthorized();

                if (stationId == Guid.Empty || limit is < 1 or > 100)
                    return Results.BadRequest(new { error = "invalid_returned_observation_query" });

                if (!service.IsConfigured)
                    return Results.Problem(
                        title: "Returned observation service unavailable",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                var result = await service.GetReturnedAsync(
                    actorUserId, stationId, limit ?? 50, cancellationToken);

                if (!result.Succeeded)
                {
                    if (result.StatusCode == HttpStatusCode.Forbidden)
                        return Results.Forbid();
                    return Results.Problem(
                        title: "Returned observation read failed",
                        statusCode: StatusCodes.Status503ServiceUnavailable);
                }

                return Results.Ok(result.Data);
            })
            .RequireStationPermission("observation.create")
            .WithTags("Observations")
            .WithName("GetMyReturnedStationObservations");

        endpoints.MapPost(
            "/api/v1/stations/{stationId:guid}/observations/{observationId:guid}/resubmit",
            async (
                Guid stationId,
                Guid observationId,
                ObservationResubmissionRequest? request,
                HttpContext http,
                IObservationResubmissionService service,
                CancellationToken cancellationToken) =>
            {
                if (!Guid.TryParse(http.User.FindFirstValue("sub"), out var actorUserId))
                    return Results.Unauthorized();

                if (stationId == Guid.Empty || observationId == Guid.Empty)
                    return Results.BadRequest(new { error = "invalid_observation_scope" });

                var validationError = ObservationResubmissionRequestGuard.GetError(request);
                if (validationError is not null)
                    return Results.BadRequest(new { error = validationError });

                if (!service.IsConfigured)
                    return Results.Problem(
                        title: "Observation resubmission service unavailable",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                var result = await service.ResubmitAsync(
                    actorUserId, stationId, observationId, request!, cancellationToken);

                if (!result.Succeeded)
                {
                    if (result.StatusCode == HttpStatusCode.Forbidden)
                        return Results.Forbid();
                    if (result.StatusCode == HttpStatusCode.NotFound)
                        return Results.NotFound();
                    if (result.StatusCode == HttpStatusCode.Conflict)
                        return Results.Conflict(new { error = "observation_resubmission_conflict" });
                    if (result.StatusCode == HttpStatusCode.BadRequest)
                        return Results.BadRequest(new { error = "invalid_observation_resubmission" });

                    return Results.Problem(
                        title: "Observation resubmission unavailable",
                        statusCode: StatusCodes.Status503ServiceUnavailable);
                }

                return Results.Ok(result.Data);
            })
            .RequireStationPermission("observation.create")
            .WithTags("Observations")
            .WithName("ResubmitReturnedStationObservation");

        return endpoints;
    }
}
