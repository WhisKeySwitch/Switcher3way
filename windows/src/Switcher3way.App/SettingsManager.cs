using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Switcher3way.App;

/// <summary>
/// Persisted user settings (JSON at <c>%AppData%\Switcher3way\settings.json</c>) + session-only
/// pause state. Mirrors the macOS master toggle / auto-fix / pause model.
/// </summary>
public sealed class SettingsManager
{
    public bool Enabled { get; set; } = true;
    public bool AutoFix { get; set; } = true;
    /// <summary>
    /// Correct a word typed with two capitals at its start ("ВІтаю" → "Вітаю"), in the right layout
    /// too (openspec/changes/correct-two-initial-capitals). Optional and OFF by default: it is the one
    /// thing the app does to text that is not in the wrong layout, so the user asks for it. An
    /// existing settings.json has no such key and reads as off.
    /// </summary>
    public bool FixTwoCapitals { get; set; }
    /// <summary>
    /// Correct a word sent with Enter: the Enter is held back until the word has been decided
    /// (openspec/changes/archive/2026-12-25-convert-a-word-sent-with-enter). On by default. Off, the Enter goes straight
    /// through and a word it ends is left as typed, as before 0.10. Rides on <see cref="AutoFix"/>.
    /// </summary>
    public bool ConvertOnEnter { get; set; } = true;
    /// <summary>
    /// The same for a word ended with Tab. OFF by default: Tab ends form fields, whose values are
    /// often logins and codes, not words, and they met no word boundary before. Not measured, so
    /// the user asks for it. An existing settings.json has no such key and reads as off.
    /// </summary>
    public bool ConvertOnTab { get; set; }
    /// <summary>Language for wrong-layout words valid in more than one language: "uk" (default),
    /// "ru", or "off" (leave ambiguous words unchanged). Mirrors the macOS ambiguous-language setting.</summary>
    public string AmbiguousLang { get; set; } = "uk";
    public bool PerAppMemory { get; set; } = true;
    public bool DebugLog { get; set; }
    /// <summary>Daily background update check against the fork's downloads repo (default on).</summary>
    public bool CheckForUpdates { get; set; } = true;
    /// <summary>Version the user chose to skip in the update prompt (not offered again in the background).</summary>
    public string? SkippedVersion { get; set; }
    /// <summary>
    /// Version we last tried to install. If we are still running an older version, that install did not
    /// take effect (a declined UAC prompt, a failed msiexec) — so the background check stops re-offering
    /// it instead of looping. A manual check still offers it.
    /// </summary>
    public string? LastUpdateAttemptVersion { get; set; }
    /// <summary>Timestamp of the last successful update check (informational).</summary>
    public DateTime? LastUpdateCheck { get; set; }
    /// <summary>Forced UI language 2-letter code (e.g. "uk"); empty/null = follow the system.</summary>
    public string InterfaceLanguage { get; set; } = "";
    /// <summary>First-run setup finished — the welcome flow is shown only until this is set.</summary>
    public bool HasCompletedOnboarding { get; set; }
    /// <summary>
    /// Virtual-key code of the manual-conversion trigger. Defaults to Ctrl (0x11) as a double tap —
    /// it needs no function key and is comfortable on laptop keyboards. Existing installs keep
    /// whatever they already have; this only sets what a fresh install starts with.
    /// </summary>
    public int TriggerKey { get; set; } = 0x11;
    /// <summary>If true, trigger on a quick DOUBLE tap of <see cref="TriggerKey"/> (e.g. double Ctrl).</summary>
    public bool TriggerDoubleTap { get; set; } = true;
    public DateTime? PausedUntil { get; set; }

    // ---- usage counters, for the Store review ask -------------------------------------------
    //
    // Counts only. No words, no per-conversion timestamps, nothing transmitted — the same line the
    // debug log holds when it records that a key was buffered but never which one. They exist to time
    // one local decision (see StoreReview) and they run with debug logging OFF, which is the whole
    // point: the 48-day development log held 25 conversions because it only exists on days somebody
    // enabled it, and that is why this release ships the ask unarmed.

