using System.Diagnostics;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Metra.Setup;

internal sealed class SetupForm : Form
{
    private const string PostgresService = "METRA_PostgreSQL_Trial";
    private const string ApiService = "METRA_API_TRIAL";
    private const string PostgresArchiveSidecar =
        "https://get.enterprisedb.com/postgresql/postgresql-17.12-3-windows-x64-binaries.zip.sha256";
    private readonly TextBox _log = new();
    private readonly Label _status = new();
    private readonly ProgressBar _progress = new();
    private readonly Button _openApp = new();
    private readonly Button _openManager = new();
    private readonly Button _openLogs = new();
    private readonly Button _retry = new();
    private string? _packageRoot;
    private string? _logDirectory;
    private string? _bootstrapLog;
    private string? _adbPath;
    private bool _busy;

    public SetupForm()
    {
        Text = "METRA 2027 — مثبت تجريبي بنقرة واحدة";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new System.Drawing.Size(790, 570);
        Size = new System.Drawing.Size(900, 660);
        RightToLeft = RightToLeft.Yes;
        RightToLeftLayout = true;
        Font = new System.Drawing.Font("Segoe UI", 10);
        BackColor = System.Drawing.Color.FromArgb(246, 249, 253);

        var title = new Label
        {
            Text = "تثبيت METRA 2027 التجريبية والتحقق من المتطلبات",
            AutoSize = false,
            Dock = DockStyle.Top,
            Height = 54,
            Font = new System.Drawing.Font("Segoe UI", 18, System.Drawing.FontStyle.Bold),
            TextAlign = System.Drawing.ContentAlignment.MiddleRight,
            Padding = new Padding(18, 4, 18, 4)
        };

        var intro = new Label
        {
            Text = "ملف واحد يضم حزمة METRA التجريبية. يفحص Windows والاتصال والمساحة، ويثبت PostgreSQL و.NET API وأدوات USB ويتحقق من سلامة الملفات والخدمات. لا يغيّر أي تثبيت PostgreSQL مستقل. هذه ليست نسخة إنتاج موقعة، وإنشاء المدير الأول ما زال محجوباً.",
            Dock = DockStyle.Top,
            Height = 66,
            Padding = new Padding(20, 5, 20, 5),
            TextAlign = System.Drawing.ContentAlignment.MiddleRight
        };

        _status.Text = "يتم تجهيز معالج التثبيت...";
        _status.Dock = DockStyle.Top;
        _status.Height = 36;
        _status.Padding = new Padding(20, 0, 20, 0);
        _status.Font = new System.Drawing.Font("Segoe UI", 10, System.Drawing.FontStyle.Bold);

        _progress.Dock = DockStyle.Top;
        _progress.Height = 18;
        _progress.Style = ProgressBarStyle.Marquee;
        _progress.MarqueeAnimationSpeed = 22;

        _log.Multiline = true;
        _log.ReadOnly = true;
        _log.WordWrap = true;
        _log.ScrollBars = ScrollBars.Vertical;
        _log.Dock = DockStyle.Fill;
        _log.RightToLeft = RightToLeft.Yes;
        _log.Font = new System.Drawing.Font("Consolas", 9.5f);
        _log.BackColor = System.Drawing.Color.White;

        var actions = new FlowLayoutPanel
        {
            Dock = DockStyle.Bottom,
            Height = 64,
            FlowDirection = FlowDirection.RightToLeft,
            Padding = new Padding(12),
            WrapContents = false
        };

        ConfigureButton(_openApp, "فتح METRA", 125);
        ConfigureButton(_openManager, "مدير الهاتف USB", 160);
        ConfigureButton(_openLogs, "فتح السجلات", 125);
        ConfigureButton(_retry, "إعادة الفحص", 120);
        _openApp.Enabled = false;
        _openManager.Enabled = false;
        _retry.Enabled = false;

        _openApp.Click += (_, _) => OpenDesktopApp();
        _openManager.Click += (_, _) => OpenDeploymentManager();
        _openLogs.Click += (_, _) => OpenLogs();
        _retry.Click += async (_, _) => await RunSetupAsync();

        actions.Controls.AddRange([_openApp, _openManager, _openLogs, _retry]);

        Controls.Add(_log);
        Controls.Add(actions);
        Controls.Add(_progress);
        Controls.Add(_status);
        Controls.Add(intro);
        Controls.Add(title);

        Shown += async (_, _) => await RunSetupAsync();
        FormClosing += (_, e) =>
        {
            if (_busy)
            {
                var answer = MessageBox.Show(
                    "التثبيت أو التحقق ما زال جارياً. إغلاق النافذة لن يحذف الملفات، لكنه سيوقف متابعة الحالة. هل تريد الإغلاق؟",
                    "METRA 2027", MessageBoxButtons.YesNo, MessageBoxIcon.Warning);
                if (answer != DialogResult.Yes) e.Cancel = true;
            }
        };
    }

