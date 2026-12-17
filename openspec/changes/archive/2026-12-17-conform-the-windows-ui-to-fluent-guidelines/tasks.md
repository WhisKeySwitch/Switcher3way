# Tasks

## 1. Backdrop materials
- [x] 1.1 Set `MicaBackdrop` on `SettingsWindow` and clear its opaque root `Background`
  (`SettingsWindow.xaml:8` / ctor).
- [x] 1.2 Set `MicaBackdrop` on `OnboardingWindow` and clear its opaque root `Background`.
- [x] 1.3 Set `DesktopAcrylicBackdrop` on `TrayFlyoutWindow` and drop the opaque root fill
  (`TrayFlyoutWindow.xaml:8`).
  - Written 15 December 2026. The footers of Settings and onboarding keep their solid fill.
- [x] 1.4 Confirm the solid fallback renders legibly where Mica/Acrylic is unsupported.
  - Seen in high contrast, which switches both materials off (17 December, 7.2 and 7.4). The
    "Transparency effects" switch itself was not flipped.

## 2. Accessible names and focus
- [x] 2.1 Associate each tray-flyout `ToggleSwitch` with its label (`AutomationProperties.LabeledBy`
  or set `Name` in `Refresh()`) — `TrayFlyoutWindow.xaml:37-48`.
- [x] 2.2 Name the Settings remove button (`SettingsWindow.xaml:33`) and the combos/switches that are
  labelled by sibling text blocks.
- [x] 2.3 Name the onboarding trigger radios and expose step progress as text
  (`OnboardingWindow.xaml:86-109,135-137`).
- [x] 2.4 Mark the tray-flyout flag image decorative (`AutomationProperties.AccessibilityView=Raw`).
- [x] 2.5 Set an initial focus when the tray flyout opens (`ShowNearTray`).
  - Read back through UI Automation on the installed test build (7.1). Switches and combos use
    `LabeledBy` with an element-name binding (3 in the flyout, 7 switches and 3 combos in
    Settings). The remove button's name is "Remove <row>" (`settings.exceptions.remove`), also its
    tooltip. A radio is named keycap plus caption. Step progress is a visible "Step 1 of 3"
    (`onboarding.stepOf`); the dots are out of the accessibility tree. The flyout focuses its
    first switch.
  - **Two things the first run on the real build showed.** On its first opening the flyout's
    contents do not exist yet, the queued focus request was refused and focus stayed on the
    window; the second opening worked. Focus is now also asked for when the contents load. And
    the flyout's Settings row had no name at all (two text blocks inside the button); it is
    labelled by its text now.
  - **Found on the way, not in the audit: the Help window's contents rail was blank.** Its
    buttons (twelve in the English guide, thirteen in the Bulgarian) bound to `Title` and `Anchor` of a tuple, and a binding cannot see a tuple's fields,
    so every button was empty and unnamed. The shipped source is the same, so 0.8.1 has it too;
    that was read from the code, not looked at on a Store build. `HelpSection` is a record now
    and the rail shows the section names.

## 3. State without colour
- [x] 3.1 Make the Settings status pill's brush follow the state (paused/off), not stay
  success-green; its text already does (`SettingsWindow.xaml:73` / `.cs:106`).
- [x] 3.2 Give the onboarding "try it" result a non-colour distinction between success and none
  (`OnboardingWindow.xaml:120`).
