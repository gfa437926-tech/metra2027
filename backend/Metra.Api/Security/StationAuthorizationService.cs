using System.Net.Http.Json;
using System.Text.Json;

namespace Metra.Api.Security;

public interface IStationAuthorizationService
{
    bool IsConfigured { get; }
    Task<bool> HasStationPermissionAsync(Guid userId, Guid stationId, string permissionCode, CancellationToken cancellationToken = default);
    Task<bool> HasStationOwnerAuthorityPermissionAsync(Guid userId, Guid stationId, string permissionCode, CancellationToken cancellationToken = default);
}

