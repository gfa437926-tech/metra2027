using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationUserDirectoryServiceTests
{
    [Fact]
    public void Requires_a_validated_local_connection()
    {
        var service = new LocalPostgresStationUserDirectoryService(
            new ConfigurationBuilder().Build());

        Assert.False(service.IsConfigured);
    }

    [Fact]
    public async Task Rejects_invalid_station_and_limit_without_database_access()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=test-only"
            })
            .Build();
        var service = new LocalPostgresStationUserDirectoryService(configuration);

        Assert.True(service.IsConfigured);
        Assert.Null(await service.GetUsersAsync(Guid.Empty, 20, CancellationToken.None));
        Assert.Null(await service.GetUsersAsync(Guid.NewGuid(), 501, CancellationToken.None));
    }
}
