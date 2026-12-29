using System.Reflection;
using System.Windows.Forms;

namespace Metra.Setup;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Any(a => string.Equals(a, "--verify-only", StringComparison.OrdinalIgnoreCase)))
        {
            try
            {
                var info = PayloadArchive.VerifyBundledPayload();
                var platformToolsHash = PlatformToolsInstaller.VerifyBundledArchive();
                Console.WriteLine($"METRA_SETUP_PAYLOAD_OK sha256={info.Sha256} bytes={info.Length} adb_sha256={platformToolsHash}");
                return 0;
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"METRA_SETUP_PAYLOAD_INVALID: {ex}");
                return 20;
            }
        }

        ApplicationConfiguration.Initialize();
        Application.Run(new SetupForm());
        return 0;
    }
}