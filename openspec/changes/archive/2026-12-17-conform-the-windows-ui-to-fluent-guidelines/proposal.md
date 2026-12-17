# Proposal

## Why

A review of the Windows port's UI against Microsoft's WinUI/Fluent guidance (a static read of the
XAML and code-behind, not a run of the app) found a short list of places where the app does not
behave the way a Windows user expects. The theming foundation is sound — nearly every brush is a
`{ThemeResource}` token, the app follows the system light/dark setting, and the default system
title bar keeps its caption buttons and drag region. The gaps are elsewhere, and fall into four
kinds.

- **No surface uses a backdrop material.** Not one window sets a `SystemBackdrop`; every root paints
  an opaque theme brush. The long-lived Settings and onboarding windows are where Fluent expects
  Mica, and the dismiss-on-deactivate tray flyout is the textbook Acrylic surface. This is the most
  visible departure from a native Windows look.
- **Narrator cannot name several controls.** The tray flyout's toggle switches have blank content
  and take their label from a sibling text block, so a switch reads as "on, toggle switch" with no
  name; the Settings remove button is a bare glyph; the onboarding step dots and trigger radios
  carry their state in colour alone. A screen-reader user is left guessing, and the colour-only
  states also fail high contrast.
- **The caret chip is outside the theme system.** It is a GDI+ overlay — the right choice for a
  click-through, non-activating surface, and it is correctly suppressed over password fields — but
  every colour in it is a literal `Color.FromArgb`, so it ignores high contrast, and its fade
  ignores the "show animations" (reduce-motion) setting.
- **No window answers Esc, and a handful of strings stay English.** The update and rate prompts
  are bespoke windows, not `ContentDialog`s: they open with no other window on screen, so there is
  no `XamlRoot` to host one. That is justified, but it loses the Esc a dialog gives for free. The
  tray flyout, Settings and Help do not answer Esc either. And a handful of user-visible strings —
  the flyout's pause durations and status line, the update prompt's "WHAT'S NEW", "OK" and restart
  note, the "Add" button of the Settings app picker, the help fallback — bypass the `Loc` table and
  ship in English to an app localized into sixteen languages. The spec already forbids that
  ("Present the interface in the user's language"); these are faults against it, not a new rule.

Two things the review confirmed are already right and MUST stay that way: the caret chip's
click-through, non-activating window style, and its suppression over password fields through the
`SecureField` gate. This change does not loosen either.

Windows only. The macOS app is a separate product and is not touched here. No detection-core
change — this is `Switcher3way.App` chrome, verified in the installed app and under the App
Certification Kit, in the flavour that ships.

## What Changes

- Long-lived windows (Settings, onboarding) gain a Mica backdrop; the tray flyout gains an Acrylic
  backdrop. Each window's opaque root `Background` is cleared where a backdrop is set, so the
  material is not hidden, and the built-in solid fallback covers unsupported systems.
- The tray flyout's toggle switches, the Settings remove button and combos, and the onboarding
  step indicator and trigger radios each gain an accessible name, and the flyout takes an initial
  focus when it opens.
- The onboarding step state, which today is the fill colour of a dot and nothing else, gains a
  non-colour signal so it reads in high contrast and to Narrator; the one hard-coded `Colors.Gray`
  for inactive step dots becomes a theme brush. The onboarding "try it" result, always drawn in the
  success colour, is told apart from "nothing converted" by more than colour.
- The Settings status pill already changes its text (Active / Paused / Off, localized) and keeps
  its success-green whatever the state. Its brush now follows the state, the way the onboarding
  layout pills already do.
- In a high-contrast theme the caret chip takes its colours from the system and rebuilds them when
  the theme changes. Outside high contrast it keeps the dark pill it has today. It skips its fade
  when "show animations" is off.
- Esc closes the update prompt, the rate prompt, the tray flyout, Help and Settings. On the two
  prompts Esc is the same answer as "Later". **Enter gets no new binding on the update and rate
  prompts**: both take the foreground unasked while the user is typing, and a keystroke meant for a
  chat must not start "Install and Relaunch" or open the Store's rating dialog. Onboarding gains
  Enter for its Next button, except while the try-it text box has focus; it does not close on Esc.
- The help window's rendered guide is shown dark in dark mode. `HelpContent.cs` already carries
  `color-scheme: light dark` and a `prefers-color-scheme: dark` block, and WebView2 follows the
  system theme by default, so this may already be true: it is looked at first and changed only if
  the page really comes up bright.
- The user-visible strings that bypass `Loc` are routed through it. `common.add` and the
  `settings.status.*` keys already exist. The existing pause keys are menu wording ("For 30
  minutes", "Für 30 Minuten") and do not fit three buttons side by side in a 290 px flyout, so the
  buttons get short forms of their own.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `windows-platform-support`: the port's UI surfaces must meet WinUI/Fluent expectations — Mica and
  Acrylic backdrops on the surfaces that call for them; an accessible name on every control and a
  non-colour signal for every state, so Narrator and high contrast both work; a caret chip that
  honours high contrast and the reduce-motion setting while keeping its click-through,
  password-suppressed behaviour; Esc on the windows that should close on it; and the existing
  localization requirement widened to name the update prompt, the rate prompt and Help.

## Impact

- `windows/src/Switcher3way.App/TrayFlyoutWindow.xaml(.cs)` — Acrylic backdrop; toggle-switch
  accessible names; initial focus; Esc dismiss; localized status line and short pause durations.
- `windows/src/Switcher3way.App/SettingsWindow.xaml(.cs)` — Mica backdrop; remove-button and
  control accessible names; status pill whose brush follows the state; Esc close; localized "Add"
  in the app picker.
- `windows/src/Switcher3way.App/OnboardingWindow.xaml(.cs)` — Mica backdrop; step-indicator and
  radio accessible names + non-colour state; the `Colors.Gray` → theme brush; Enter advances
  outside the try-it box.
- `windows/src/Switcher3way.App/CaretChip.cs` — high-contrast colours from the system, rebuilt on
  theme change; reduce-motion honoured; the ordinary palette, click-through and password
  suppression unchanged.
- `windows/src/Switcher3way.App/HelpWindow.xaml.cs` — Esc close; localized fallback string;
  WebView2 `PreferredColorScheme` only if the guide is found bright in dark mode.
- `windows/src/Switcher3way.App/UpdatePromptWindow.xaml.cs`,
  `windows/src/Switcher3way.App/RateWindow.xaml.cs` — Esc as "Later"; no Enter binding; localized
  update-prompt strings.
- `windows/src/Switcher3way.App/Loc.cs` — the new UI strings (flyout status line, short pause
  durations, "WHAT'S NEW", "OK", restart note, help fallback). `common.add` and
  `settings.status.*` are already there.

No `Switcher3way.Core` files change, so the Core test suite is unaffected; this is `Switcher3way.App`
UI behaviour, verified in the installed app and under the App Certification Kit.