    private static void ConfigureButton(Button button, string text, int width)
    {
        button.Text = text;
        button.Width = width;
        button.Height = 36;
        button.Margin = new Padding(6, 0, 6, 0);
        button.Enabled = true;
    }

    private async Task RunSetupAsync()
    {
        if (_busy) return;
        _busy = true;
        _retry.Enabled = false;
        _openApp.Enabled = false;
        _openManager.Enabled = false;
        _progress.Visible = true;
        SetStatus("الفحص التلقائي قيد التنفيذ...");
        try
        {
            Log("بدء معالج METRA 2027.");
            var payload = PayloadArchive.VerifyBundledPayload();
            Log($"سلامة الحزمة المضمنة: ناجحة — SHA-256 {payload.Sha256}.");
            Log($"حجم الحزمة المضغوطة: {payload.Length:N0} بايت.");
            var adbHash = PlatformToolsInstaller.VerifyBundledArchive();
            Log($"أرشيف Android Platform-Tools: SHA-256 {adbHash} مطابق.");

            await CheckPrerequisitesAsync();

            var existing = GetExistingMetraServices();
            if (existing.Count > 0)
            {
                Log("تم العثور على خدمة METRA سابقة. لن ننفذ تثبيتاً فوقها أو نعيد تهيئة قاعدة البيانات.");
                await VerifyExistingInstallationAsync(existing);
                return;
            }

            CheckReservedPathsAreFresh();
            CheckTrialPortsAreAvailable();

            var package = PayloadArchive.ExtractVerifiedPayload(Log);
            _packageRoot = package;
            Log($"تم تجهيز ملفات البرنامج في: {package}");
            _adbPath = PlatformToolsInstaller.EnsureInstalled(Log);

            await RunElevatedInstallerAsync(package);
            await VerifyFreshInstallationAsync(package);
            await TryDeployPhoneAsync(package);

            SetStatus("اكتمل تثبيت مكونات METRA والتحقق منها.");
            Log("اكتملت مرحلة تثبيت الكمبيوتر والتحقق من PostgreSQL و.NET API.");
            Log("تنبيه: حالة الخادم الحالية قد تتطلب إنشاء المدير الأول بعد اعتماد آلية الحسابات والصلاحيات. لن ينشئ المثبت مديراً افتراضياً ولن يمنح صلاحيات تلقائياً.");
            CreateShortcuts(package);
            _openApp.Enabled = true;
            _openManager.Enabled = true;
        }
        catch (OperationCanceledException)
        {
            SetStatus("ألغى المستخدم العملية.");
            Log("تم إلغاء العملية. لم ينفذ المعالج حذفاً تلقائياً لأي قاعدة بيانات أو خدمة.");
        }
        catch (Exception ex)
        {
            SetStatus("توقف التثبيت بسبب مشكلة تحتاج إلى مراجعة.");
            Log("خطأ: " + ex.Message);
            Log(ex.ToString());
            if (!string.IsNullOrWhiteSpace(_bootstrapLog))
                Log("سجل التثبيت: " + _bootstrapLog);
        }
        finally
        {
            _busy = false;
            _progress.Visible = false;
            _retry.Enabled = true;
        }
    }

