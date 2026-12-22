using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Metra.Api.Security;

namespace Metra.Api.Features.Users;

public interface IStationUserDirectoryService
{
    bool IsConfigured { get; }
    Task<JsonElement?> GetUsersAsync(Guid stationId, int limit, CancellationToken cancellationToken);
}


public static class StationUserDirectoryEndpoints
{
    public static IEndpointRouteBuilder MapStationUserDirectoryEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/stations/{stationId:guid}/users", async (
            Guid stationId, int? limit, IStationUserDirectoryService directory, CancellationToken cancellationToken) =>
        {
            var take = limit ?? 250;
            if (take is < 1 or > 500)
                return Results.BadRequest(new { error = "invalid_limit", maximum = 500 });
            if (!directory.IsConfigured)
                return Results.Problem(title: "Station user directory unavailable", statusCode: 503);
            var users = await directory.GetUsersAsync(stationId, take, cancellationToken);
            return users is null
                ? Results.Problem(title: "Station user directory read failed", statusCode: 503)
                : Results.Ok(users.Value);
        })
        .RequireStationPermission("users.station.view")
        .WithTags("Users")
        .WithName("GetStationUsers");

        return endpoints;
    }
}
