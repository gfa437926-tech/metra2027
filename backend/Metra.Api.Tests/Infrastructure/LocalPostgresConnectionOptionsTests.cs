using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresConnectionOptionsTests
{
    [Theory]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-password")]
    [InlineData("Host=localhost;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-password")]
    [InlineData("Host=::1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-password")]
    public void Accepts_only_the_dedicated_local_database(string connectionString)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] = connectionString
            })
            .Build();

        Assert.True(LocalPostgresConnectionOptions.TryCreate(configuration, out var options));
        Assert.NotNull(options);
        Assert.Contains("Database=metra_local", options.ConnectionString, StringComparison.Ordinal);
        Assert.Contains("Timeout=5", options.ConnectionString, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("Host=db.example.com;Port=5432;Database=metra_local;Username=metra_local_api;Password=secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=postgres;Username=metra_local_api;Password=secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api")]
    [InlineData("")]
    public void Rejects_non_local_wrong_database_or_incomplete_connection(string connectionString)
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] = connectionString
            })
            .Build();

        Assert.False(LocalPostgresConnectionOptions.TryCreate(configuration, out var options));
        Assert.Null(options);
    }

    [Fact]
    public void Supports_server_environment_variable_without_client_configuration()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["METRA_POSTGRES_CONNECTION_STRING"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=secret"
            })
            .Build();

        Assert.True(LocalPostgresConnectionOptions.TryCreate(configuration, out _));
    }
}