    private async Task CheckPrerequisitesAsync()
    {
        SetStatus("1/5 — فحص Windows والمتطلبات...");
        Log("فحص نظام التشغيل والمعمارية وPowerShell والمساحة والاتصال.");

        if (!OperatingSystem.IsWindowsVersionAtLeast(10, 0, 17763))
            throw new InvalidOperationException("يتطلب مثبت METRA إصدار Windows 10 build 17763 أو أحدث.");
        if (!Environment.Is64BitOperatingSystem)
            throw new InvalidOperationException("هذه الحزمة مخصصة لنظام Windows 64-bit.");
        if (!Environment.Is64BitProcess)
            throw new InvalidOperationException("شغّل نسخة المثبت x64 على Windows 64-bit.");
        var powershell = GetWindowsPowerShell();
        if (!File.Exists(powershell))
            throw new FileNotFoundException("لم يتم العثور على Windows PowerShell 5.1.", powershell);

        var programData = Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);
        var driveRoot = Path.GetPathRoot(programData);
        if (string.IsNullOrWhiteSpace(driveRoot))
            throw new InvalidOperationException("تعذر تحديد قرص مجلد ProgramData.");
        var drive = new DriveInfo(driveRoot);
        if (!drive.IsReady || drive.AvailableFreeSpace < 3L * 1024 * 1024 * 1024)
            throw new InvalidOperationException("يلزم توفر 3 GB على الأقل من المساحة الحرة على قرص Windows/ProgramData.");

