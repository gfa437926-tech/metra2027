using Metra.Api.Features.Stations;
using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationCatalogueReviewServiceTests
{
    private static IConfiguration Configuration(string connectionString) =>
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["ConnectionStrings:MetraLocal"] = connectionString
        }).Build();

    [Theory]
    [InlineData("Host=127.0.0.1;Database=metra_local;Username=metra;Password=local-password", true)]
    [InlineData("Host=localhost;Database=metra_local;Username=metra;Password=local-password", false)]
    [InlineData("Host=192.168.1.10;Database=metra_local;Username=metra;Password=local-password", false)]
    [InlineData("Host=127.0.0.1;Database=postgres;Username=metra;Password=local-password", false)]
    public void Only_accepts_literal_loopback_and_the_metra_local_database(
        string connectionString, bool expected)
    {
        var service = new LocalPostgresStationCatalogueReviewService(Configuration(connectionString));
        Assert.Equal(expected, service.IsConfigured);
    }

    [Fact]
    public async Task Rejects_invalid_identity_and_review_request_without_database_access()
    {
        var service = new LocalPostgresStationCatalogueReviewService(Configuration(
            "Host=127.0.0.1;Database=metra_local;Username=metra;Password=local-password"));
        var request = new StationCatalogueReviewRequest("pending", "approved", "سبب واضح");

        var outcome = await service.DecideAsync(Guid.Empty, Guid.NewGuid(), request, CancellationToken.None);

        Assert.True(outcome.IsConfigured);
        Assert.False(outcome.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, outcome.StatusCode);
    }
}
