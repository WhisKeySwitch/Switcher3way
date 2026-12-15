# Tasks

## 1. Backdrop materials
- [ ] 1.1 Set `MicaBackdrop` on `SettingsWindow` and clear its opaque root `Background`
  (`SettingsWindow.xaml:8` / ctor).
- [ ] 1.2 Set `MicaBackdrop` on `OnboardingWindow` and clear its opaque root `Background`.
- [ ] 1.3 Set `DesktopAcrylicBackdrop` on `TrayFlyoutWindow` and drop the opaque root fill
  (`TrayFlyoutWindow.xaml:8`).
- [ ] 1.4 Confirm the solid fallback renders legibly where Mica/Acrylic is unsupported.

## 2. Accessible names and focus
- [ ] 2.1 Associate each tray-flyout `ToggleSwitch` with its label (`AutomationProperties.LabeledBy`
  or set `Name` in `Refresh()`) — `TrayFlyoutWindow.xaml:37-48`.
- [ ] 2.2 Name the Settings remove button (`SettingsWindow.xaml:33`) and the combos/switches that are
  labelled by sibling text blocks.
- [ ] 2.3 Name the onboarding trigger radios and expose step progress as text
  (`OnboardingWindow.xaml:86-109,135-137`).
- [ ] 2.4 Mark the tray-flyout flag image decorative (`AutomationProperties.AccessibilityView=Raw`).
- [ ] 2.5 Set an initial focus when the tray flyout opens (`ShowNearTray`).

## 3. State without colour
- [ ] 3.1 Make the Settings status pill's brush follow the state (paused/off), not stay
  success-green; its text already does (`SettingsWindow.xaml:73` / `.cs:106`).
- [ ] 3.2 Give the onboarding "try it" result a non-colour distinction between success and none
  (`OnboardingWindow.xaml:120`).
- [ ] 3.3 Replace `new SolidColorBrush(Colors.Gray)` for inactive step dots with a theme brush
  (`OnboardingWindow.xaml.cs:95`), and make step progress non-colour (ties to 2.3).

## 4. Caret chip
- [ ] 4.1 When `AccessibilitySettings.HighContrast` is on, read the chip's colours from the system
  (`UISettings.GetColorValue`) instead of the literal `Color.FromArgb` values
  (`CaretChip.cs:313-383`). Outside high contrast the literals stay.
- [ ] 4.2 Pick the palette up again on `UISettings.ColorValuesChanged` and on a high-contrast
  change.
- [ ] 4.3 Skip the fade when `UISettings.AnimationsEnabled == false` (`CaretChip.cs:22`, fade path).
- [ ] 4.4 Confirm the click-through / non-activating window style and the `SecureField` password
  suppression are unchanged.

## 5. Keyboard dismissal and help theme
- [ ] 5.1 Esc on `UpdatePromptWindow` and `RateWindow` as "Later" (the rate prompt through its
  existing defer path, never "No thanks"). No Enter binding on either.
- [ ] 5.2 Esc hides `TrayFlyoutWindow`.
- [ ] 5.3 Esc closes `HelpWindow` and `SettingsWindow`; in Settings it must not fire while the app
  picker, an open combo box or a text box is handling Esc.
- [ ] 5.4 Enter invokes Next in `OnboardingWindow`, except while `TryBox` has focus. No Esc there.
- [ ] 5.5 Open Help in dark mode on the current build and record what it shows. Only if the guide is
  bright, set the WebView2 `PreferredColorScheme` from the app theme (`HelpWindow.xaml.cs`).

## 6. Localization gaps
- [ ] 6.1 Route the tray-flyout status line through `Loc` (`TrayFlyoutWindow.xaml.cs:85-90`).
- [ ] 6.1a Give the two pause buttons short keys of their own (`TrayFlyoutWindow.xaml:56-57`); the
  existing `menu.pause.30m` / `.1h` are menu wording and too long for a third of a 290 px flyout.
  Check the longest translation against the button width.
- [ ] 6.2 Use the existing `common.add` for the app picker's "Add" (`SettingsWindow.xaml.cs:420,427`).
- [ ] 6.3 Localize the update prompt heading / "OK" / restart note (`UpdatePromptWindow.xaml.cs:37,38,52`).
- [ ] 6.4 Localize the help WebView2-missing fallback (`HelpWindow.xaml.cs:53-55`).
- [ ] 6.5 Add any new keys to `Loc.cs` in the existing languages (fall back to English where missing).

## 7. Verification (installed app, shipping flavour)
- [ ] 7.1 Narrator: tray toggles, Settings remove/combos, and onboarding radios/step progress are all
  named; the flyout takes focus on open.
- [ ] 7.2 High contrast: the caret chip, the status pill, the onboarding steps and the inactive dots
  all read correctly; no fixed colours remain visible.
- [ ] 7.3 Reduce motion ("show animations" off): the caret chip does not fade.
- [ ] 7.4 Mica shows on Settings/onboarding and Acrylic on the tray flyout; the solid fallback is
  legible.
- [ ] 7.5 Esc: closes the update prompt and the rate prompt as "Later" (the rate ask comes back),
  hides the flyout, closes Help and Settings; in Settings it closes the app picker or a combo box
  first, not the window. Enter typed while the update or rate prompt has just appeared does nothing
  unless a button has focus. Enter advances onboarding, and does not while typing in the try-it box.
  Help renders dark in dark mode.
- [ ] 7.6 A non-English run shows localized pause durations (unclipped, in German and French too),
  status line, "Add", update heading and help fallback.
- [ ] 7.7 Build both flavours (MSIX + MSI); run the Core test suite (expected unchanged — no Core
  files touched) and the App Certification Kit on the packaged build, per `windows/RELEASING.md`.
