# Proposal

## Why

A review of the macOS UI against Apple's Human Interface Guidelines (a static read of the AppKit
code, not a run of the app) found a short list of places where the app does not behave the way a
Mac user expects. None of them touch detection; all are in the chrome around it. The ones worth
fixing fall into three kinds.

- **VoiceOver cannot name what it is looking at.** The status-bar button has no accessibility
  label, so VoiceOver reads the raw emoji of its title (`⏸🇺🇦`) and the paused and fault states —
  which for a menu-bar app are carried by that glyph alone — reach a blind user as whatever the
  pause and warning emoji happen to speak. The Settings switches and popups are unlabeled too, so
  a switch reads as "on, switch" with no name, and the exceptions list's remove button reads as
  "minus".
- **The exceptions list is missing the interactions a Mac list is expected to have.** There is a
  remove button, but Delete does not remove the selected row, only one row can be selected at a
  time, and right-clicking a row offers nothing. On the Mac these three are reflexes.
- **Three dismissals and one appearance are off.** The Settings, Help, onboarding and purchase
  windows close only by their red button — Esc and Cmd+W do nothing, and because the app is
  `LSUIElement` there is no menu to carry Cmd+W, so each window must answer the keys itself. The
  conversion badge at the caret draws white text over a translucent dark fill with no regard for
  the document under it, so over a light page it can wash out, and it animates and stays
  translucent even when the user has asked the system to reduce motion and transparency.

Two things the review confirmed are already right and MUST stay that way: the feedback panel's
non-activating, click-through configuration, and the suppression of that panel over password
fields and other sensitive contexts. This change does not loosen either.

The app is a menu-bar accessory (`LSUIElement`), so the HIG's rules written for windowed,
document-based apps — a File/Edit/View/Window menu, multiple windows, document titles — do not
apply, and this proposal does not add them. The status menu is the command surface, and it is
treated as such.

## What Changes

- The status-bar button gains an accessibility label and matching tooltip that name the app, the
  active layout, and the current state (active, paused, or stopped), so VoiceOver and a hover both
  convey what the glyph means.
- The status menu gains an **About** item. For an accessory app with no app menu, About is
  otherwise unreachable except by opening a Settings tab the user has no reason to open.
- The exceptions list answers Delete by removing the selected rows, allows Cmd/Shift multi-select,
  and offers a right-click menu with Remove. The protected-password-manager guard holds in every
  one of these paths, exactly as it does for the existing remove button.
- Settings switches and popups, and the exceptions remove button, each carry an accessibility
  label taken from their visible title.
- The Settings, Help, onboarding and purchase windows close on Esc and on Cmd+W. The resizable
  Help window remembers its size and position across launches.
- The conversion badge is legible over both light and dark documents and when Reduce Transparency
  is on, and it does not animate when Reduce Motion is on. The decorative badge is kept out of the
  VoiceOver element tree rather than being read as a string of fragments.
- Hardcoded font point sizes in the Settings forms, onboarding, purchase and caret surfaces move
  to semantic text styles, so no view carries a point size of its own and the sizes are the
  system's. Whether any system setting then resizes them was not established: macOS has no Bold
  Text setting, and its Text size slider was not tried.
  The one place this is load-bearing — Settings detects its status-card label by comparing its
  font to `boldSystemFont(ofSize: 13)` — is given a stable identifier first, so the On/Off label
  does not stop updating.

macOS only. The Windows app is not affected. No detection-core change; no change to what the app
converts, to the manual trigger, to undo, or to the password suppression that gates the badge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `menu-bar-ui-and-status-icon`: the status icon's state must be available to assistive
  technology, not only as a glyph; the status menu must offer About.
- `settings-and-exception-management`: the Settings window must close by keyboard; its controls
  must be labeled for VoiceOver; the exceptions list must support Delete, multi-select and a
  context menu, with the protected-entry guard intact in each.
- `layout-change-feedback`: the conversion badge must be legible independent of the document
  behind it, and the caret feedback must respect Reduce Motion and Reduce Transparency; the
  decorative badge must not be announced piecemeal.
- `in-app-help`: the help window must close by keyboard and remember its frame.

## Impact

- `Sources/Switcher3w/AppDelegate.swift` (status button accessibility label/tooltip; About menu
  item; status-menu header grouping),
- `Sources/Switcher3w/SettingsWindowController.swift` (Esc/Cmd+W close; per-tab window title;
  semantic fonts; replace the font-equality label detection with a stable reference),
- `Sources/Switcher3w/FormUI.swift` (control accessibility labels; semantic fonts),
- `Sources/Switcher3w/ExceptionsPane.swift` (Delete key, multi-select, context menu, remove-button
  label; protected-row guard in each),
- `Sources/Switcher3w/OnboardingWindowController.swift` and
  `Sources/Switcher3w/PurchaseWindowController.swift` (Esc/Cmd+W close; semantic fonts),
- `Sources/Switcher3w/HelpWindowController.swift` (Esc/Cmd+W close; frame autosave name),
- `Sources/Switcher3w/CaretIndicator.swift` (legible-over-any-document colors; Reduce Motion and
  Reduce Transparency; keep the decorative badge out of the accessibility tree),
- `Sources/Switcher3w/Localization.swift` (the new About and accessibility-label strings, in the
  existing languages).

No detection-core (`Sources/Switcher3wCore/`) files change, so the core test suite is unaffected;
this is UI behavior and is verified in the installed app.
