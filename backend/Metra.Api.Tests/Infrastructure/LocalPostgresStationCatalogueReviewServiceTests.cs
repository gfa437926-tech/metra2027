using System.Net;
using Microsoft.Extensions.Configuration;
using Metra.Api.Features.Stations;
using Metra.Api.Infrastructure;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationCatalogueReviewServiceTests
{
    private static IConfiguration Configuration(string connectionString) =>
        new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] = connectionString
            })
            .Build();

    [Theory]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-secret")]
    [InlineData("Host=::1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-secret")]
    public void Is_configured_only_for_literal_loopback_and_local_database(string connectionString)
    {
        var service = new LocalPostgresStationCatalogueReviewService(
            Configuration(connectionString));

        Assert.True(service.IsConfigured);
    }

    [Theory]
    [InlineData("Host=localhost;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-secret")]
    [InlineData("Host=192.168.1.20;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=postgres;Username=metra_local_api;Password=local-secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api")]
    public void Rejects_non_loopback_or_unsafe_connection_settings(string connectionString)
    {
        var service = new LocalPostgresStationCatalogueReviewService(
            Configuration(connectionString));

        Assert.False(service.IsConfigured);
    }

    [Fact]
    public async Task Unconfigured_provider_fails_closed_without_database_access()
    {
        var service = new LocalPostgresStationCatalogueReviewService(
            Configuration(string.Empty));

        var result = await service.DecideAsync(
            Guid.NewGuid(),
            Guid.NewGuid(),
            new StationCatalogueReviewRequest("pending", "approved", "تم التحقق"),
            CancellationToken.None);

        Assert.False(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Null(result.StatusCode);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task Invalid_request_is_rejected_before_database_access()
    {
        var service = new LocalPostgresStationCatalogueReviewService(
            Configuration("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-secret"));

        var result = await service.DecideAsync(
            Guid.NewGuid(),
            Guid.NewGuid(),
            new StationCatalogueReviewRequest("approved", "approved", "تم التحقق"),
            CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(HttpStatusCode.BadRequest, result.StatusCode);
    }

    [Fact]
    public async Task Cancellation_is_not_converted_to_a_service_error()
    {
        var service = new LocalPostgresStationCatalogueReviewService(
            Configuration(string.Empty));
        using var cancellation = new CancellationTokenSource();
        await cancellation.CancelAsync();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            service.DecideAsync(
                Guid.NewGuid(),
                Guid.NewGuid(),
                new StationCatalogueReviewRequest("pending", "approved", "تم التحقق"),
                cancellation.Token));
    }
}