- [x] 3.3 Replace `new SolidColorBrush(Colors.Gray)` for inactive step dots with a theme brush
  (`OnboardingWindow.xaml.cs:95`), and make step progress non-colour (ties to 2.3).
  - Seen in dark mode and in high contrast (7.2). Each state is its own element with theme brushes
    declared in XAML, and code only switches which one shows; a brush fetched in code would not
    follow a theme change while the window is open. Pill: green active, amber paused, neutral with
    an outline for off. Try-it: a conversion has a check mark and the success colour, "nothing to
    convert" is plain secondary text. Dots: the current step is a longer accent pill, the others
    `ControlStrongFillColorDefaultBrush`.
  - In high contrast those two dot brushes came out the colour of the window and the dots
    vanished, leaving only "Step 3 of 3". The dots now have a contrast-theme pair of their own
    (window text, and the theme's selection colour for the current step) and were seen there.
  - Not seen: the "nothing to convert" line. The try-it box offers a conversion for every word it
    was given, `hello` included (`руддщ`), because it runs the manual trigger's plan.

## 4. Caret chip
- [x] 4.1 When `AccessibilitySettings.HighContrast` is on, read the chip's colours from the system
  (`UISettings.GetColorValue`) instead of the literal `Color.FromArgb` values
  (`CaretChip.cs:313-383`). Outside high contrast the literals stay.
- [x] 4.2 Pick the palette up again on `UISettings.ColorValuesChanged` and on a high-contrast
  change.
- [x] 4.3 Skip the fade when `UISettings.AnimationsEnabled == false` (`CaretChip.cs:22`, fade path).
- [x] 4.4 Confirm the click-through / non-activating window style and the `SecureField` password
  suppression are unchanged.
  - **Not the APIs named above.** The chip is a Win32 window drawn with GDI+, so it asks Win32:
    `SPI_GETHIGHCONTRAST` for the mode, `GetSysColor` for the colours (window, window text, gray
    text, highlight and highlight text), `SPI_GETCLIENTAREAANIMATION` for animations.
    `UISettings.GetColorValue` returns the accent and background colours, not a contrast theme's
    set. In high contrast the chip also gets an outline and the keycap becomes an outline.
  - 4.2 has no listener: both settings are read each time the chip is shown. It is on screen for
    under two seconds, so the next chip has the new values; one already showing keeps the old.
  - 4.4 by reading the diff: the `CreateWindowExW` style line is unchanged, and `Engine.cs`,
    `Tray.cs` and `SecureField.cs` are not in the diff.
  - Seen in high contrast and with animations off (7.2, 7.3).

## 5. Keyboard dismissal and help theme
- [x] 5.1 Esc on `UpdatePromptWindow` and `RateWindow` as "Later" (the rate prompt through its
  existing defer path, never "No thanks"). No Enter binding on either.
- [x] 5.2 Esc hides `TrayFlyoutWindow`.
- [x] 5.3 Esc closes `HelpWindow` and `SettingsWindow`; in Settings it must not fire while the app
  picker, an open combo box or a text box is handling Esc.
- [x] 5.4 Enter invokes Next in `OnboardingWindow`, except while `TryBox` has focus. No Esc there.
  - Keys pressed in each on the installed test build (7.5). Every close of a window
    is queued with `DispatcherQueue.TryEnqueue`, not called from inside the key handler. The
    flyout is hidden, not closed, and its Esc hides it directly in the handler.
  - 5.1: both prompts now park focus on a sizeless element when they appear, so no button holds
    focus and a stray Enter or Space presses nothing. Whether WinUI focused the first button
    before this was not checked. On the update prompt UI Automation reports focus on the window,
    not on that element; Enter and Space still did nothing. On the rate prompt Esc is ignored once "Rate it" was pressed,
    while the Store dialog needs the window as its owner.
  - 5.3: Settings relies on the app picker and an open drop-down being popups whose keys do not
    reach the window's root, and that held when tried. A focused text box keeps Esc. In Help, Esc inside the guide comes back from the page as a web message.
- [x] 5.5 Open Help in dark mode on the current build and record what it shows. Only if the guide is
  bright, set the WebView2 `PreferredColorScheme` from the app theme (`HelpWindow.xaml.cs`).
  - Opened with Windows in dark mode: the guide is dark (near-black page, light text, blue
    links). The page declares `color-scheme: light dark` with a `prefers-color-scheme: dark`
    block. `PreferredColorScheme` is not set; nothing needed it. Light mode was not looked at.

## 6. Localization gaps
- [x] 6.1 Route the tray-flyout status line through `Loc` (`TrayFlyoutWindow.xaml.cs:85-90`).
- [x] 6.1a Give the two pause buttons short keys of their own (`TrayFlyoutWindow.xaml:56-57`); the
  existing `menu.pause.30m` / `.1h` are menu wording and too long for a third of a 290 px flyout.
  Check the longest translation against the button width.
  - `flyout.pause.30m` / `.1h` in all 16 languages, the longest "30 λεπτά". The third button
    keeps `menu.pause.untilRestart`, which is too long for a third of the flyout in most languages
    ("Do ponownego uruchomienia"), so all three labels now wrap and the buttons share one height.
    The status line wraps too. Seen in German and French (7.6).
- [x] 6.2 Use the existing `common.add` for the app picker's "Add" (`SettingsWindow.xaml.cs:420,427`).
- [x] 6.3 Localize the update prompt heading / "OK" / restart note (`UpdatePromptWindow.xaml.cs:37,38,52`).
- [x] 6.4 Localize the help WebView2-missing fallback (`HelpWindow.xaml.cs:53-55`).
- [x] 6.5 Add any new keys to `Loc.cs` in the existing languages (fall back to English where missing).
  - Ten new keys. All ten in en, uk, ru, bg, de and fr; the other ten languages have the two
    pause forms and fall back to English for the rest. `check-localization.py --require
    en,uk,ru,bg` passes. The uk, ru, bg, de and fr sentences are mine and unread by a native
    speaker. Paused and Off in the flyout reuse `settings.status.paused` / `.off`.
  - Left as found, outside these tasks: "System default" in the language list, " undo" on the
    caret chip, and the help fallback still points at the main GitHub repository.

## 7. Verification (installed app, shipping flavour)

Run 17 December 2026 on Developer-signed sideload packages 0.8.1.1 to 0.8.1.4 (the last holds
everything), installed over the sideload 0.8.1.0, Windows 11 in dark mode at 100% scale. Driven by
script: windows found by handle, names and focus read through UI Automation, keys sent with
SendInput, screenshots taken of each window. The manifest is back at 0.8.1.0.

- [x] 7.1 Narrator: tray toggles, Settings remove/combos, and onboarding radios/step progress are all
  named; the flyout takes focus on open.
  - **Narrator itself was not run.** The names are what UI Automation returns, which is what
    Narrator reads: the three flyout switches, the seven Settings switches and three combos, the
    seven remove buttons ("Remove putty"), the three radios ("Pause/Break, Dedicated key"), the
    try-it box, "Step 1 of 3". The flag image is outside the control view. The flyout's first
    switch has focus on the first opening and on later ones.
- [x] 7.2 High contrast: the caret chip, the status pill, the onboarding steps and the inactive dots
  all read correctly; no fixed colours remain visible.
  - Windows' default contrast theme only (black). Chip: window colour, white text, an outline,
    the keycap as an outline. Status pill: plain text with no fill; only "Active" was seen there.
    Setup: text, radios, the check-marked try-it result and, after the fix under 3.3, the dots.
    The flyout and Settings redrew when the theme changed under them. The amber paused pill was
    seen in dark mode, not in high contrast. The neutral "Off" pill was not seen at all.
- [x] 7.3 Reduce motion ("show animations" off): the caret chip does not fade.
  - The chip window's alpha, sampled every 15 ms: with animations on it climbs from 0 to 255 over
    20 steps and falls again; with them off it is 255 in all 120 samples and the chip is gone
    about 1.9 s after it appeared. The setting was switched for the session and switched back.
- [x] 7.4 Mica shows on Settings/onboarding and Acrylic on the tray flyout; the solid fallback is
  legible.
  - By pixels as well as by eye: a blank strip of the flyout holds 10 distinct colours (Acrylic's
    noise), of Settings 17 and of setup 30 (the wallpaper through Mica); the same flyout strip
    in high contrast holds 2. Dark mode only.
- [x] 7.5 Esc: closes the update prompt and the rate prompt as "Later" (the rate ask comes back),
  hides the flyout, closes Help and Settings; in Settings it closes the app picker or a combo box
  first, not the window. Enter typed while the update or rate prompt has just appeared does nothing
  unless a button has focus. Enter advances onboarding, and does not while typing in the try-it box.
  Help renders dark in dark mode.
  - All as written. The update prompt was the Store flavour's "Updates come from the Microsoft
    Store" message (`diagupdate`), not an offered update with release notes. On the rate prompt
    (`diagreview`) Esc logged `review: user deferred`. Help closed on Esc from the rail and from
    inside the guide. Settings stayed open on Esc in the search box, on an open drop-down (which
    closed) and on the app picker (which closed), then closed on the next Esc. Setup ignored Esc.
  - Not tried: Enter on a focused button, and the rate ask coming back later.
- [x] 7.6 A non-English run shows localized pause durations (unclipped, in German and French too),
  status line, "Add", update heading and help fallback.
  - Seen: the flyout in German and French (pause labels wrap to two lines, status line
    translated and wrapped), "Step 1 of 3" in German, Settings and the paused flyout in Ukrainian.
  - **Not seen:** "Add" in the app picker in another language, the update heading and restart
    note (they need an offered update, which the Store flavour never shows), and the help
    fallback (it needs a machine without WebView2).
  - Two clipped titles turned up that the audit had not listed, and both wrap now: "Mémoriser la
    disposition par application" in the French flyout and the per-app title in Ukrainian
    Settings. Left as found: the switches' "On" / "Off" stay English in every language, and
    German setup is mostly English because German lacks those strings.
- [x] 7.7 Build both flavours (MSIX + MSI); run the Core test suite (expected unchanged — no Core
  files touched) and the App Certification Kit on the packaged build, per `windows/RELEASING.md`.
  - Done: the Store package (`build-msix.ps1`, Store publisher, unsigned, .NET bundled, written
    as `dist/Switcher3way-dev-x64-store.msix`), the MSI (`build-msi.ps1 -Version 0.8.1`), and
    the Core suite: 359 passed, 0 failed. No Core file is in the diff. The MSI was built and not
    installed: every check above is on the packaged flavour.
  - **The App Certification Kit was not run here.** The maintainer's decision, 17 December 2026:
    certification is left to the Store, which runs it on submission.
