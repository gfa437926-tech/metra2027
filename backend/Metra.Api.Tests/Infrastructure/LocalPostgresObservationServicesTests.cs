using Microsoft.Extensions.Configuration;
using Metra.Api.Features.Observations;
using Metra.Api.Infrastructure;
using Metra.Api.Features.Stations;
using Metra.Api.Features.Users;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresObservationServicesTests
{
    [Fact]
    public void All_observation_services_accept_only_the_configured_loopback_database()
    {
        var configuration = BuildConfiguration(
            "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-secret");

        Assert.True(new LocalPostgresObservationSubmissionService(configuration).IsConfigured);
        Assert.True(new LocalPostgresObservationDecisionService(configuration).IsConfigured);
        Assert.True(new LocalPostgresObservationQueueService(configuration).IsConfigured);
        Assert.True(new LocalPostgresObservationResubmissionService(configuration).IsConfigured);
        Assert.True(new LocalPostgresStationDirectoryService(configuration).IsConfigured);
        Assert.True(new LocalPostgresStationUserDirectoryService(configuration).IsConfigured);
        Assert.True(new LocalPostgresStationAuditService(configuration).IsConfigured);
        Assert.True(new LocalPostgresRegistrationSubmissionService(configuration).IsConfigured);
        Assert.True(new LocalPostgresRegistrationReviewService(configuration).IsConfigured);
        Assert.True(new LocalPostgresStationAssignmentService(configuration).IsConfigured);
        Assert.True(new LocalPostgresAuthorityAccessService(configuration).IsConfigured);
    }

    [Theory]
    [InlineData("Host=8.8.8.8;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=postgres;Username=metra_local_api;Password=local-test-secret")]
    [InlineData("Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api")]
    public void All_observation_services_reject_remote_wrong_database_or_passwordless_connections(string connectionString)
    {
        var configuration = BuildConfiguration(connectionString);

        Assert.False(new LocalPostgresObservationSubmissionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresObservationDecisionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresObservationQueueService(configuration).IsConfigured);
        Assert.False(new LocalPostgresObservationResubmissionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresStationDirectoryService(configuration).IsConfigured);
        Assert.False(new LocalPostgresStationUserDirectoryService(configuration).IsConfigured);
        Assert.False(new LocalPostgresStationAuditService(configuration).IsConfigured);
        Assert.False(new LocalPostgresRegistrationSubmissionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresRegistrationReviewService(configuration).IsConfigured);
        Assert.False(new LocalPostgresStationAssignmentService(configuration).IsConfigured);
        Assert.False(new LocalPostgresAuthorityAccessService(configuration).IsConfigured);
    }

    [Fact]
    public async Task Observation_queue_rejects_empty_actor_or_station_and_invalid_limit_before_opening_database()
    {
        var configuration = BuildConfiguration(
            "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-secret");
        var queue = new LocalPostgresObservationQueueService(configuration);
        using var cancelled = new CancellationTokenSource();
        cancelled.Cancel();

        Assert.Null(await queue.GetSubmittedAsync(
            Guid.Empty, Guid.NewGuid(), 50, cancelled.Token));
        Assert.Null(await queue.GetSubmittedAsync(
            Guid.NewGuid(), Guid.Empty, 50, cancelled.Token));
        Assert.Null(await queue.GetSubmittedAsync(
            Guid.NewGuid(), Guid.NewGuid(), 0, cancelled.Token));
    }

    [Fact]
    public async Task Returned_observation_service_rejects_invalid_scope_before_opening_database()
    {
        var configuration = BuildConfiguration(
            "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=local-test-secret");
        var service = new LocalPostgresObservationResubmissionService(configuration);
        using var cancelled = new CancellationTokenSource();
        cancelled.Cancel();

        var emptyActor = await service.GetReturnedAsync(
            Guid.Empty, Guid.NewGuid(), 50, cancelled.Token);
        Assert.False(emptyActor.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, emptyActor.StatusCode);

        var emptyStation = await service.GetReturnedAsync(
            Guid.NewGuid(), Guid.Empty, 50, cancelled.Token);
        Assert.False(emptyStation.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, emptyStation.StatusCode);

        var invalidLimit = await service.GetReturnedAsync(
            Guid.NewGuid(), Guid.NewGuid(), 101, cancelled.Token);
        Assert.False(invalidLimit.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, invalidLimit.StatusCode);

        var invalidObservation = await service.ResubmitAsync(
            Guid.NewGuid(), Guid.NewGuid(), Guid.Empty, null!, cancelled.Token);
        Assert.False(invalidObservation.Succeeded);
        Assert.Equal(System.Net.HttpStatusCode.BadRequest, invalidObservation.StatusCode);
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
