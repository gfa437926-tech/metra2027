using Metra.Api.Features.Stations;
using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationCatalogueReviewServiceTests
{
    private static IConfiguration Configuration(string? connectionString) =>
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["ConnectionStrings:MetraLocal"] = connectionString
        }).Build();

    [Fact]
    public async Task Rejects_invalid_review_request_before_opening_database()
    {
        var service = new LocalPostgresStationCatalogueReviewService(Configuration(
            "Host=127.0.0.1;Database=metra_local;Username=metra;Password=local-password"));

        var outcome = await service.DecideAsync(
            Guid.NewGuid(),
            Guid.NewGuid(),
            new StationCatalogueReviewRequest("approved", "approved", "سبب صالح للمراجعة"),
            CancellationToken.None);

        Assert.True(outcome.IsConfigured);
        Assert.False(outcome.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, outcome.StatusCode);
        Assert.Null(outcome.Data);
    }

    [Fact]
    public async Task Rejects_empty_station_or_actor_before_opening_database()
    {
        var service = new LocalPostgresStationCatalogueReviewService(Configuration(
            "Host=127.0.0.1;Database=metra_local;Username=metra;Password=local-password"));
        var request = new StationCatalogueReviewRequest("pending", "approved", "سبب واضح للمراجعة");

        var emptyStation = await service.DecideAsync(
            Guid.Empty, Guid.NewGuid(), request, CancellationToken.None);
        var emptyActor = await service.DecideAsync(
            Guid.NewGuid(), Guid.Empty, request, CancellationToken.None);

        Assert.Equal(System.Net.HttpStatusCode.BadRequest, emptyStation.StatusCode);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, emptyActor.StatusCode);
    }

    [Fact]
    public async Task Remains_unconfigured_without_an_explicit_local_connection()
    {
        var service = new LocalPostgresStationCatalogueReviewService(Configuration(null));

        var outcome = await service.DecideAsync(
            Guid.NewGuid(),
            Guid.NewGuid(),
            new StationCatalogueReviewRequest("pending", "approved", "سبب واضح للمراجعة"),
            CancellationToken.None);

        Assert.False(service.IsConfigured);
        Assert.False(outcome.IsConfigured);
        Assert.False(outcome.Succeeded);
    }
}
