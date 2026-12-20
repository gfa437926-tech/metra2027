using Metra.Api.Security;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace Metra.Api.Tests.Security;

public sealed class BackendModeConfigurationTests
{
    [Fact]
    public void Missing_backend_mode_selects_local_PostgreSQL_and_discards_stale_Supabase_secrets()
    {
        var configuration = new ConfigurationManager
        {
            ["Supabase:Url"] = "https://stale-project.example",
            ["Supabase:ServiceRoleKey"] = "stale-secret",
            ["Authentication:Authority"] = "https://stale-project.example/auth/v1"
        };

        var mode = BackendModeConfiguration.Apply(configuration);

        Assert.Equal("local", mode);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
        Assert.Equal(string.Empty, configuration["Authentication:Authority"]);
    }

    [Fact]
    public void Explicit_local_mode_discards_supabase_credentials()
    {
        var configuration = new ConfigurationManager
        {
            ["METRA_BACKEND_MODE"] = "local",
            ["Supabase:Url"] = "https://stale-project.example",
            ["Supabase:ServiceRoleKey"] = "stale-secret"
        };

        var mode = BackendModeConfiguration.Apply(configuration);

        Assert.Equal("local", mode);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
    }

    [Fact]
    public void Explicit_unknown_mode_does_not_enable_Supabase()
    {
        var configuration = new ConfigurationManager
        {
            ["METRA_BACKEND_MODE"] = "unsupported",
            ["Supabase:Url"] = "https://stale-project.example",
            ["Supabase:ServiceRoleKey"] = "stale-secret"
        };

        var mode = BackendModeConfiguration.Apply(configuration);

        Assert.Equal("unsupported", mode);
        Assert.Equal(string.Empty, configuration["Supabase:Url"]);
        Assert.Equal(string.Empty, configuration["Supabase:ServiceRoleKey"]);
    }
}
