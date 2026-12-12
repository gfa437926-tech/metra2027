using System.Net;
using Metra.Api.Features.Stations;
using Xunit;

namespace Metra.Api.Tests.Features.Stations;

public sealed class LocalStationCatalogueReviewUnavailableServiceTests
{
    [Fact]
    public async Task Local_mode_never_reports_station_catalogue_review_as_configured()
    {
        var service = new LocalStationCatalogueReviewUnavailableService();

        Assert.False(service.IsConfigured);

        var outcome = await service.DecideAsync(
            Guid.NewGuid(),
            Guid.NewGuid(),
            new StationCatalogueReviewRequest("pending", "approved", "سبب مراجعة صالح"),
            CancellationToken.None);

        Assert.False(outcome.IsConfigured);
        Assert.False(outcome.Succeeded);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, outcome.StatusCode);
        Assert.Null(outcome.Data);
    }

    [Fact]
    public async Task Local_mode_honors_request_cancellation()
    {
        var service = new LocalStationCatalogueReviewUnavailableService();
        using var cancellation = new CancellationTokenSource();
        await cancellation.CancelAsync();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            service.DecideAsync(
                Guid.NewGuid(),
                Guid.NewGuid(),
                new StationCatalogueReviewRequest("pending", "approved", "سبب مراجعة صالح"),
                cancellation.Token));
    }
}
