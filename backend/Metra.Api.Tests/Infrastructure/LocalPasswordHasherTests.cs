using Metra.Api.Infrastructure;
using Xunit;

namespace Metra.Api.Tests.Infrastructure;

public sealed class LocalPasswordHasherTests
{
    [Fact]
    public void Hashes_and_verifies_the_original_password()
    {
        const string password = "Metra-Local!2026";

        var hash = LocalPasswordHasher.Hash(password);

        Assert.StartsWith("pbkdf2-sha256$310000$", hash, StringComparison.Ordinal);
        Assert.True(LocalPasswordHasher.Verify(password, hash));
        Assert.False(LocalPasswordHasher.Verify("Metra-Local!2027", hash));
    }

    [Fact]
    public void Uses_a_fresh_random_salt_for_each_hash()
    {
        const string password = "Metra-Local!2026";

        var first = LocalPasswordHasher.Hash(password);
        var second = LocalPasswordHasher.Hash(password);

        Assert.NotEqual(first, second);
        Assert.True(LocalPasswordHasher.Verify(password, first));
        Assert.True(LocalPasswordHasher.Verify(password, second));
    }

    [Theory]
    [InlineData("")]
    [InlineData("short")]
    [InlineData("pbkdf2-sha256$1$YWJj$YWJj")]
    [InlineData("pbkdf2-sha256$310000$not-base64$not-base64")]
    [InlineData("other$310000$AAAAAAAAAAAAAAAAAAAAAA==$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=")]
    public void Rejects_malformed_or_weak_hashes(string encodedHash)
    {
        Assert.False(LocalPasswordHasher.Verify("Metra-Local!2026", encodedHash));
    }

    [Fact]
    public void Rejects_passwords_outside_the_supported_length()
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => LocalPasswordHasher.Hash("short"));
        Assert.Throws<ArgumentOutOfRangeException>(() => LocalPasswordHasher.Hash(new string('x', 129)));
        Assert.False(LocalPasswordHasher.Verify("short", "pbkdf2-sha256$310000$AAAAAAAAAAAAAAAAAAAAAA==$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="));
    }

    [Fact]
    public void Does_not_trim_or_normalize_passwords()
    {
        const string password = "  Metra-Local!2026  ";
        var hash = LocalPasswordHasher.Hash(password);

        Assert.True(LocalPasswordHasher.Verify(password, hash));
        Assert.False(LocalPasswordHasher.Verify(password.Trim(), hash));
    }
}
