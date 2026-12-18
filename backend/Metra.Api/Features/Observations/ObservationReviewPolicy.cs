namespace Metra.Api.Features.Observations;

/// <summary>
/// Enforces separation of duties for observation review.
/// </summary>
public static class ObservationReviewPolicy
{
    public static bool IsSelfReview(Guid submitterUserId, Guid reviewerUserId) =>
        submitterUserId != Guid.Empty &&
        reviewerUserId != Guid.Empty &&
        submitterUserId == reviewerUserId;
}
