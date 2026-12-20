using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting.WindowsServices;
using Npgsql;

namespace Metra.Api.Security;

/// <summary>
/// Loads the isolated Windows trial's DPAPI LocalMachine vault into in-memory
/// configuration. It never writes secrets, logs values, or creates identities.
/// </summary>
public static class WindowsTrialSecretConfiguration
{
    private const int SupportedVaultVersion = 2;
    private const string DefaultVaultPath = @"METRA\\Trial\\postgres-secrets.dpapi";

    public static void LoadInto(ConfigurationManager configuration)
    {
        if (!OperatingSystem.IsWindows() ||
            !string.Equals(configuration["METRA_BACKEND_MODE"], "local", StringComparison.Ordinal))
            return;

        var configuredPath = configuration["METRA_TRIAL_SECRET_FILE"];
        var vaultPath = string.IsNullOrWhiteSpace(configuredPath)
            ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), DefaultVaultPath)
            : Path.GetFullPath(configuredPath);

        if (!File.Exists(vaultPath))
        {
            if (WindowsServiceHelpers.IsWindowsService())
                throw new InvalidOperationException("The METRA Windows service DPAPI vault is missing.");
            return;
        }

        byte[]? encrypted = null;
        byte[]? plaintext = null;
        try
        {
            encrypted = File.ReadAllBytes(vaultPath);
            plaintext = ProtectedData.Unprotect(
                encrypted,
                optionalEntropy: null,
                scope: DataProtectionScope.LocalMachine);

            var payload = JsonSerializer.Deserialize<WindowsTrialSecretPayload>(plaintext, new JsonSerializerOptions { PropertyNameCaseInsensitive = true })
                ?? throw new InvalidOperationException("The METRA Windows service DPAPI vault is invalid.");

            var values = CreateConfigurationValues(payload);
            configuration.AddInMemoryCollection(values);
        }
        catch (CryptographicException)
        {
            throw new InvalidOperationException("The METRA Windows service DPAPI vault could not be decrypted for this machine identity.");
        }
        catch (JsonException)
        {
            throw new InvalidOperationException("The METRA Windows service DPAPI vault contains invalid data.");
        }
        finally
        {
            if (plaintext is not null)
                CryptographicOperations.ZeroMemory(plaintext);
            if (encrypted is not null)
                CryptographicOperations.ZeroMemory(encrypted);
        }
    }

    public static Dictionary<string, string?> CreateConfigurationValues(WindowsTrialSecretPayload payload)
    {
        ArgumentNullException.ThrowIfNull(payload);

        if (payload.Version != SupportedVaultVersion ||
            payload.DatabaseSuperuser != "postgres" ||
            payload.DatabaseName != "metra_local" ||
            payload.Port != 55432 ||
            string.IsNullOrWhiteSpace(payload.RuntimeRolePassword) ||
            string.IsNullOrWhiteSpace(payload.LocalApiSigningKey) ||
            Encoding.UTF8.GetByteCount(payload.LocalApiSigningKey) < 32 ||
            string.IsNullOrWhiteSpace(payload.LocalApiBootstrapPassword) ||
            payload.LocalApiBootstrapPassword.Length is < 16 or > 256)
        {
            throw new InvalidOperationException("The METRA Windows service DPAPI vault is incomplete or has an unsupported format.");
        }

        var connection = new NpgsqlConnectionStringBuilder
        {
            Host = "127.0.0.1",
            Port = payload.Port,
            Database = payload.DatabaseName,
            Username = "metra_local_api",
            Password = payload.RuntimeRolePassword,
            Timeout = 5,
            CommandTimeout = 5,
            Pooling = true,
            MaxPoolSize = 10,
            SslMode = SslMode.Disable
        };

        return new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase)
        {
            ["METRA_BACKEND_MODE"] = "local",
            ["ConnectionStrings:MetraLocal"] = connection.ConnectionString,
            ["Authentication:Local:SigningKey"] = payload.LocalApiSigningKey,
            ["Authentication:Local:BootstrapPassword"] = payload.LocalApiBootstrapPassword
            // BootstrapUserId is deliberately not populated: only the approved
            // first-administrator workflow may bind a real active METRA account.
        };
    }
}

public sealed record WindowsTrialSecretPayload(
    int Version,
    string DatabaseSuperuser,
    string DatabaseSuperuserPassword,
    string ServiceAccount,
    string ServiceAccountPassword,
    string RuntimeRolePassword,
    int Port,
    string DatabaseName,
    string LocalApiSigningKey,
    string LocalApiBootstrapPassword);
