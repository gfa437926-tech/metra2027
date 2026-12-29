using System.Diagnostics;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;

namespace Metra.Setup;

internal static class PlatformToolsInstaller
{
    private const string ResourceName = "METRA.Setup.PlatformTools.zip";
    private const string ExpectedSha256 = "89D108360A3BF2924D3BEA837239EDACCC22FD6FF5BEFD3787C4348A9FE4F09D";
    private const long MaximumExpandedBytes = 64L * 1024 * 1024;
    private const string VersionFolder = "platform-tools-r37.0.3";

    public static string VerifyBundledArchive()
    {
        using var resource = OpenResource();
        var actualHash = Convert.ToHexString(SHA256.HashData(resource));
        if (!string.Equals(actualHash, ExpectedSha256, StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("Android Platform-Tools ZIP failed its pinned SHA-256 check.");
        return actualHash;
    }

    public static string EnsureInstalled(Action<string> progress)
    {
        _ = VerifyBundledArchive();
        var alreadyAvailable = FindExistingAdb();
        if (alreadyAvailable is not null)
        {
            var version = RunAdbVersion(alreadyAvailable);
            progress($"أدوات Android موجودة مسبقاً ولم يتم تغييرها: {version}");
            return alreadyAvailable;
        }

        using var resource = OpenResource();
        resource.Position = 0;

        var root = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "METRA", "Android");
        Directory.CreateDirectory(root);
        var destination = Path.Combine(root, VersionFolder);
        if (Directory.Exists(destination))
        {
            var existingAdb = Path.Combine(destination, "platform-tools", "adb.exe");
            if (File.Exists(existingAdb))
            {
                var version = RunAdbVersion(existingAdb);
                progress($"أدوات Android الخاصة بـMETRA موجودة مسبقاً: {version}");
                return existingAdb;
            }
            throw new IOException($"يوجد مجلد أدوات Android غير مكتمل، ولم يجرِ تعديله: {destination}");
        }

        progress("جارٍ تجهيز أدوات Android USB الرسمية (ADB) والتحقق من أرشيفها...");
        Directory.CreateDirectory(destination);
        using var archive = new ZipArchive(resource, ZipArchiveMode.Read, leaveOpen: false);
        var basePath = Path.GetFullPath(destination) + Path.DirectorySeparatorChar;
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long expanded = 0;

        foreach (var entry in archive.Entries)
        {
            var relative = entry.FullName.Replace('/', Path.DirectorySeparatorChar).TrimEnd(Path.DirectorySeparatorChar);
            if (string.IsNullOrWhiteSpace(relative)) continue;
            if (Path.IsPathRooted(relative) || relative.Contains(':') ||
                relative.Split(Path.DirectorySeparatorChar).Any(x => x is "" or "." or ".."))
                throw new InvalidDataException($"Unsafe Android Platform-Tools archive path: {entry.FullName}");
            if (!seen.Add(relative))
                throw new InvalidDataException($"Duplicate Android Platform-Tools archive entry: {entry.FullName}");

            var unixType = (entry.ExternalAttributes >> 16) & 0xF000;
            if (unixType == 0xA000 || (entry.ExternalAttributes & (int)FileAttributes.ReparsePoint) != 0)
                throw new InvalidDataException($"Links are not permitted in Android Platform-Tools: {entry.FullName}");

            expanded = checked(expanded + entry.Length);
            if (expanded > MaximumExpandedBytes)
                throw new InvalidDataException("Android Platform-Tools archive exceeded the allowed extraction size.");

            var target = Path.GetFullPath(Path.Combine(destination, relative));
            if (!target.StartsWith(basePath, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("Android Platform-Tools archive attempted to escape its destination.");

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

        var adbPath = Path.Combine(destination, "platform-tools", "adb.exe");
        var required = new[] { adbPath,
            Path.Combine(destination, "platform-tools", "AdbWinApi.dll"),
            Path.Combine(destination, "platform-tools", "AdbWinUsbApi.dll"),
            Path.Combine(destination, "platform-tools", "NOTICE.txt") };
        foreach (var file in required)
        {
            if (!File.Exists(file))
                throw new InvalidDataException($"Android Platform-Tools archive is incomplete: {Path.GetFileName(file)}");
        }

        var installedVersion = RunAdbVersion(adbPath);
        progress($"تم تجهيز ADB بنجاح: {installedVersion}");
        return adbPath;
    }

    private static Stream OpenResource()
    {
        var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(ResourceName);
        if (stream is null)
            throw new InvalidDataException("The pinned Android Platform-Tools payload is missing from this setup executable.");
        if (stream.CanSeek) return stream;
        var copy = new MemoryStream();
        stream.CopyTo(copy);
        stream.Dispose();
        copy.Position = 0;
        return copy;
    }

    private static string? FindExistingAdb()
    {
        var candidates = new List<string>();
        var path = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
        candidates.AddRange(path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
            .Select(folder => Path.Combine(folder.Trim(), "adb.exe")));
        candidates.Add(Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "METRA", "Android", VersionFolder, "platform-tools", "adb.exe"));

        foreach (var root in new[]
        {
            Environment.GetEnvironmentVariable("ANDROID_SDK_ROOT"),
            Environment.GetEnvironmentVariable("ANDROID_HOME"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Android", "Sdk")
        })
        {
            if (!string.IsNullOrWhiteSpace(root))
                candidates.Add(Path.Combine(root, "platform-tools", "adb.exe"));
        }

        foreach (var candidate in candidates.Distinct(StringComparer.OrdinalIgnoreCase))
        {
            if (!File.Exists(candidate)) continue;
            try
            {
                _ = RunAdbVersion(candidate);
                return candidate;
            }
            catch { }
        }
        return null;
    }

    private static string RunAdbVersion(string path)
    {
        using var process = new Process
        {
            StartInfo = new ProcessStartInfo
            {
                FileName = path,
                Arguments = "version",
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            }
        };
        process.Start();
        var outputTask = process.StandardOutput.ReadToEndAsync();
        var errorTask = process.StandardError.ReadToEndAsync();
        if (!process.WaitForExit(15000))
        {
            try { process.Kill(true); } catch { }
            throw new TimeoutException("ADB version check timed out.");
        }
        var output = outputTask.GetAwaiter().GetResult() + errorTask.GetAwaiter().GetResult();
        if (process.ExitCode != 0 || !output.Contains("Android Debug Bridge", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("The discovered adb.exe failed its version check.");
        return output.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? "ADB";
    }
}