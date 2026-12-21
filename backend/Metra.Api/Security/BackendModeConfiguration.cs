namespace Metra.Api.Security;

/// <summary>
/// Enforces the current PostgreSQL-only local trial backend.
/// Legacy Supabase credentials are blanked before any service registration.
/// Remote PostgreSQL hosting will be introduced through the separately approved
/// Connection Manager deployment flow, not through a legacy provider selector.
/// </summary>
public static class BackendModeConfiguration
{
    public static string Apply(ConfigurationManager configuration)
    {
        ArgumentNullException.ThrowIfNull(configuration);

        var requestedMode = configuration["METRA_BACKEND_MODE"]?.Trim();
        if (!string.IsNullOrEmpty(requestedMode) &&
            !string.Equals(requestedMode, "local", StringComparison.OrdinalIgnoreCase))
        {
            configuration.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["METRA_BACKEND_MODE"] = "local",
                ["Supabase:Url"] = string.Empty,
                ["Supabase:ServiceRoleKey"] = string.Empty,
                ["Authentication:Authority"] = string.Empty
            });
            throw new InvalidOperationException(
                "Only the direct PostgreSQL local backend is enabled in this METRA build.");
        }

        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["METRA_BACKEND_MODE"] = "local",
            ["Supabase:Url"] = string.Empty,
            ["Supabase:ServiceRoleKey"] = string.Empty,
            ["Authentication:Authority"] = string.Empty
        });

        return "local";
    }
}
