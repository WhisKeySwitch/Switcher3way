using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Switcher3way.Core;
using Switcher3way.Dictionaries;
using Windows.Graphics;

namespace Switcher3way.App;

/// <summary>One detected keyboard layout, as shown on the onboarding "Your layouts" step.</summary>
public sealed class LayoutRow
{
    public string Name { get; init; } = "";
    public string Mechanical { get; init; } = "";
    public ImageSource? Flag { get; init; }
    public string PillText { get; init; } = "";
    public Brush? PillBackground { get; init; }
    public Brush? PillForeground { get; init; }
}

/// <summary>
/// First-run setup: what the app does, which layouts were found (and whether their dictionaries are
/// available), and which key triggers a manual conversion — with a live try-it box that runs the real
/// detector on what you type. Shown once; finishing sets <c>HasCompletedOnboarding</c>.
///
/// No permission grants are needed on Windows, so this flow exists to explain the app and get the
/// trigger chosen rather than to unlock anything.
/// </summary>
public sealed partial class OnboardingWindow : Window
{
    private readonly SettingsManager _s;
    private readonly Action _onFinished;
    private readonly Win32LayoutCatalog _catalog = new();
    private readonly NWayResolver _resolver;
    private int _step = 1;

    internal OnboardingWindow(SettingsManager s, Action onFinished)
    {
        _s = s;
        _onFinished = onFinished;
        _resolver = new NWayResolver(_catalog, new HunspellDictionaryValidator(), new EmptyAlwaysConvert());
        this.InitializeComponent();

        var presenter = OverlappedPresenter.CreateForDialog();
        presenter.IsResizable = false;
        AppWindow.SetPresenter(presenter);
        // 700, not 620: Ukrainian and Russian run noticeably longer than English and the step-2 InfoBar
        // was clipped mid-sentence at the old height.
        AppWindow.Resize(new SizeInt32(560, 700));

        if (Environment.ProcessPath is string exe) AppIcon.Source = AppInfo.Icon(exe);
        ApplyLanguage();
        BuildLayoutRows();
        UpdateTryLabel();
        ShowStep(1);
    }

    /// <summary>
    /// Every string this window shows. It was all hard-coded English until August 2026, so a user who
    /// had picked Ukrainian or Russian was walked through setup in a language they had not chosen.
    /// The keycap labels stay literal on purpose — they name physical keys.
    /// </summary>
    private void ApplyLanguage()
    {
        Title = Loc.T("onboarding.window.title");
        T_Step1Head.Text = Loc.T("onboarding.step1.headline");
        T_Step1Body.Text = Loc.T("onboarding.step1.body");
        T_Step2Title.Text = Loc.T("onboarding.step2.title");
        T_Step2Body.Text = Loc.T("onboarding.step2.body");
        I_Step2.Message = Loc.T("onboarding.step2.info");
        T_Step3Title.Text = Loc.T("onboarding.step3.title");
        T_Step3Body.Text = Loc.T("onboarding.step3.body");
        T_TrigRecommended.Text = Loc.T("onboarding.trigger.recommended");
        T_TrigDedicated.Text = Loc.T("onboarding.trigger.dedicated");
        T_TrigFunction.Text = Loc.T("onboarding.trigger.function");
        // A radio's content is a keycap and a caption in separate blocks; give each one name.
        AutomationProperties.SetName(TrigCtrlCtrl, "Ctrl Ctrl, " + T_TrigRecommended.Text);
        AutomationProperties.SetName(TrigPause, "Pause/Break, " + T_TrigDedicated.Text);
        AutomationProperties.SetName(TrigF9, "F9, " + T_TrigFunction.Text);
        AutomationProperties.SetLabeledBy(TryBox, TryLabel);
        StartupCheck.Content = Loc.T("settings.startup");
        BackButton.Content = Loc.T("common.back");
    }

    // ---- steps ------------------------------------------------------------------------------
    private void ShowStep(int step)
    {
        _step = step;
        Step1.Visibility = step == 1 ? Visibility.Visible : Visibility.Collapsed;
        Step2.Visibility = step == 2 ? Visibility.Visible : Visibility.Collapsed;
        Step3.Visibility = step == 3 ? Visibility.Visible : Visibility.Collapsed;

        BackButton.Visibility = step == 1 ? Visibility.Collapsed : Visibility.Visible;
        NextButton.Content = step switch { 1 => Loc.T("common.getStarted"), 2 => Loc.T("common.next"), _ => Loc.T("common.finish") };

        static Visibility Vis(bool show) => show ? Visibility.Visible : Visibility.Collapsed;
        Dot1On.Visibility = Vis(step == 1); Dot1Off.Visibility = Vis(step != 1);
        Dot2On.Visibility = Vis(step == 2); Dot2Off.Visibility = Vis(step != 2);
        Dot3On.Visibility = Vis(step == 3); Dot3Off.Visibility = Vis(step != 3);
        StepText.Text = Loc.Tf("onboarding.stepOf", step, 3);
    }

