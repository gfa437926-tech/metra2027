using System.Net.Http.Headers;
using System.Security.Claims;
using System.Text.Json;
using Metra.Api.Security;

namespace Metra.Api.Features.Observations;

public interface IObservationQueueService
{
    bool IsConfigured { get; }
    Task<JsonElement?> GetSubmittedAsync(Guid actorUserId, Guid stationId, int limit, CancellationToken cancellationToken);
}


public static class ObservationQueueEndpoints
{
    public static IEndpointRouteBuilder MapObservationQueueEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/stations/{stationId:guid}/observations",
            async (Guid stationId, int? limit, HttpContext http,
                IStationAuthorizationService authorization,
                IObservationQueueService queue,
                CancellationToken cancellationToken) =>
            {
                if (!Guid.TryParse(http.User.FindFirstValue("sub"), out var userId))
                    return Results.Unauthorized();

                var limitError = ObservationQueueRequestGuard.GetLimitError(limit);
                if (limitError is not null)
                    return Results.BadRequest(new { error = limitError, maximum = 100 });
                var take = limit ?? 50;

                if (!authorization.IsConfigured || !queue.IsConfigured)
                    return Results.Problem(
                        title: "Observation queue unavailable",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                // A reviewer may hold the generic review permission or a decision-specific grant.
                var permissions = new[]
                {
                    "observation.review",
                    "observation.approve",
                    "observation.return_for_correction"
                };
                var allowed = false;
                foreach (var permission in permissions)
                {
                    if (await authorization.HasStationPermissionAsync(
                        userId, stationId, permission, cancellationToken))
                    {
                        allowed = true;
                        break;
                    }
                }

                if (!allowed)
                    return Results.Forbid();

                var data = await queue.GetSubmittedAsync(userId, stationId, take, cancellationToken);
                if (data is null)
                    return Results.Problem(title: "Observation queue read failed",
                        statusCode: StatusCodes.Status503ServiceUnavailable);

                return Results.Ok(data.Value);
            })
            .WithTags("Observations")
            .WithName("GetStationObservationReviewQueue");

        return endpoints;
    }
}

public static class ObservationQueueRequestGuard
{
    public static string? GetLimitError(int? limit) =>
        limit is not null and (< 1 or > 100) ? "invalid_limit" : null;
}
