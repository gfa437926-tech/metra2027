using Metra.Api.Features.Stations;
using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationCatalogueReviewServiceTests
{
    [Fact]
    public void Requires_a_validated_local_connection()
    {
        var service = new LocalPostgresStationCatalogueReviewService(
            new ConfigurationBuilder().Build());

        Assert.False(service.IsConfigured);
    }

    [Fact]
    public async Task Rejects_invalid_review_without_database_access()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=test-only"
            })
            .Build();
        var service = new LocalPostgresStationCatalogueReviewService(configuration);

        var result = await service.DecideAsync(
            Guid.NewGuid(), Guid.NewGuid(),
            new StationCatalogueReviewRequest("approved", "approved", "reason"),
            CancellationToken.None);

        Assert.True(service.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, result.StatusCode);
    }
}
