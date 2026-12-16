using System.Globalization;
using System.Security.Cryptography;

namespace Metra.Api.Infrastructure;

/// <summary>
/// Password hashing primitive for the local METRA identity provider.
/// This class does not create accounts, issue tokens, or decide account state.
/// </summary>
public static class LocalPasswordHasher
{
    public const int MinimumPasswordLength = 8;
    public const int MaximumPasswordLength = 128;
    public const int CurrentIterations = 310_000;
    private const int MinimumAcceptedIterations = 310_000;
    private const int MaximumAcceptedIterations = 2_000_000;
    private const int SaltLength = 16;
    private const int DerivedKeyLength = 32;
    private const string Algorithm = "pbkdf2-sha256";

    public static string Hash(string password)
    {
        ArgumentNullException.ThrowIfNull(password);
        if (password.Length is < MinimumPasswordLength or > MaximumPasswordLength)
            throw new ArgumentOutOfRangeException(nameof(password), "Password length is outside the accepted range.");

        var salt = RandomNumberGenerator.GetBytes(SaltLength);
        var derived = Rfc2898DeriveBytes.Pbkdf2(
            password, salt, CurrentIterations, HashAlgorithmName.SHA256, DerivedKeyLength);

        return string.Join('$',
            Algorithm,
            CurrentIterations.ToString(CultureInfo.InvariantCulture),
            Convert.ToBase64String(salt),
            Convert.ToBase64String(derived));
    }

    public static bool Verify(string password, string? encodedHash)
    {
        if (password is null || password.Length is < MinimumPasswordLength or > MaximumPasswordLength ||
            string.IsNullOrWhiteSpace(encodedHash))
            return false;

        try
        {
            var parts = encodedHash.Split('$');
            if (parts.Length != 4 || !string.Equals(parts[0], Algorithm, StringComparison.Ordinal))
                return false;
            if (!int.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var iterations) ||
                iterations is < MinimumAcceptedIterations or > MaximumAcceptedIterations)
                return false;

            var salt = Convert.FromBase64String(parts[2]);
            var expected = Convert.FromBase64String(parts[3]);
            if (salt.Length != SaltLength || expected.Length != DerivedKeyLength)
                return false;

            var actual = Rfc2898DeriveBytes.Pbkdf2(
                password, salt, iterations, HashAlgorithmName.SHA256, DerivedKeyLength);
            return CryptographicOperations.FixedTimeEquals(actual, expected);
        }
        catch (FormatException)
        {
            return false;
        }
        catch (ArgumentException)
        {
            return false;
        }
    }
}
