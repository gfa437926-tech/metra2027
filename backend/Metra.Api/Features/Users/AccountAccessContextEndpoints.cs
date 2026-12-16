using System.Security.Claims;
using Metra.Api.Infrastructure;

namespace Metra.Api.Features.Users;

public static class AccountAccessContextEndpoints
{
    public static IEndpointRouteBuilder MapAccountAccessContextEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/account/access-context", async (
            HttpContext context,
            IAccountAccessContextService service,
            CancellationToken cancellationToken) =>
        {
            var subject = context.User.FindFirstValue("sub");
            if (!Guid.TryParse(subject, out var userId) || userId == Guid.Empty)
                return Results.Unauthorized();

            if (!service.IsConfigured)
                return Results.Problem(
                    title: "Account access context is not configured",
                    statusCode: StatusCodes.Status503ServiceUnavailable);

            var accessContext = await service.GetAsync(userId, cancellationToken);
            return accessContext.HasValue
                ? Results.Ok(accessContext.Value)
                : Results.Problem(
                    title: "Account access context could not be read",
                    statusCode: StatusCodes.Status503ServiceUnavailable);
        })
        .WithName("GetMyAccountAccessContext");

        return endpoints;
    }
}
