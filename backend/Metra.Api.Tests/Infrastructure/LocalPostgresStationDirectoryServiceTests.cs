using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationDirectoryServiceTests
{
    [Fact]
    public void Is_not_configured_when_local_database_connection_is_missing()
    {
        var configuration = new ConfigurationBuilder().Build();
        var service = new LocalPostgresStationDirectoryService(configuration);

        Assert.False(service.IsConfigured);
    }

    [Fact]
    public async Task Does_not_attempt_a_database_query_for_invalid_pagination_or_station_type()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=test-only"
            })
            .Build();
        var service = new LocalPostgresStationDirectoryService(configuration);

        Assert.True(service.IsConfigured);
        Assert.Null(await service.GetStationsAsync(0, 0, null, CancellationToken.None));
        Assert.Null(await service.GetStationsAsync(10, -1, null, CancellationToken.None));
        Assert.Null(await service.GetStationsAsync(10, 0, "unknown", CancellationToken.None));
    }
}
