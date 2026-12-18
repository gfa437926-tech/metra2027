namespace Metra.Api.Infrastructure;

/// <summary>
/// Configuration state for every API provider required by the local operational
/// surface. A reachable PostgreSQL instance alone is not sufficient to declare
/// the local API fully operational.
/// </summary>
public readonly record struct LocalPostgresOperationalProviders(
    bool StationAuthorization,
    bool ObservationSubmission,
    bool ObservationDecision,
    bool ObservationQueue,
    bool StationDirectory,
    bool StationCatalogueReview,
    bool RegistrationReview,
    bool RegistrationSubmission,
    bool StationUserDirectory,
    bool StationAssignment,
    bool StationAudit,
    bool AuthorityAccess)
{
    public bool IsConfigured =>
        StationAuthorization &&
        ObservationSubmission &&
        ObservationDecision &&
        ObservationQueue &&
        StationDirectory &&
        StationCatalogueReview &&
        RegistrationReview &&
        RegistrationSubmission &&
        StationUserDirectory &&
        StationAssignment &&
        StationAudit &&
        AuthorityAccess;
}
