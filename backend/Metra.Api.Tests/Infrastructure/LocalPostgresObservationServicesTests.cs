using Metra.Api.Features.Observations;
using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresObservationServicesTests
{
    private static IConfiguration LocalConfiguration() =>
        new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:MetraLocal"] =
                    "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=test-only"
            })
            .Build();

    [Fact]
    public void All_observation_services_require_a_validated_local_connection()
    {
        var configuration = new ConfigurationBuilder().Build();

        Assert.False(new LocalPostgresObservationSubmissionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresObservationDecisionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresObservationQueueService(configuration).IsConfigured);
    }

    [Fact]
    public async Task Submission_rejects_empty_identity_without_database_access()
    {
        var service = new LocalPostgresObservationSubmissionService(LocalConfiguration());
        var request = new ObservationSubmissionRequest(
            "idem-1", "daily", DateTimeOffset.UtcNow,
            System.Text.Json.JsonDocument.Parse("{\"temperature\":20}").RootElement, true);

        var result = await service.SubmitAsync(
            Guid.Empty, Guid.NewGuid(), request, CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, result.StatusCode);
    }

    [Fact]
    public async Task Decision_rejects_empty_identifiers_without_database_access()
    {
        var service = new LocalPostgresObservationDecisionService(LocalConfiguration());

        var result = await service.DecideAsync(
            Guid.NewGuid(), Guid.Empty, Guid.NewGuid(),
            new ObservationDecisionRequest("approve", null), CancellationToken.None);

        Assert.True(result.IsConfigured);
        Assert.False(result.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, result.StatusCode);
    }

    [Fact]
    public async Task Queue_rejects_invalid_station_and_limit_without_database_access()
    {
        var service = new LocalPostgresObservationQueueService(LocalConfiguration());

        Assert.Null(await service.GetSubmittedAsync(Guid.Empty, 10, CancellationToken.None));
        Assert.Null(await service.GetSubmittedAsync(Guid.NewGuid(), 101, CancellationToken.None));
    }
}
