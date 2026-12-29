using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;

namespace Metra.Setup;

internal sealed record PayloadInfo(string Sha256, long Length);

internal static class PayloadArchive
{
    private const string ResourceName = "METRA.Setup.Payload.zip";
    private const long MaximumExpandedBytes = 2L * 1024 * 1024 * 1024;
    private const int MaximumEntries = 100_000;

    private static readonly string[] RequiredFiles =
    [
        "app/mobile.exe",
        "Install-METRA-2027.cmd",
        "Launch-METRA-Installer.ps1",
        "Run-METRA-InstallVisible.ps1",
        "Start-METRA-Deployment-Manager.ps1",
        "Start-METRA-Deployment-Manager.cmd",
        "scripts/windows-trial/Install-MetraPostgresTrial.ps1",
        "scripts/windows-trial/Deploy-MetraAndroidUsb.ps1",
        "scripts/windows-trial/payload/api/Metra.Api.exe",
        "scripts/windows-trial/payload/android/METRA-Android-5plus-USB-Debug.apk",
        "database/local/002_core_baseline.sql",
        "database/seeds/001_role_catalogue.sql"
    ];

    public static PayloadInfo VerifyBundledPayload()
    {
        using var stream = OpenPayload();
        var digest = Convert.ToHexString(SHA256.HashData(stream));
        var expected = GetMetadata("METRA.Payload.SHA256");
        if (expected.Length != 64 || !CryptographicOperations.FixedTimeEquals(
                Convert.FromHexString(digest), Convert.FromHexString(expected)))
        {
            throw new InvalidDataException("The embedded METRA payload SHA-256 does not match the value compiled into the setup executable.");
        }

        stream.Position = 0;
        using var archive = new ZipArchive(stream, ZipArchiveMode.Read, leaveOpen: true);
        ValidateArchive(archive, requirePayloadFiles: true);
        return new PayloadInfo(digest, stream.Length);
    }

    public static string ExtractVerifiedPayload(Action<string> progress)
    {
        var info = VerifyBundledPayload();
        var version = GetMetadata("METRA.Payload.Version");
        var safeVersion = string.Concat(version.Select(c => char.IsLetterOrDigit(c) || c is '-' or '.' ? c : '-'));
        var baseDirectory = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
            "METRA", "InstallerCache");
        Directory.CreateDirectory(baseDirectory);

        var destination = Path.Combine(baseDirectory, $"{safeVersion}-{DateTime.UtcNow:yyyyMMdd-HHmmss}");
        Directory.CreateDirectory(destination);

