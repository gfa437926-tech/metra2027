using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Metra.Api.Security;

namespace Metra.Api.Features.Users;

public interface IStationAuditService
{
    bool IsConfigured { get; }
    Task<JsonElement?> GetAuditAsync(Guid stationId, int limit, CancellationToken cancellationToken);
}


public static class StationAuditEndpoints
{
    public static IEndpointRouteBuilder MapStationAuditEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/stations/{stationId:guid}/audit-log", async (
            Guid stationId, int? limit, IStationAuditService audit, CancellationToken cancellationToken) =>
        {
            var take = limit ?? 100;
            var validationError = StationAuditRequestGuard.GetError(stationId, take);
            if (validationError == "invalid_station_id")
                return Results.BadRequest(new { error = validationError });
            if (validationError == "invalid_limit")
                return Results.BadRequest(new { error = validationError, maximum = 250 });
            if (!audit.IsConfigured)
                return Results.Problem(title: "Station audit service unavailable", statusCode: 503);

            var events = await audit.GetAuditAsync(stationId, take, cancellationToken);
            return events is null
                ? Results.Problem(title: "Station audit read failed", statusCode: 503)
                : Results.Ok(events.Value);
        })
        .RequireStationPermission("users.station.view")
        .WithTags("Users")
        .WithName("GetStationAuditLog");

        return endpoints;
    }
}

public static class StationAuditRequestGuard
{
    public static string? GetError(Guid stationId, int limit)
    {
        if (stationId == Guid.Empty) return "invalid_station_id";
        if (limit is < 1 or > 250) return "invalid_limit";
        return null;
    }
}
