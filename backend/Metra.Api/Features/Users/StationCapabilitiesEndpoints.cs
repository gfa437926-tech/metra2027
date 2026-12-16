using System.Security.Claims;
using Metra.Api.Security;

namespace Metra.Api.Features.Users;

/// <summary>
/// Returns only capabilities proven by the current station-scoped authorization RPC.
/// This response is for navigation visibility; every protected operation still
/// rechecks the same permission at its own API boundary.
/// </summary>
public static class StationCapabilitiesEndpoints
{
    private sealed record CapabilityDefinition(string PermissionCode, bool OwnerAuthorityScope = false);

    private static readonly IReadOnlyDictionary<string, CapabilityDefinition> Definitions =
        new Dictionary<string, CapabilityDefinition>(StringComparer.Ordinal)
        {
            ["observation.create"] = new("observation.create"),
            ["observation.submit"] = new("observation.submit"),
            ["observation.review"] = new("observation.review"),
            ["observation.approve"] = new("observation.approve"),
            ["observation.return_for_correction"] = new("observation.return_for_correction"),
            ["registrations.station.approve"] = new("registrations.station.approve"),
            ["registrations.system.approve"] = new("registrations.system.approve", OwnerAuthorityScope: true),
            ["users.station.view"] = new("users.station.view"),
            ["users.station.manage"] = new("users.station.manage"),
            ["stations.catalogue.review"] = new("stations.catalogue.review", OwnerAuthorityScope: true),
        };

    public static IEndpointRouteBuilder MapStationCapabilitiesEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/stations/{stationId:guid}/capabilities", async (
            Guid stationId,
            HttpContext http,
            IStationAuthorizationService authorization,
            CancellationToken cancellationToken) =>
        {
            if (!Guid.TryParse(http.User.FindFirstValue("sub"), out var userId) ||
                userId == Guid.Empty)
                return Results.Unauthorized();

            if (stationId == Guid.Empty)
                return Results.BadRequest(new { error = "invalid_station_id" });

            if (!authorization.IsConfigured)
                return Results.Problem(
                    title: "Station capabilities unavailable",
                    statusCode: StatusCodes.Status503ServiceUnavailable);

            var checks = Definitions.Select(async entry =>
            {
                var allowed = entry.Value.OwnerAuthorityScope
                    ? await authorization.HasStationOwnerAuthorityPermissionAsync(
                        userId, stationId, entry.Value.PermissionCode, cancellationToken)
                    : await authorization.HasStationPermissionAsync(
                        userId, stationId, entry.Value.PermissionCode, cancellationToken);
                return (entry.Key, Allowed: allowed);
            });

            var results = await Task.WhenAll(checks);
            var capabilities = results.ToDictionary(
                result => result.Key,
                result => result.Allowed,
                StringComparer.Ordinal);

            return Results.Ok(new
            {
                stationId,
                capabilities,
                source = "server_authorization",
            });
        })
        .WithTags("Users")
        .WithName("GetStationCapabilities");

        return endpoints;
    }
}