    /// <summary>Lifetime automatic conversions the app applied and the user did not undo.</summary>
    public int ConversionCount { get; set; }
    /// <summary>First run, so an ask can require an installation to be more than a few days old.</summary>
    public DateTime? FirstRunUtc { get; set; }
    /// <summary>Distinct days on which at least one conversion was applied.</summary>
    public int ActiveDays { get; set; }
    /// <summary>The last day counted into <see cref="ActiveDays"/>, so it increments once per day.</summary>
    public DateTime? LastActiveDay { get; set; }
    /// <summary>
    /// How far the review ask has got: see <see cref="StoreReview.AskState"/>. Stored as a string so a
    /// value written by a newer build degrades to "do not ask" rather than to "ask again".
    /// </summary>
    public string ReviewAskState { get; set; } = "NotAsked";
    /// <summary>When the ask was last shown, for the re-arm interval.</summary>
    public DateTime? ReviewAskedUtc { get; set; }

    /// <summary>Apps (exe names) where auto-conversion is suppressed — terminals, password managers, RDP.</summary>
    public List<string> DeniedApps { get; set; } = new(DefaultDeniedApps);
    /// <summary>Words never to auto-convert (matched on either side of the pair, case-insensitive).</summary>
    public List<string> NeverConvertWords { get; set; } = new();
    /// <summary>Words to always convert (matched against the target/converted form).</summary>
    public List<string> AlwaysConvertWords { get; set; } = new();

    /// <summary>Password managers — always denied, non-removable in the UI (security).</summary>
    public static readonly string[] ProtectedApps =
    {
        "1password.exe", "bitwarden.exe", "keepass.exe", "keepassxc.exe", "lastpass.exe", "dashlane.exe",
    };

    /// <summary>Editable default denied apps (exe names, lower-case): terminals, RDP.</summary>
    public static readonly string[] DefaultDeniedApps =
    {
        "cmd.exe", "powershell.exe", "pwsh.exe", "windowsterminal.exe", "conhost.exe", "putty.exe", "mstsc.exe",
    };

    public static bool IsProtectedApp(string exe) =>
        ProtectedApps.Any(a => string.Equals(a, exe, StringComparison.OrdinalIgnoreCase));

    public bool IsDeniedApp(string? exe) =>
        exe is not null && (IsProtectedApp(exe) || DeniedApps.Any(a => string.Equals(a, exe, StringComparison.OrdinalIgnoreCase)));

    public bool IsNeverConvert(string typed, string converted)
    {
        if (NeverConvertWords.Count == 0) return false;
        var set = new HashSet<string>(NeverConvertWords.Select(w => w.ToLowerInvariant()));
        return set.Contains(typed.ToLowerInvariant()) || set.Contains(converted.ToLowerInvariant());
    }

    public bool IsAlwaysConvertWord(string converted) =>
        AlwaysConvertWords.Any(w => string.Equals(w, converted, StringComparison.OrdinalIgnoreCase));

    /// <summary>
    /// Human label for the configured trigger ("F9", "Shift Shift", …) — used by the feedback chip's
    /// keycap, log messages and UI hints so they always name the key the user actually chose.
    /// </summary>
    [JsonIgnore]
    public string TriggerLabel => (TriggerKey, TriggerDoubleTap) switch
    {
        (0x10, true) => "Shift Shift",
        (0x11, true) => "Ctrl Ctrl",
        (0x12, true) => "Alt Alt",
        (0x77, _) => "F8",
        (0x78, _) => "F9",
        (0x79, _) => "F10",
        (0x7A, _) => "F11",
        (0x7B, _) => "F12",
        (0x13, _) => "Pause/Break",
        (0x91, _) => "Scroll Lock",
        (0xA3, _) => "Right Ctrl",
        _ => "the trigger",
    };

    /// <summary>Session-only "pause until restart" (not persisted).</summary>
    [JsonIgnore] public bool PausedUntilRestart { get; set; }

    [JsonIgnore]
    public bool IsPaused => PausedUntilRestart || (PausedUntil is DateTime until && DateTime.Now < until);

    /// <summary>Master toggle AND not paused — the gate both auto and manual conversion check.</summary>
    [JsonIgnore] public bool EffectivelyEnabled => Enabled && !IsPaused;

