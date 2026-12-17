# Design

## This is a Windows product, judged in Windows terms

The port is not a macOS port; its behaviour is justified against WinUI/Fluent and what a Windows
user sees, not against what the Mac app does. The review found the theming foundation already
right — `{ThemeResource}` tokens throughout, the system light/dark setting followed with no forced
`RequestedTheme`, and the default system title bar kept (so caption buttons and drag regions are
OS-managed and correct). So this change adds what Fluent expects on top of that foundation; it does
not restructure the UI.

## Backdrops, and the opaque root that hides them

Setting `SystemBackdrop` alone is not enough: every window currently paints an opaque root
`Background`, which sits in front of the material and hides it even where it is supported. So each
window that gains a backdrop also has its opaque root background cleared (or replaced with a
transparent/layer brush). Mica is for the long-lived windows whose lifetime matches the app session
(Settings, onboarding); Acrylic is for the tray flyout, which is transient and light-dismiss. Both
`MicaBackdrop` and `DesktopAcrylicBackdrop` self-report support and fall back to a solid base, so
the unsupported-system case is covered by the API once the opaque root is out of the way.

## Accessible names, and state that does not depend on colour

Two defects share a root. A control labelled by a *separate* element (a toggle switch beside a text
block, a combo beside a header) exposes no name of its own, and a state drawn only as a colour (a
green pill, a filled dot) carries nothing for high contrast or Narrator. The fix is the same shape
in both: give the control a name (associate it with its visible label, or set one directly), and
give the state a second signal — text, a glyph, or a brush that changes with the state. The
onboarding step indicator gets a textual progress reading; the Settings status pill, whose text already
follows the state, swaps its brush with it the way the onboarding layout pills already do; the one hard-coded `Colors.Gray`
becomes a theme brush so it maps to a system colour in high contrast.

## The caret chip stays GDI+, but joins the theme

The chip is deliberately not a WinUI window: a WinUI window cannot be click-through, non-activating
and topmost at once, so it is a layered Win32 popup drawn with GDI+. That architecture is kept — and
with it the two behaviours the review confirmed are correct and must not regress: the
click-through, non-activating window style, and the suppression over password fields through the
`SecureField` gate. What changes is only the palette under a high-contrast theme: there the chip reads the system
colours instead of its literal `Color.FromArgb` values, and rebuilds its GDI+ brushes when the system
signals a colour change. Outside high contrast the literals stay: the chip owns an opaque dark pill,
so legibility over light or dark documents is already fine, and restyling it for everyone is not
what this change is for. It also checks the "show animations" setting before running its fade.

## Esc is per-window, and Enter is withheld where a window opens by itself

The update and rate prompts open with no other window on screen, so there is no `XamlRoot` to host a
`ContentDialog` and they are real windows. (Settings does host one, for the app picker; Settings,
Help and onboarding are ordinary windows, not dialogs.) A real window loses the Esc a `ContentDialog`
gives for free, and each window that should close on Esc adds it back:

- **Update prompt, rate prompt:** Esc is "Later". Closing the rate prompt unanswered already defers
  the ask (`RateWindow`'s `Closed` path), and the ask is once-ever, so Esc must never count as
  "No thanks".
- **Tray flyout:** Esc hides it, as losing focus does.
- **Settings, Help:** Esc closes. Settings has a Close button and behaves like a dialog; the handler
  must leave Esc alone while the app picker, an open combo box or a text box is using it.
- **Onboarding:** no Esc. Closing it mid-way abandons setup, and that should take a deliberate click.

Enter is not bound on the update and rate prompts. Both call `SetForegroundWindow` on their own, in
an app whose user is by definition typing; a default action on Enter would let a keystroke meant for
a chat install an update and restart the app, or open the Store's rating dialog. A focused button
still answers Enter and Space as any button does. Onboarding binds Enter to Next, except while the
try-it text box has focus, where the user is typing test words.

The help guide already ships `color-scheme: light dark` and a `prefers-color-scheme: dark` block, and
WebView2's default colour scheme follows the system, which is also what the app follows. So the guide
may already be dark in dark mode. That is looked at before anything is changed;
`PreferredColorScheme` is set only if the page really is bright.

## Strings go through the existing table, not a new system

The app already localizes through a hand-rolled `Loc` table (sixteen languages, English fallback,
kept in parity with the macOS strings). This change does not introduce `.resw`/`ResourceLoader`; it
routes the handful of strings that currently bypass `Loc` — the flyout status line, the "Add" of the
Settings app picker, the update prompt's heading, "OK" and restart note, the help fallback — through
the same table. The spec already requires this ("Present the interface in the user's language"), so
the delta modifies that requirement to name the surfaces it missed; it does not add a second one.

The flyout's pause buttons are the one case that is not a rerouting. The existing `menu.pause.30m`
and `menu.pause.1h` are menu wording ("For 30 minutes", "Pendant 30 minutes"), written for a menu
row; the flyout puts three buttons side by side in 290 px, which today read "30 min" and "1 h". They
get short keys of their own, and the longest translation is checked against the button width, since
the same requirement forbids clipped text.

## What does not change

No `Switcher3way.Core` code is touched, so the Core test suite is unaffected. The detection, the
manual trigger, undo, the password suppression, and the click-through overlay behaviour all stay as
they are. Everything here is `Switcher3way.App` chrome, and it is verified in the installed app and
under the App Certification Kit, in the flavour that ships.
