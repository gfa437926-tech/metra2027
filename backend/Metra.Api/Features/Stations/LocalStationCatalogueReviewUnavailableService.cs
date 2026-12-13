using System.Net;
using System.Text.Json;

namespace Metra.Api.Features.Stations;

/// <summary>
/// Local mode deliberately fails closed until station-catalogue review has a
/// PostgreSQL implementation. It must never fall back to Supabase at runtime.
/// </summary>
public sealed class LocalStationCatalogueReviewUnavailableService
    : IStationCatalogueReviewService
{
    public bool IsConfigured => false;

    public Task<StationCatalogueReviewOutcome> DecideAsync(
        Guid stationId,
        Guid actorUserId,
        StationCatalogueReviewRequest request,
        CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        return Task.FromResult(
            new StationCatalogueReviewOutcome(false, false, HttpStatusCode.ServiceUnavailable, (JsonElement?)null));
    }
}