    // ---- persistence -----------------------------------------------------------------------
    private static string Dir => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Switcher3way");
    private static string FilePath => Path.Combine(Dir, "settings.json");


    /// <summary>
    /// True when a settings file existed but could not be read, so this instance is defaults standing
    /// in for the user's real preferences. Not persisted — it describes this run, not the settings.
    /// </summary>
    [JsonIgnore]
    public bool LoadFailed { get; private set; }

    public static SettingsManager Load()
    {
        // No file is not a failure: it is a first run, and nothing was lost. Only an existing file
        // that cannot be read means the user's preferences have gone missing, and those two cases
        // used to be indistinguishable here — both quietly produced defaults.
        if (!File.Exists(FilePath)) return new SettingsManager();

        try
        {
            var loaded = JsonSerializer.Deserialize(File.ReadAllText(FilePath), SettingsJson.Default.SettingsManager);
            if (loaded is not null) return loaded;
            throw new InvalidDataException("the settings file parsed to nothing");
        }
        catch (Exception ex)
        {
            return Quarantine(ex);
        }
    }

    /// <summary>
    /// A settings file exists and cannot be read. Everything the user configured — exception lists,
    /// denied apps, the trigger key, the ambiguity language — is about to be replaced by defaults, so
    /// this says so and moves the unreadable file out of harm's way first.
    ///
    /// Moving it matters as much as reporting it. Left in place it would be overwritten within
    /// seconds and without a keystroke from the user: the background update check writes
    /// <see cref="LastUpdateCheck"/> and saves, which is enough to turn a failed read into a
    /// permanent erasure. Renamed, the original survives and is one rename away from being restored.
    /// </summary>
    private static SettingsManager Quarantine(Exception ex)
    {
        // LogAlways, never Log: the debug-log flag is read from the file that just failed, so the one
        // switch that would have recorded this is unavailable in exactly the case that needs it.
        Diagnostics.LogAlways($"settings: could not be read ({ex.GetType().Name}: {ex.Message}) — "
                              + "running on defaults for this session");
        var kept = FilePath + ".bad";
        try
        {
            if (File.Exists(kept)) File.Delete(kept);
            File.Move(FilePath, kept);
            Diagnostics.LogAlways($"settings: the unreadable file was kept as {Path.GetFileName(kept)}");
        }
        catch (Exception move)
        {
            Diagnostics.LogAlways("settings: could not set the unreadable file aside, so it will be "
                                  + "overwritten by the next save: " + move.Message);
        }
        return new SettingsManager { LoadFailed = true };
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(Dir);
            File.WriteAllText(FilePath, JsonSerializer.Serialize(this, SettingsJson.Default.SettingsManager));
        }
        catch { /* best-effort; a failed save must not crash the app */ }
    }

    /// <summary>Pause for a duration, or (null) until restart.</summary>
    public void Pause(TimeSpan? duration)
    {
        if (duration is TimeSpan d) { PausedUntil = DateTime.Now + d; PausedUntilRestart = false; }
        else { PausedUntilRestart = true; PausedUntil = null; }
        Save();
    }

    public void Resume()
    {
        PausedUntil = null;
        PausedUntilRestart = false;
        Save();
    }
}

/// <summary>
/// Source-generated serialization metadata for <see cref="SettingsManager"/>.
///
/// Reflection-based <c>JsonSerializer</c> walks the type at run time, which a trimmer cannot see and
/// therefore cannot preserve: the properties survive, the machinery that reads them does not, and the
/// failure surfaces as a silent fall back to defaults — every exception list and preference gone,
/// with the app otherwise behaving normally. Generating the metadata at compile time removes the
/// guesswork, and is the documented way to serialize in a trimmed application.
///
/// It lives at namespace scope deliberately. The generator requires every containing type to be
/// <c>partial</c>, and nesting it inside <c>SettingsManager</c> produced no generated code at all —
/// which fails at build time here, but is the same class of silent omission the trimming work is
/// about.
/// </summary>
[JsonSourceGenerationOptions(WriteIndented = true)]
[JsonSerializable(typeof(SettingsManager))]
internal sealed partial class SettingsJson : JsonSerializerContext { }
