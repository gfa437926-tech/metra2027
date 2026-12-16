using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresRegistrationServicesTests
{
    [Fact]
    public void Registration_services_require_a_validated_local_connection()
    {
        var configuration = new ConfigurationBuilder().Build();

        Assert.False(new LocalPostgresRegistrationSubmissionService(configuration).IsConfigured);
        Assert.False(new LocalPostgresRegistrationReviewService(configuration).IsConfigured);
    }
}
