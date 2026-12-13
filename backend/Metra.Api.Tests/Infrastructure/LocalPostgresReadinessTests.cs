using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresReadinessTests
{
    private static LocalPostgresReadiness Create(string connectionString) =>
        new(new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] = connectionString
            })
            .Build());

    [Theory]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local;Password=local-test-password")]
    [InlineData("Host=::1;Port=5432;Database=metra_local;Username=metra_local;Password=local-test-password")]
    public void Accepts_only_literal_loopback_metra_local_connection_configuration(string connectionString)
    {
        var readiness = Create(connectionString);

        Assert.True(readiness.IsConfigured);
    }

    [Theory]
    [InlineData("Host=db.example.com;Database=metra_local;Username=metra;Password=secret")]
    [InlineData("Host=localhost;Database=metra_local;Username=metra;Password=secret")]
    [InlineData("Host=192.168.1.10;Database=metra_local;Username=metra;Password=secret")]
    [InlineData("Host=127.0.0.1;Database=postgres;Username=metra;Password=secret")]
    [InlineData("Host=127.0.0.1;Database=metra_local;Username=metra")]
    public void Rejects_remote_database_wrong_database_or_missing_password(string connectionString)
    {
        Assert.False(Create(connectionString).IsConfigured);
    }

    [Fact]
    public async Task Missing_connection_string_fails_all_database_probes_closed()
    {
        var readiness = new LocalPostgresReadiness(
            new ConfigurationBuilder().Build());

        Assert.False(await readiness.ProbeAsync(CancellationToken.None));
        Assert.False(await readiness.IsOperationalSchemaReadyAsync(CancellationToken.None));
        Assert.False(await readiness.IsActiveAccountAsync(Guid.NewGuid(), CancellationToken.None));
        Assert.False(await readiness.IsActiveAccountAsync(Guid.Empty, CancellationToken.None));
    }

    [Fact]
    public void Missing_connection_string_is_not_configured()
    {
        var readiness = new LocalPostgresReadiness(
            new ConfigurationBuilder().Build());

        Assert.False(readiness.IsConfigured);
    }
}
