using Metra.Api.Features.Users;
using Metra.Api.Infrastructure;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPostgresStationAssignmentServiceTests
{
    [Fact]
    public void Requires_a_validated_local_connection()
    {
        var service = new LocalPostgresStationAssignmentService(
            new ConfigurationBuilder().Build());

        Assert.False(service.IsConfigured);
    }

    [Fact]
    public async Task Assignable_roles_read_returns_unavailable_when_database_is_not_configured()
    {
        var service = new LocalPostgresStationAssignmentService(
            new ConfigurationBuilder().Build());

        Assert.Null(await service.GetAssignableRolesAsync(CancellationToken.None));
    }
}
