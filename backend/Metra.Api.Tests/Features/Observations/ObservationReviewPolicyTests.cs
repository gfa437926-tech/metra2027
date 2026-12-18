using Metra.Api.Features.Observations;
using Xunit;

namespace Metra.Api.Tests.Features.Observations;

public sealed class ObservationReviewPolicyTests
{
    [Fact]
    public void Submitter_cannot_review_their_own_observation()
    {
        var userId = Guid.NewGuid();

        Assert.True(ObservationReviewPolicy.IsSelfReview(userId, userId));
    }

    [Fact]
    public void Different_user_can_review_observation()
    {
        Assert.False(ObservationReviewPolicy.IsSelfReview(Guid.NewGuid(), Guid.NewGuid()));
    }

    [Theory]
    [InlineData(true, false)]
    [InlineData(false, true)]
    public void Empty_identity_never_matches(bool emptySubmitter, bool emptyReviewer)
    {
        var submitter = emptySubmitter ? Guid.Empty : Guid.NewGuid();
        var reviewer = emptyReviewer ? Guid.Empty : Guid.NewGuid();

        Assert.False(ObservationReviewPolicy.IsSelfReview(submitter, reviewer));
    }
}
