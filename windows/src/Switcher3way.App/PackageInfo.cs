using System.Runtime.InteropServices;
using System.Text;

namespace Switcher3way.App;

/// <summary>
/// Whether this process is running from an MSIX package (the Store build) or unpackaged (the MSI
/// build). The two differ in ways the app must respect:
///   • packaged apps must not update themselves — the Store does that, and self-updating breaks policy;
///   • "start with Windows" uses the package's StartupTask instead of a Startup-folder shortcut;
///   • the bootstrapper API must not be called — the runtime comes from the framework dependency.
///
/// Whether the data folder is redirected depends on what was installed first. Where
/// <c>%APPDATA%\Switcher3way</c> already exists (the MSI build, or any unpackaged run, made it), a
/// packaged build reads and writes that real folder, and switching channels keeps the user's settings.
/// Where it does not, the system creates the folder under the package's <c>LocalCache\Roaming</c> and
/// shows it to this process as if it were in <c>%APPDATA%</c>; nothing outside the package sees it.
/// An earlier version of this comment said "not redirected, verified": it was verified on a machine
/// that had the real folder. See <see cref="RedirectedRoaming"/> and <see cref="Diagnostics.Dir"/>.
/// </summary>
internal static class PackageInfo
{
    private static bool? _packaged;

    /// <summary>True when running from an MSIX package.</summary>
    public static bool IsPackaged
    {
        get
        {
            if (_packaged is bool known) return known;
            bool result;
            try
            {
                int length = 0;
                // APPMODEL_ERROR_NO_PACKAGE (15700) → unpackaged. Anything else means we have identity.
                result = GetCurrentPackageFullName(ref length, null) != 15700;
            }
            catch
            {
                result = false; // pre-Win8 API missing — treat as unpackaged
            }
            _packaged = result;
            return result;
        }
    }

    /// <summary>
    /// The package's own copy of the roaming data folder, <c>…\Packages\&lt;family&gt;\LocalCache\Roaming</c>,
    /// or null when unpackaged. A packaged process that creates a folder under <c>%APPDATA%</c> gets
    /// it here instead, and sees the two places merged; every other program, File Explorer included,
    /// sees only the real one. See <see cref="Diagnostics.Dir"/>.
    /// </summary>
    public static string? RedirectedRoaming
    {
        get
        {
            if (!IsPackaged) return null;
            try
            {
                int length = 0;
                GetCurrentPackageFamilyName(ref length, null);   // asks for the length
                if (length <= 1) return null;
                var name = new StringBuilder(length);
                if (GetCurrentPackageFamilyName(ref length, name) != 0) return null;
                return System.IO.Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "Packages", name.ToString(), "LocalCache", "Roaming");
            }
            catch { return null; }
        }
    }

    /// <summary>Where updates come from, for logs and the About tab.</summary>
    public static string DistributionChannel => IsPackaged ? "Microsoft Store" : "direct download";

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetCurrentPackageFullName(ref int packageFullNameLength, StringBuilder? packageFullName);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetCurrentPackageFamilyName(ref int packageFamilyNameLength, StringBuilder? packageFamilyName);
}
