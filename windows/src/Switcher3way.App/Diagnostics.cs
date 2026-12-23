using System.IO;

namespace Switcher3way.App;

/// <summary>
/// Opt-in rotating file log (like the macOS <c>rslog</c>): off by default, writes only when the
/// <c>DebugLog</c> setting is on. Rotates at 5 MB (keeps one <c>.1</c> backup). Thread-safe.
/// </summary>
internal static class Diagnostics
{
    private static readonly object Lock = new();
    private static SettingsManager? _settings;
    private const long MaxBytes = 5 * 1024 * 1024;

    public static void Configure(SettingsManager settings) => _settings = settings;

    /// <summary>
    /// `diagnochip` — suppress the on-screen chip. It exists to answer one question: the isolated
    /// rewrite (`diagrewrite`) does not corrupt at sizes where the real manual cycle does, and the
    /// difference is work this process does around the rewrite. The chip animates on a 15 ms timer for
    /// nearly two seconds, which spans the next rewrite in a cycle.
    /// </summary>
    public static bool NoChip { get; set; }

    /// <summary>
    /// `diagenterstall` — the decision for a word whose Enter is held stalls for three seconds
    /// before it begins. It exists to show the limit on a held Enter working: the Enter must arrive
    /// after 1.5 s with a line in the log, and the late decision must then leave the word alone.
    /// Nothing in ordinary use takes that long, so the path cannot be reached without this.
    /// </summary>
    public static bool StallEnterDecision { get; set; }

    /// <summary>
    /// The folder the log is really in. One value for writing, for the path shown in Settings and
    /// for "Open log folder".
    ///
    /// They used to be the same expression, <c>%APPDATA%\Switcher3way\Logs</c>, and still disagreed.
    /// On a Store install with no earlier <c>%APPDATA%\Switcher3way</c> the system puts the folder
    /// under the package's <c>LocalCache\Roaming</c> and shows it to this process as if it were in
    /// <c>%APPDATA%</c>. Writing worked. The path shown in Settings did not exist for anybody else,
    /// and handing it to File Explorer raised an error. Where a direct-download install had made
    /// the real folder first, nothing is redirected and the old path was right, so both cases are
    /// resolved by looking: create the folder the way the app always has, then see where it landed.
    /// </summary>
    public static string Dir => _dir.Value;
    public static string FilePath => Path.Combine(Dir, "switcher3way.log");

    private static readonly Lazy<string> _dir = new(ResolveDir);

    private static string ResolveDir()
    {
        var asked = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                                 "Switcher3way", "Logs");
        try
        {
            if (PackageInfo.RedirectedRoaming is string roaming)
            {
                Directory.CreateDirectory(asked);   // lands wherever the system puts it
                var redirected = Path.Combine(roaming, "Switcher3way", "Logs");
                if (Directory.Exists(redirected)) return redirected;
            }
        }
        catch { /* fall through: the path the app has always used */ }
        return asked;
    }

    /// <summary>
    /// Write regardless of the debug-log setting. For failures a user would otherwise never be able
    /// to report — e.g. a XAML window refusing to open in a shipped build, where the app looks
    /// half-dead and the opt-in log isn't on.
    /// </summary>
    public static void LogAlways(string message) => Write(message);

    public static void Log(string message)
    {
        if (_settings is not { DebugLog: true }) return;
        Write(message);
    }

    private static void Write(string message)
    {
        try
        {
            lock (Lock)
            {
                Directory.CreateDirectory(Dir);
                if (File.Exists(FilePath) && new FileInfo(FilePath).Length > MaxBytes)
                {
                    var bak = FilePath + ".1";
                    if (File.Exists(bak)) File.Delete(bak);
                    File.Move(FilePath, bak);
                }
                File.AppendAllText(FilePath, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff}  {message}{Environment.NewLine}");
            }
        }
        catch { /* logging must never crash the app */ }
    }
}
