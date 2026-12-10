namespace Metra.Api.Security;

/// <summary>
/// Applies the backend-provider isolation boundary before service registration.
/// Only explicit Supabase mode may consume Supabase credentials. Local mode
/// uses a loopback-only bootstrap identity and database probe; operational
/// persistence and METRA authorization remain fail-closed until implemented.
/// </summary>
public static class BackendModeConfiguration
{
    public static string Apply(ConfigurationManager configuration)
    {
        var backendMode = configuration["METRA_BACKEND_MODE"] ?? "supabase";
        if (backendMode != "supabase")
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
