using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationAuthorizationServiceTests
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
        var service = new LocalPostgresStationAuthorizationService(Configuration(connectionString));
        Assert.Equal(expected, service.IsConfigured);
    }

    [Fact]
    public async Task Rejects_empty_identity_and_owner_authority_permission_without_database_access()
    {
        var service = new LocalPostgresStationAuthorizationService(Configuration(
            "Host=127.0.0.1;Database=metra_local;Username=metra;Password=local-password"));

        Assert.False(await service.HasStationPermissionAsync(Guid.Empty, Guid.NewGuid(), "observation.create"));
        Assert.False(await service.HasStationOwnerAuthorityPermissionAsync(Guid.Empty, Guid.NewGuid(), "authority.manage"));
        Assert.False(await service.HasStationOwnerAuthorityPermissionAsync(Guid.NewGuid(), Guid.NewGuid(), new string('x', 129)));
    }
}