        using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(25) };
        using var response = await client.GetAsync(PostgresArchiveSidecar, HttpCompletionOption.ResponseHeadersRead);
        if (!response.IsSuccessStatusCode)
            throw new HttpRequestException($"تعذر الوصول إلى مصدر PostgreSQL الرسمي. HTTP {(int)response.StatusCode}.");
        Log("اتصال HTTPS بمصدر PostgreSQL الرسمي: ناجح. سيتحقق سكربت التثبيت من SHA-256 وتوقيعات الناشر قبل الاستخدام.");
        Log("الاعتماديات: واجهة .NET API مضمنة ذاتياً؛ يفحص سكربت التثبيت Visual C++ ويثبتها من Microsoft عند الحاجة.");
    }

    private List<string> GetExistingMetraServices()
    {
        var found = new List<string>();
        foreach (var service in new[] { PostgresService, ApiService })
        {
            var result = RunCapture(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "sc.exe"), $"query {service}");
            if (result.ExitCode == 0 && !result.Output.Contains("1060", StringComparison.OrdinalIgnoreCase))
                found.Add(service + ":" + (result.Output.Contains("RUNNING", StringComparison.OrdinalIgnoreCase) ? "RUNNING" : "PRESENT"));
        }
        return found;
    }

    private async Task VerifyExistingInstallationAsync(List<string> existing)
    {
        var hasPostgres = existing.Any(x => x.StartsWith(PostgresService + ":", StringComparison.Ordinal));
        var hasApi = existing.Any(x => x.StartsWith(ApiService + ":", StringComparison.Ordinal));
        if (!hasPostgres || !hasApi)
            throw new InvalidOperationException("عُثر على تثبيت METRA سابق أو جزئي. أوقفنا التثبيت الجديد حمايةً للبيانات. افتح C:\\ProgramData\\METRA\\Logs لمراجعة السجلات؛ لا تستخدم إعادة التثبيت فوقه.");

        SetStatus("تم العثور على METRA سابقة؛ يجري التحقق دون إعادة تثبيت...");
        await VerifyServicesAndApiAsync();
        var setup = await ReadSetupStatusAsync();
        var state = ValidateSetupState(setup);
        Log($"حالة قاعدة METRA الحالية: {state}.");
        Log("التثبيت الموجود يجتاز فحوص الخدمة والاتصال. لم تتم إعادة تهيئة قاعدة البيانات أو تغيير أي خدمة.");
        _packageRoot = FindExistingPackageRoot();
        if (_packageRoot is not null)
        {
            _adbPath = PlatformToolsInstaller.EnsureInstalled(Log);
            CreateShortcuts(_packageRoot);
            _openApp.Enabled = true;
            _openManager.Enabled = true;
            Log("تم العثور على ملفات نسخة METRA المحلية.");
        }
        else
        {
            Log("الخادم يعمل، لكن لم نعثر على ملفات واجهة الكمبيوتر في مجلد المثبت الحالي. لم ننفذ أي تحديث أو استبدال.");
        }
        SetStatus("تثبيت METRA موجود ويعمل؛ لم يتم إجراء تثبيت جديد.");
    }

    private string? FindExistingPackageRoot()
    {
        var root = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "METRA", "Installations");
        if (!Directory.Exists(root)) return null;
        foreach (var directory in Directory.GetDirectories(root)
                     .OrderByDescending(Directory.GetCreationTimeUtc))
        {
            if (File.Exists(Path.Combine(directory, "app", "mobile.exe")) &&
                File.Exists(Path.Combine(directory, "Start-METRA-Deployment-Manager.ps1")))
                return directory;
        }
        return null;
    }

    private void CheckReservedPathsAreFresh()
    {
        var programFiles = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        var programData = Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);
        var paths = new[]
        {
            Path.Combine(programFiles, "METRA", "PostgreSQL", "17.12"),
            Path.Combine(programData, "METRA", "PostgreSQL", "17.12", "data"),
            Path.Combine(programData, "METRA", "Trial")
        };

        foreach (var path in paths)
        {
            if (Directory.Exists(path) && Directory.EnumerateFileSystemEntries(path, "*", SearchOption.AllDirectories).Any())
                throw new InvalidOperationException($"تم العثور على ملفات في مسار METRA محجوز مسبقاً: {path}. أوقفنا التثبيت دون حذفها أو تعديلها.");
        }
    }

    private static void CheckTrialPortsAreAvailable()
    {
        foreach (var port in new[] { 55432, 5000 })
        {
            var listener = new TcpListener(IPAddress.Loopback, port);
            try { listener.Start(); }
            catch (SocketException)
            {
                throw new InvalidOperationException($"المنفذ المحلي {port} مستخدم حالياً. لم يوقف المثبت أي برنامج أو خدمة.");
            }
            finally { listener.Stop(); }
        }
    }

    private async Task RunElevatedInstallerAsync(string packageRoot)
    {
        SetStatus("2/5 — تشغيل المثبت بصلاحيات Windows...");
        _logDirectory = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
            "METRA", "Logs");
        Directory.CreateDirectory(_logDirectory);
        var stamp = DateTime.Now.ToString("yyyyMMdd-HHmmss-fff");
        var statusPath = Path.Combine(_logDirectory, $"setup-{stamp}-status.json");
        _bootstrapLog = Path.Combine(_logDirectory, $"setup-{stamp}.log");
        File.WriteAllText(statusPath, JsonSerializer.Serialize(new { status = "starting", message = "تهيئة عملية تثبيت METRA." }), Encoding.UTF8);

        var installer = Path.Combine(packageRoot, "scripts", "windows-trial", "Install-MetraPostgresTrial.ps1");
        var runner = Path.Combine(packageRoot, "Run-METRA-InstallVisible.ps1");
        if (!File.Exists(installer) || !File.Exists(runner))
            throw new FileNotFoundException("ملفات تشغيل مثبت METRA غير مكتملة.");

        var command = "& " + PsQuote(runner) +
                      " -InstallerPath " + PsQuote(installer) +
                      " -StatusPath " + PsQuote(statusPath) +
                      " -LogPath " + PsQuote(_bootstrapLog) +
                      " -NonInteractive";
        var encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(command));
        var start = new ProcessStartInfo
        {
            FileName = GetWindowsPowerShell(),
            Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand " + encoded,
            WorkingDirectory = packageRoot,
            UseShellExecute = true,
            Verb = "runas",
            WindowStyle = ProcessWindowStyle.Normal
        };

        Log("سيظهر طلب موافقة Windows (UAC) مرة واحدة لتثبيت خدمة PostgreSQL و.NET.");
        Process? elevated;
        try { elevated = Process.Start(start); }
        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            throw new OperationCanceledException("تم إلغاء موافقة Windows على صلاحيات المسؤول.", ex);
        }
        if (elevated is null)
            throw new InvalidOperationException("تعذر تشغيل معالج التثبيت المرتفع.");

        using (elevated)
        {
            var deadline = DateTime.UtcNow.AddMinutes(90);
            var lastMessage = string.Empty;
            while (DateTime.UtcNow < deadline)
            {
                var status = TryReadStatus(statusPath);
                if (status is not null && !string.IsNullOrWhiteSpace(status.Value.Message) &&
                    !string.Equals(status.Value.Message, lastMessage, StringComparison.Ordinal))
                {
                    lastMessage = status.Value.Message;
                    Log("المثبت: " + lastMessage);
                }

                if (status?.Status == "success")
                {
                    await elevated.WaitForExitAsync();
                    if (elevated.ExitCode != 0)
                        throw new InvalidOperationException($"ملف الحالة يشير إلى نجاح، لكن عملية التثبيت انتهت بالرمز {elevated.ExitCode}.");
                    return;
                }

                if (status?.Status == "failed")
                    throw new InvalidOperationException("فشل مثبت PostgreSQL و.NET: " + (status.Value.Message ?? "لا توجد تفاصيل."));
                if (elevated.HasExited && status?.Status is not ("success" or "failed"))
                    throw new InvalidOperationException($"انتهت عملية المثبت بالرمز {elevated.ExitCode} دون حالة نجاح موثقة.");
                await Task.Delay(1200);
            }
            throw new TimeoutException("تجاوز التثبيت 90 دقيقة. لم ينفذ المعالج حذفاً تلقائياً؛ افحص ملفات السجل قبل أي محاولة أخرى.");
        }
    }

    private async Task VerifyFreshInstallationAsync(string packageRoot)
    {
        SetStatus("3/5 — التحقق من PostgreSQL و.NET API...");
        await VerifyServicesAndApiAsync();

        var setup = await ReadSetupStatusAsync();
        var state = ValidateSetupState(setup);
        var canSignIn = setup.TryGetProperty("canSignIn", out var signInElement) && signInElement.ValueKind == JsonValueKind.True;
        Log($"حالة الإعداد الأولي للخادم: {state}.");
        if (state == "administrator_setup_required" || !canSignIn)
            Log("تم تجهيز قاعدة البيانات والخدمة، لكن تسجيل الدخول يبقى مغلقاً حتى تنفيذ واعتماد إنشاء المدير الأول وحسابات المستخدمين والصلاحيات.");
        else
            Log("فحص حالة الإعداد الأولي اكتمل. راجع واجهة التطبيق قبل اعتماد أي صلاحية تشغيلية.");

        var desktop = Path.Combine(packageRoot, "app", "mobile.exe");
        if (!File.Exists(desktop))
            throw new FileNotFoundException("ملف تطبيق METRA للكمبيوتر غير موجود بعد التثبيت.", desktop);
        _packageRoot = packageRoot;
        SetStatus("تم تثبيت مكونات الكمبيوتر والتحقق من الخدمات. قد يبقى إنشاء المدير الأول مطلوباً.");
    }

    private async Task VerifyServicesAndApiAsync()
    {
        var postgres = await WaitForServiceAsync(PostgresService, TimeSpan.FromSeconds(30));
        var api = await WaitForServiceAsync(ApiService, TimeSpan.FromSeconds(30));
        if (!postgres)
            throw new InvalidOperationException("خدمة PostgreSQL الخاصة بـMETRA غير موجودة أو لا تعمل.");
        if (!api)
            throw new InvalidOperationException("خدمة METRA .NET API غير موجودة أو لا تعمل.");

        using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };
        using var health = await client.GetAsync("http://127.0.0.1:5000/api/v1/health");
        health.EnsureSuccessStatusCode();
        using var healthJson = await JsonDocument.ParseAsync(await health.Content.ReadAsStreamAsync());
        var healthStatus = healthJson.RootElement.TryGetProperty("status", out var value) ? value.GetString() : null;
        if (!string.Equals(healthStatus, "healthy", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("رد فحص صحة API لا يشير إلى healthy.");

        Log("PostgreSQL: Running.");
        Log(".NET API: Running.");
        Log("API health endpoint: healthy.");
    }

    private static async Task<bool> WaitForServiceAsync(string name, TimeSpan timeout)
    {
        var end = DateTime.UtcNow + timeout;
        while (DateTime.UtcNow < end)
        {
            var result = RunCapture(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "sc.exe"), $"query {name}");
            if (result.ExitCode == 0 && result.Output.Contains("RUNNING", StringComparison.OrdinalIgnoreCase))
                return true;
            await Task.Delay(1500);
        }
        return false;
    }

    private static string ValidateSetupState(JsonElement setup)
    {
        var state = setup.TryGetProperty("state", out var value)
            ? value.GetString() ?? "unknown"
            : "unknown";
        var supported = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "administrator_setup_required",
            "legacy_auth_configured",
            "bootstrap_account_unavailable"
        };
        if (!supported.Contains(state))
            throw new InvalidOperationException($"قاعدة البيانات أو المخطط غير جاهزين: {state}.");
        return state;
    }

    private static async Task<JsonElement> ReadSetupStatusAsync()
    {
        using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(8) };
        using var response = await client.GetAsync("http://127.0.0.1:5000/api/v1/setup/local/status");
        response.EnsureSuccessStatusCode();
        using var document = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync());
        return document.RootElement.Clone();
    }

    private static (string Status, string? Message)? TryReadStatus(string path)
    {
        try
        {
            using var document = JsonDocument.Parse(File.ReadAllText(path));
            var root = document.RootElement;
            var status = root.TryGetProperty("status", out var s) ? s.GetString() ?? "" : "";
            var message = root.TryGetProperty("message", out var m) ? m.GetString() : null;
            return (status, message);
        }
        catch { return null; }
    }

    private async Task TryDeployPhoneAsync(string packageRoot)
    {
        if (string.IsNullOrWhiteSpace(_adbPath) || !File.Exists(_adbPath)) return;

        var devices = RunCapture(_adbPath, "devices -l");
        if (devices.ExitCode != 0)
        {
            Log("تعذر فحص الهاتف عبر ADB: " + devices.Output.Trim());
            return;
        }

        var lines = devices.Output.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
        var physical = lines.Where(line =>
            System.Text.RegularExpressions.Regex.IsMatch(
                line, @"^\S+\s+(device|unauthorized|offline)(\s+.*)?$") &&
            !line.StartsWith("emulator-", StringComparison.OrdinalIgnoreCase) &&
            !line.StartsWith("localhost:", StringComparison.OrdinalIgnoreCase) &&
            line.Contains("usb:", StringComparison.OrdinalIgnoreCase)).ToArray();

        if (physical.Length == 0)
        {
            Log("لم يتم اكتشاف هاتف USB. يمكنك وصله لاحقاً، وتفعيل تصحيح USB، ثم استخدام «مدير الهاتف USB».");
            return;
        }
        if (physical.Any(line => line.Contains("unauthorized", StringComparison.OrdinalIgnoreCase)))
        {
            Log("الهاتف ظاهر لكنه غير مصرح. افتح قفل الهاتف ووافق على نافذة USB debugging RSA؛ لن نتجاوز موافقة الهاتف.");
            return;
        }
        if (physical.Length != 1 || !physical[0].Contains(" device", StringComparison.Ordinal))
        {
            Log("تم اكتشاف أكثر من هاتف أو حالة اتصال غير مستقرة. لم نختر جهازاً تلقائياً.");
            return;
        }

        var script = Path.Combine(packageRoot, "scripts", "windows-trial", "Deploy-MetraAndroidUsb.ps1");
        var apk = Path.Combine(packageRoot, "scripts", "windows-trial", "payload", "android", "METRA-Android-5plus-USB-Debug.apk");
        if (!File.Exists(script) || !File.Exists(apk))
        {
            Log("ملفات تثبيت Android غير مكتملة؛ تخطينا التثبيت على الهاتف.");
            return;
        }

        SetStatus("4/5 — تثبيت Android عبر USB...");
        Log("تم العثور على هاتف USB واحد مصرح به. جارٍ إنشاء نفق ADB وتثبيت التطبيق والتحقق من تشغيله.");
        var command = "& " + PsQuote(script) + " -ApkPath " + PsQuote(apk);
        var encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(command));
        using var process = new Process
        {
            StartInfo = new ProcessStartInfo
            {
                FileName = GetWindowsPowerShell(),
                Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand " + encoded,
                WorkingDirectory = packageRoot,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            }
        };
        process.Start();
        var stdout = process.StandardOutput.ReadToEndAsync();
        var stderr = process.StandardError.ReadToEndAsync();
        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(8));
        try { await process.WaitForExitAsync(timeout.Token); }
        catch (OperationCanceledException)
        {
            try { process.Kill(true); } catch { }
            Log("تجاوز تثبيت الهاتف ثماني دقائق. افحص الهاتف وكابل USB قبل إعادة المحاولة.");
            return;
        }
        var stdoutText = await stdout;
        var stderrText = await stderr;
        var output = stdoutText + stderrText;
        foreach (var line in output.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            Log("ADB: " + line);
        if (process.ExitCode == 0)
            Log("نجح تثبيت METRA على الهاتف والتحقق من حزمة التطبيق ونفق USB.");
        else
            Log($"لم يكتمل تثبيت الهاتف (رمز {process.ExitCode}). بقيت نسخة الكمبيوتر مثبتة ويمكن إعادة المحاولة من مدير الهاتف.");
    }

    private void CreateShortcuts(string packageRoot)
    {
        try
        {
            var programs = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "Microsoft", "Windows", "Start Menu", "Programs", "METRA 2027");
            Directory.CreateDirectory(programs);
            var desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            var app = Path.Combine(packageRoot, "app", "mobile.exe");
            var manager = Path.Combine(packageRoot, "Start-METRA-Deployment-Manager.ps1");
            CreateShortcut(Path.Combine(programs, "METRA 2027.lnk"), app, "METRA 2027 desktop application");
            CreateShortcut(Path.Combine(programs, "METRA USB Deployment Manager.lnk"),
                GetWindowsPowerShell(), "METRA USB deployment manager",
                "-NoLogo -NoProfile -ExecutionPolicy Bypass -File \"" + manager.Replace("\"", "\"\"") + "\"",
                packageRoot);
            CreateShortcut(Path.Combine(desktop, "METRA 2027.lnk"), app, "METRA 2027 desktop application");
            Log("تم إنشاء اختصارات METRA في قائمة Start وعلى سطح المكتب.");
        }
        catch (Exception ex)
        {
            Log("تعذر إنشاء اختصار Windows تلقائياً: " + ex.Message);
        }
    }

    private static void CreateShortcut(string shortcutPath, string target, string description,
        string arguments = "", string? workingDirectory = null)
    {
        object? shell = null;
        object? shortcut = null;
        try
        {
            var shellType = Type.GetTypeFromProgID("WScript.Shell", throwOnError: true)!;
            shell = Activator.CreateInstance(shellType)!;
            dynamic shellObject = shell;
            shortcut = shellObject.CreateShortcut(shortcutPath);
            dynamic link = shortcut;
            link.TargetPath = target;
            link.WorkingDirectory = workingDirectory ?? Path.GetDirectoryName(target)!;
            link.Description = description;
            link.Arguments = arguments;
            if (File.Exists(target)) link.IconLocation = target + ",0";
            link.Save();
        }
        finally
        {
            if (shortcut is not null && Marshal.IsComObject(shortcut)) Marshal.FinalReleaseComObject(shortcut);
            if (shell is not null && Marshal.IsComObject(shell)) Marshal.FinalReleaseComObject(shell);
        }
    }

    private void OpenDesktopApp()
    {
        if (string.IsNullOrWhiteSpace(_packageRoot)) return;
        var app = Path.Combine(_packageRoot, "app", "mobile.exe");
        if (!File.Exists(app))
        {
            MessageBox.Show("ملف تطبيق METRA غير موجود.", "METRA", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }
        Process.Start(new ProcessStartInfo(app) { WorkingDirectory = Path.GetDirectoryName(app)! });
        Log("تم فتح تطبيق METRA للكمبيوتر.");
    }

    private void OpenDeploymentManager()
    {
        if (string.IsNullOrWhiteSpace(_packageRoot)) return;
        var manager = Path.Combine(_packageRoot, "Start-METRA-Deployment-Manager.ps1");
        if (!File.Exists(manager))
        {
            MessageBox.Show("مدير التثبيت غير موجود داخل الحزمة.", "METRA", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }
        var command = "& " + PsQuote(manager);
        var encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(command));
        Process.Start(new ProcessStartInfo
        {
            FileName = GetWindowsPowerShell(),
            Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand " + encoded,
            WorkingDirectory = _packageRoot,
            UseShellExecute = true
        });
        Log("تم فتح مدير تثبيت METRA على هاتف Android عبر USB.");
    }

    private void OpenLogs()
    {
        var path = _logDirectory ?? Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
            "METRA", "Logs");
        if (Directory.Exists(path))
            Process.Start(new ProcessStartInfo("explorer.exe", "\"" + path.Replace("\"", string.Empty) + "\"") { UseShellExecute = true });
        else
            MessageBox.Show("لم يتم إنشاء مجلد السجلات بعد.", "METRA", MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    private void Log(string message)
    {
        if (InvokeRequired) { BeginInvoke(new Action(() => Log(message))); return; }
        var line = $"[{DateTime.Now:HH:mm:ss}] {message}{Environment.NewLine}";
        _log.AppendText(line);
        TryAppendBootstrapLog(line);
    }

    private void TryAppendBootstrapLog(string line)
    {
        try
        {
            if (string.IsNullOrWhiteSpace(_bootstrapLog)) return;
            Directory.CreateDirectory(Path.GetDirectoryName(_bootstrapLog)!);
            File.AppendAllText(_bootstrapLog, line, Encoding.UTF8);
        }
        catch { }
    }

    private void SetStatus(string message)
    {
        if (InvokeRequired) { BeginInvoke(new Action(() => SetStatus(message))); return; }
        _status.Text = message;
    }

    private static string GetWindowsPowerShell() =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),
            "System32", "WindowsPowerShell", "v1.0", "powershell.exe");

    private static string PsQuote(string value) => "'" + value.Replace("'", "''") + "'";

    private static (int ExitCode, string Output) RunCapture(string fileName, string arguments)
    {
        using var process = new Process
        {
            StartInfo = new ProcessStartInfo
            {
                FileName = fileName,
                Arguments = arguments,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            }
        };
        if (!process.Start())
            throw new InvalidOperationException($"تعذر تشغيل أداة Windows: {fileName}");
        var stdout = process.StandardOutput.ReadToEndAsync();
        var stderr = process.StandardError.ReadToEndAsync();
        if (!process.WaitForExit(10000))
        {
            try { process.Kill(true); } catch { }
            return (-1, "انتهت مهلة انتظار أداة Windows.");
        }
        return (process.ExitCode, stdout.GetAwaiter().GetResult() + stderr.GetAwaiter().GetResult());
    }
}