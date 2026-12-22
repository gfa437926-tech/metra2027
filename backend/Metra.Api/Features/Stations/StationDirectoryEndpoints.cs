using System.Net.Http.Headers;
using System.Text.Json;

namespace Metra.Api.Features.Stations;

public interface IStationDirectoryService
{
    bool IsConfigured { get; }
    Task<JsonElement?> GetStationsAsync(
        int limit, int offset, string? stationType, CancellationToken cancellationToken);
}


public static class StationDirectoryEndpoints
{
    public static IEndpointRouteBuilder MapStationDirectoryEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/stations", async (
            int? limit,
            int? offset,
            string? stationType,
            IStationDirectoryService directory,
            CancellationToken cancellationToken) =>
        {
            var take = limit ?? 250;
            var skip = offset ?? 0;
            if (take is < 1 or > 500 || skip < 0)
                return Results.BadRequest(new { error = "invalid_pagination", maxLimit = 500 });

            if (stationType is not null &&
                stationType is not ("classic" or "automatic" or "synoptic"))
                return Results.BadRequest(new { error = "invalid_station_type" });

            if (!directory.IsConfigured)
                return Results.Problem(
                    title: "Station directory unavailable",
                    statusCode: StatusCodes.Status503ServiceUnavailable);

            var stations = await directory.GetStationsAsync(
                take, skip, stationType, cancellationToken);
            if (stations is null)
                return Results.Problem(
                    title: "Station directory read failed",
                    statusCode: StatusCodes.Status503ServiceUnavailable);

            return Results.Ok(stations.Value);
        })
        .WithTags("Stations")
        .WithName("GetStationDirectory");

        return endpoints;
    }
}