    /// <summary>
    /// Enter is Next, except in the try-it box, where the user is typing test words. A focused
    /// button answers Enter itself and the key never arrives here. Esc is deliberately not bound:
    /// leaving setup half-way should take a click. Queued, because the last step closes the window
    /// and closing one from inside a key handler of its own controls can take the process down.
    /// </summary>
    private void Root_KeyDown(object sender, Microsoft.UI.Xaml.Input.KeyRoutedEventArgs e)
    {
        if (e.Key != global::Windows.System.VirtualKey.Enter) return;
        if (e.OriginalSource is TextBox) return;
        e.Handled = true;
        DispatcherQueue.TryEnqueue(() => Next_Click(this, new RoutedEventArgs()));
    }

    private void Back_Click(object s, RoutedEventArgs e) => ShowStep(Math.Max(1, _step - 1));

    private void Next_Click(object s, RoutedEventArgs e)
    {
        if (_step < 3) { ShowStep(_step + 1); return; }
        Finish();
    }

    private void Finish()
    {
        ApplyTrigger();
        StartupShortcut.Set(StartupCheck.IsChecked == true);
        _s.HasCompletedOnboarding = true;
        _s.Save();
        _onFinished();
        Close();
    }

    // ---- step 2: detected layouts ------------------------------------------------------------
    private void BuildLayoutRows()
    {
        var dict = new HunspellDictionaryValidator();
        var success = (Brush)Application.Current.Resources["SystemFillColorSuccessBackgroundBrush"];
        var successText = (Brush)Application.Current.Resources["SystemFillColorSuccessBrush"];
        var caution = (Brush)Application.Current.Resources["SystemFillColorCautionBackgroundBrush"];
        var cautionText = (Brush)Application.Current.Resources["SystemFillColorCautionBrush"];

        var rows = new List<LayoutRow>();
        foreach (var l in _catalog.InstalledLayouts())
        {
            var lang = l.Lang ?? "?";
            bool ready = l.Lang is not null && dict.IsAvailable(l.Lang);
            rows.Add(new LayoutRow
            {
                Name = LayoutStatus.LangName(lang),
                Mechanical = lang switch { "en" => "QWERTY", "uk" or "ru" or "be" => "ЙЦУКЕН", _ => "" },
                Flag = FlagIcon.Image(lang),
                PillText = Loc.T(ready ? "onboarding.dict.ready" : "onboarding.dict.missing"),
                PillBackground = ready ? success : caution,
                PillForeground = ready ? successText : cautionText,
            });
        }
        LayoutList.ItemsSource = rows;
    }

    // ---- step 3: trigger + live try-it -------------------------------------------------------
    private (int Vk, bool Double) SelectedTrigger()
    {
        if (TrigPause.IsChecked == true) return (0x13, false);
        if (TrigF9.IsChecked == true) return (0x78, false);
        return (0x11, true);   // double Ctrl — the default
    }

    private void ApplyTrigger()
    {
        var (vk, dbl) = SelectedTrigger();
        _s.TriggerKey = vk;
        _s.TriggerDoubleTap = dbl;
    }

    private void Trigger_Checked(object s, RoutedEventArgs e)
    {
        if (TryLabel is null) return;      // fires during XAML load, before the rest exists
        UpdateTryLabel();
        Evaluate();
    }

    private void UpdateTryLabel()
    {
        var (vk, dbl) = SelectedTrigger();
        var label = (vk, dbl) switch { (0x13, _) => "Pause/Break", (0x78, _) => "F9", _ => Loc.T("onboarding.try.ctrlTwice") };
        TryLabel.Text = Loc.Tf("onboarding.try", label);
    }

    private void TryBox_TextChanged(object s, TextChangedEventArgs e) => Evaluate();

    /// <summary>Show a conversion (check mark, success colour), "nothing to convert" (plain), or neither.</summary>
    private void ShowTryResult(string? converted, bool nothing = false)
    {
        TryOkText.Text = converted is null ? "" : Loc.Tf("onboarding.try.ok", converted);
        TryNoneText.Text = nothing ? Loc.T("onboarding.try.none") : "";
        TryOk.Visibility = converted is null ? Visibility.Collapsed : Visibility.Visible;
        TryNoneText.Visibility = nothing ? Visibility.Visible : Visibility.Collapsed;
    }

    /// <summary>
    /// Run the real detector over what was typed: map the characters back to keystrokes through the
    /// active layout, then ask the resolver what it would convert them to. This is the same path the
    /// manual trigger uses on a selection, so what we promise here is what the app will do.
    /// </summary>
    private void Evaluate()
    {
        var text = TryBox.Text.Trim();
        if (text.Length == 0) { ShowTryResult(null); return; }

        try
        {
            var current = _catalog.InstalledLayouts().FirstOrDefault(l => l.Id == _catalog.CurrentLayoutId());
            if (current is null) { ShowTryResult(null); return; }

            var map = _catalog.ReverseMap(current);
            var keys = new List<TypedKey>(text.Length);
            foreach (var ch in text)
            {
                if (!map.TryGetValue(ch, out var k)) { ShowTryResult(null); return; }
                keys.Add(k);
            }

            var plan = _resolver.ManualPlan(keys, capsLock: false, preferredAmbiguityLang: _s.AmbiguousLang);
            var best = plan?.Candidates.FirstOrDefault();
            ShowTryResult(best?.Converted, nothing: best is null);
        }
        catch (Exception ex)
        {
            Diagnostics.Log("onboarding try-it failed: " + ex.Message);
            ShowTryResult(null);
        }
    }
}
