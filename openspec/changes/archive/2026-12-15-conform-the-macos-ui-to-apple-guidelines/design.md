# Design

## The app is an accessory, and the review was read against that

`LSUIElement` is true: no Dock icon, no app menu, no standard menu bar. The HIG sections that
assume a windowed, document-based app — File/Edit/View/Window/Help menus, multiple windows,
proxy-icon document titles — are not requirements here and are not added. What the HIG still asks
of this app is the part that is platform-wide: assistive technology must be able to name every
control, every window must answer the keyboard, visuals must adapt to appearance and to the
accessibility display settings, and a list must behave like a Mac list. Those are what this change
addresses.

## Keyboard dismissal has to be per-window

With no menu bar there is no File ▸ Close to carry Cmd+W, and no responder maps Esc to cancel. So
each window wires the keys itself: a window subclass (or the controller) overrides
`cancelOperation(_:)` to call `performClose(_:)` for Esc, and a Cmd+W key equivalent on a hidden
or standard close path. This is done for Settings, Help, onboarding and purchase. The onboarding
and purchase windows size themselves to their content and stay non-resizable; only Help is
resizable and only Help gets a `setFrameAutosaveName`, because it is the only one whose size and
position are the user's to keep.

## The conversion badge keeps its look but stops assuming the backdrop

The badge is a dark pill with light text — a legitimate HUD pattern. The defect is that the pill is
translucent (black at 28%), so its legibility depends on whatever shows through, and the text is a
fixed white that fails over a light document. The fix keeps the dark-pill identity but makes it
self-sufficient: the backdrop is opaque enough that the light text is always legible, and when
Reduce Transparency is on it becomes fully opaque. Text stays light against that known-dark pill
rather than switching to semantic label colors, because the pill is deliberately dark in both
appearances; the requirement is legibility over any document, not that the colors invert with the
system. Reduce Motion replaces the fade with an instant show and hide. The badge is decorative and
transient and is kept out of the accessibility tree, so VoiceOver does not read the struck original,
the arrow and the converted form as three loose fragments; the conversion is already observable
without it.

## The font change has one load-bearing coupling

Moving the Settings forms from `systemFont(ofSize: 13)` to `preferredFont(forTextStyle:)` is
mechanical except in one place: `SettingsWindowController` finds the status-card On/Off label by
comparing a text field's font to `boldSystemFont(ofSize: 13)`. Change the font and that lookup
stops matching, and the card's state label stops updating. So the label gets a stable identifier (a
tag or a held reference) before any font changes, and the lookup is rewritten against it. This is
called out because it is the one font edit that can silently break behavior.

## What does not change

The feedback panel's non-activating, click-through, high-level, cycle-ignoring configuration is
correct and is left alone. The suppression of the badge over secure input, focused password fields,
remote-desktop clients, denied apps and the app's own windows is correct and is left alone — the new
Delete/multi-select/context-menu paths in the exceptions list all run the existing protected-entry
guard, and the badge-colour and accessibility edits do not touch the suppression checks. No
detection-core code is involved, so the core suite neither needs nor gets changes.