        progress($"جارٍ فك حزمة METRA الموثقة ({info.Length:N0} بايت)...");
        using var stream = OpenPayload();
        var digest = Convert.ToHexString(SHA256.HashData(stream));
        if (!string.Equals(digest, info.Sha256, StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("The embedded payload changed between verification and extraction.");

        stream.Position = 0;
        using var archive = new ZipArchive(stream, ZipArchiveMode.Read, leaveOpen: false);
        ValidateArchive(archive, requirePayloadFiles: true);

        var root = Path.GetFullPath(destination) + Path.DirectorySeparatorChar;
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long expanded = 0;

        foreach (var entry in archive.Entries)
        {
            var normalized = entry.FullName.Replace('/', Path.DirectorySeparatorChar);
            if (string.IsNullOrWhiteSpace(normalized))
                continue;

            var relative = normalized.TrimEnd(Path.DirectorySeparatorChar);
            EnsureSafeRelativePath(relative);
            if (!seen.Add(relative))
                throw new InvalidDataException($"The installer archive contains a duplicate path: {entry.FullName}");

            expanded = checked(expanded + entry.Length);
            if (expanded > MaximumExpandedBytes)
                throw new InvalidDataException("The installer archive expands beyond the configured safety limit.");

            var target = Path.GetFullPath(Path.Combine(destination, relative));
            if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException($"The installer archive contains a path outside its extraction directory: {entry.FullName}");

            if (entry.FullName.EndsWith("/", StringComparison.Ordinal))
            {
                Directory.CreateDirectory(target);
                continue;
            }

            Directory.CreateDirectory(Path.GetDirectoryName(target)!);
            using var input = entry.Open();
            using var output = new FileStream(target, FileMode.CreateNew, FileAccess.Write, FileShare.None);
            input.CopyTo(output);
        }

        foreach (var required in RequiredFiles)
        {
            var path = Path.Combine(destination, required.Replace('/', Path.DirectorySeparatorChar));
            if (!File.Exists(path))
                throw new InvalidDataException($"The verified METRA package is incomplete. Missing: {required}");
        }

        progress("اكتمل فك الحزمة والتحقق من ملفاتها الأساسية.");
        return destination;
    }

    private static FileStream OpenPayload()
    {
        var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(ResourceName);
        if (stream is null)
            throw new InvalidDataException("The METRA installation payload is missing from this executable.");
        if (!stream.CanSeek)
        {
            var copy = new MemoryStream();
            stream.CopyTo(copy);
            stream.Dispose();
            copy.Position = 0;
            return new FileStreamCopy(copy);
        }
        return new StreamBackedFileStream(stream);
    }

    // Resource streams are seekable for the single-file application bundle. These
    // wrappers keep the call sites stream-only while retaining deterministic disposal.
    private sealed class StreamBackedFileStream(Stream inner) : FileStream("NUL", FileMode.Open, FileAccess.Read, FileShare.Read)
    {
        protected override void Dispose(bool disposing)
        {
            if (disposing) inner.Dispose();
            base.Dispose(disposing);
        }
    }

    private sealed class FileStreamCopy(MemoryStream inner) : FileStream("NUL", FileMode.Open, FileAccess.Read, FileShare.Read)
    {
        protected override void Dispose(bool disposing)
        {
            if (disposing) inner.Dispose();
            base.Dispose(disposing);
        }
    }

    private static string GetMetadata(string key)
    {
        var value = Assembly.GetExecutingAssembly()
            .GetCustomAttributes<AssemblyMetadataAttribute>()
            .FirstOrDefault(a => string.Equals(a.Key, key, StringComparison.Ordinal))
            ?.Value;
        return value ?? string.Empty;
    }

    private static void ValidateArchive(ZipArchive archive, bool requirePayloadFiles)
    {
        if (archive.Entries.Count == 0 || archive.Entries.Count > MaximumEntries)
            throw new InvalidDataException("The embedded METRA archive has an invalid entry count.");

        long expanded = 0;
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var entry in archive.Entries)
        {
            var relative = entry.FullName.Replace('/', Path.DirectorySeparatorChar).TrimEnd(Path.DirectorySeparatorChar);
            if (string.IsNullOrWhiteSpace(relative))
                continue;
            EnsureSafeRelativePath(relative);
            if (!names.Add(relative))
                throw new InvalidDataException($"Duplicate archive entry: {entry.FullName}");

            var unixType = (entry.ExternalAttributes >> 16) & 0xF000;
            if (unixType == 0xA000 || (entry.ExternalAttributes & (int)FileAttributes.ReparsePoint) != 0)
                throw new InvalidDataException($"Links are not permitted in the METRA package: {entry.FullName}");

            expanded = checked(expanded + entry.Length);
            if (expanded > MaximumExpandedBytes)
                throw new InvalidDataException("The embedded METRA archive expands beyond the configured safety limit.");
        }

        if (requirePayloadFiles)
        {
            foreach (var required in RequiredFiles)
            {
                var expected = required.Replace('/', Path.DirectorySeparatorChar);
                if (!names.Contains(expected))
                    throw new InvalidDataException($"The package does not contain required file: {required}");
            }
        }
    }

    private static void EnsureSafeRelativePath(string relative)
    {
        if (Path.IsPathRooted(relative) ||
            relative.Contains(':', StringComparison.Ordinal) ||
            relative.StartsWith(Path.DirectorySeparatorChar) ||
            relative.Split(Path.DirectorySeparatorChar).Any(part => part is "" or "." or ".."))
        {
            throw new InvalidDataException($"Unsafe path in METRA installation package: {relative}");
        }
    }
}