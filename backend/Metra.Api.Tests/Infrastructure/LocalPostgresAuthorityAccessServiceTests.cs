using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresAuthorityAccessServiceTests
{
    [Fact]
    public async Task Rejects_unconfigured_database()
    {
        var service = new LocalPostgresAuthorityAccessService(
            new ConfigurationBuilder().Build());

        var result = await service.CallAsync("get_authority_catalogue", new { }, CancellationToken.None);

        Assert.False(result.IsConfigured);
        Assert.False(result.Succeeded);
    }

    [Fact]
    public async Task Rejects_unknown_rpc_name_without_database_access()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=test-only"
            })
            .Build();
        var service = new LocalPostgresAuthorityAccessService(configuration);

        var result = await service.CallAsync("unreviewed_rpc", new { }, CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
    }
}
