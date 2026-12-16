using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationAuthorizationServiceTests
{
    [Fact]
    public void Is_not_configured_without_a_validated_local_connection()
    {
        var service = new LocalPostgresStationAuthorizationService(
            new ConfigurationBuilder().Build());

        Assert.False(service.IsConfigured);
    }

    [Fact]
    public async Task Denies_empty_identity_station_and_permission_inputs()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=test-only"
            })
            .Build();
        var service = new LocalPostgresStationAuthorizationService(configuration);

        Assert.True(service.IsConfigured);
        Assert.False(await service.HasStationPermissionAsync(
            Guid.Empty, Guid.NewGuid(), "stations.read"));
        Assert.False(await service.HasStationPermissionAsync(
            Guid.NewGuid(), Guid.Empty, "stations.read"));
        Assert.False(await service.HasStationPermissionAsync(
            Guid.NewGuid(), Guid.NewGuid(), " "));
        Assert.False(await service.HasStationOwnerAuthorityPermissionAsync(
            Guid.NewGuid(), Guid.NewGuid(), new string('x', 129)));
    }
}
