using Metra.Api.Infrastructure;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresOperationalProvidersTests
{
    private static LocalPostgresOperationalProviders FullyConfigured() => new(
        StationAuthorization: true,
        ObservationSubmission: true,
        ObservationDecision: true,
        ObservationQueue: true,
        StationDirectory: true,
        StationCatalogueReview: true,
        RegistrationReview: true,
        RegistrationSubmission: true,
        StationUserDirectory: true,
        StationAssignment: true,
        StationAudit: true,
        AuthorityAccess: true);

    [Fact]
    public void All_required_providers_must_be_configured()
    {
        Assert.True(FullyConfigured().IsConfigured);
    }

    [Fact]
    public void Any_missing_provider_keeps_local_operational_readiness_closed()
    {
        var configured = FullyConfigured();

        Assert.False((configured with { StationAuthorization = false }).IsConfigured);
        Assert.False((configured with { ObservationSubmission = false }).IsConfigured);
        Assert.False((configured with { ObservationDecision = false }).IsConfigured);
        Assert.False((configured with { ObservationQueue = false }).IsConfigured);
        Assert.False((configured with { StationDirectory = false }).IsConfigured);
        Assert.False((configured with { StationCatalogueReview = false }).IsConfigured);
        Assert.False((configured with { RegistrationReview = false }).IsConfigured);
        Assert.False((configured with { RegistrationSubmission = false }).IsConfigured);
        Assert.False((configured with { StationUserDirectory = false }).IsConfigured);
        Assert.False((configured with { StationAssignment = false }).IsConfigured);
        Assert.False((configured with { StationAudit = false }).IsConfigured);
        Assert.False((configured with { AuthorityAccess = false }).IsConfigured);
    }
}
