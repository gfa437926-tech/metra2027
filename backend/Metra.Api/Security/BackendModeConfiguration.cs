namespace Metra.Api.Security;

/// <summary>
/// Applies the backend-provider isolation boundary before service registration.
/// Local, NITC, and unknown modes deliberately fail closed until their own
/// persistence and authentication providers are registered. Only explicit
/// Supabase mode may consume Supabase credentials.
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
