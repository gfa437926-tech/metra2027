namespace Metra.Api.Security;

/// <summary>
/// Applies the backend-provider isolation boundary before service registration.
/// Unknown modes deliberately fail closed by removing remote Supabase settings.
/// </summary>
public static class BackendModeConfiguration
{
    public static string Apply(ConfigurationManager configuration)
    {
        var backendMode = configuration["METRA_BACKEND_MODE"] ?? "supabase";
        if (backendMode is not ("supabase" or "nitc"))
        {
            configuration.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Supabase:Url"] = string.Empty,
                ["Supabase:ServiceRoleKey"] = string.Empty,
                ["Authentication:Authority"] = string.Empty
            });
        }

        return backendMode;
    }
}
