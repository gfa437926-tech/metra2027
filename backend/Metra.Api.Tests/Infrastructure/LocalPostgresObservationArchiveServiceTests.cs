using Microsoft.Extensions.Configuration;
using Metra.Api.Infrastructure;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresObservationArchiveServiceTests
{
    [Fact]
    public void Accepts_only_the_local_metra_database_connection()
    {
        var service = new LocalPostgresObservationArchiveService(BuildConfiguration(
            "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-secret"));

        Assert.True(service.IsConfigured);
    }

    [Theory]
    [InlineData("Host=8.8.8.8;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=postgres;Username=metra_local_api;Password=local-test-secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api")]
    public void Rejects_remote_wrong_database_or_passwordless_connections(string connectionString)
    {
        var service = new LocalPostgresObservationArchiveService(BuildConfiguration(connectionString));

        Assert.False(service.IsConfigured);
    }

    private static IConfiguration BuildConfiguration(string connectionString) =>
        new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["METRA_BACKEND_MODE"] = "local",
                ["ConnectionStrings:MetraLocal"] = connectionString
            })
            .Build();
}
