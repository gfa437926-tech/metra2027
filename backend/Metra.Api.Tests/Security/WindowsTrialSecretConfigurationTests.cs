using Metra.Api.Security;
using Xunit;

namespace Metra.Api.Tests.Security;

public sealed class WindowsTrialSecretConfigurationTests
{
    private static WindowsTrialSecretPayload ValidPayload(
        int version = 2,
        string databaseName = "metra_local",
        string runtimePassword = "runtime-password-generated-by-installer",
        string signingKey = "random-signing-key-generated-by-installer-with-at-least-32-bytes",
        string bootstrapPassword = "one-time-bootstrap-secret-generated-by-installer")
        => new(
            version,
            "postgres",
            runtimePassword,
            55432,
            databaseName,
            signingKey,
            bootstrapPassword);

    [Fact]
    public void Builds_loopback_only_connection_and_local_auth_secrets()
    {
        var values = WindowsTrialSecretConfiguration.CreateConfigurationValues(ValidPayload());

        Assert.Equal("local", values["METRA_BACKEND_MODE"]);
        Assert.Contains("Host=127.0.0.1", values["ConnectionStrings:MetraLocal"]);
        Assert.Contains("Port=55432", values["ConnectionStrings:MetraLocal"]);
        Assert.Contains("Database=metra_local", values["ConnectionStrings:MetraLocal"]);
        Assert.Contains("Username=metra_local_api", values["ConnectionStrings:MetraLocal"]);
        Assert.Contains("Password=runtime-password-generated-by-installer", values["ConnectionStrings:MetraLocal"]);
        Assert.DoesNotContain("superuser-secret", values["ConnectionStrings:MetraLocal"]);
        Assert.DoesNotContain("metra_pg_svc", values["ConnectionStrings:MetraLocal"]);
        Assert.Equal("random-signing-key-generated-by-installer-with-at-least-32-bytes",
            values["Authentication:Local:SigningKey"]);
        Assert.Equal("one-time-bootstrap-secret-generated-by-installer",
            values["Authentication:Local:BootstrapPassword"]);
        Assert.False(values.ContainsKey("Authentication:Local:BootstrapUserId"));
    }

    [Theory]
    [InlineData(1, "metra_local", "runtime-password", "a-signing-key-that-is-at-least-thirty-two-bytes-long", "bootstrap-password-is-long-enough")]
    [InlineData(2, "production", "runtime-password", "a-signing-key-that-is-at-least-thirty-two-bytes-long", "bootstrap-password-is-long-enough")]
    [InlineData(2, "metra_local", "", "a-signing-key-that-is-at-least-thirty-two-bytes-long", "bootstrap-password-is-long-enough")]
    [InlineData(2, "metra_local", "runtime-password", "short", "bootstrap-password-is-long-enough")]
    [InlineData(2, "metra_local", "runtime-password", "a-signing-key-that-is-at-least-thirty-two-bytes-long", "short")]
    public void Rejects_unsupported_or_incomplete_vault_payload(
        int version,
        string databaseName,
        string runtimePassword,
        string signingKey,
        string bootstrapPassword)
    {
        Assert.Throws<InvalidOperationException>(() =>
            WindowsTrialSecretConfiguration.CreateConfigurationValues(
                ValidPayload(version, databaseName, runtimePassword, signingKey, bootstrapPassword)));
    }

    [Fact]
    public void Vault_payload_contract_does_not_deserialize_superuser_or_service_account_passwords()
    {
        Assert.Null(typeof(WindowsTrialSecretPayload).GetProperty("DatabaseSuperuserPassword"));
        Assert.Null(typeof(WindowsTrialSecretPayload).GetProperty("ServiceAccountPassword"));
    }

    [Fact]
    public void Rejects_null_payload()
    {
        Assert.Throws<ArgumentNullException>(() =>
            WindowsTrialSecretConfiguration.CreateConfigurationValues(null!));
    }
}
