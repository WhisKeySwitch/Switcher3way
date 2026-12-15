# Proposal

## Why

macOS 27.3 (15 December 2026) split the permission this app depends on. What 27.0 called
"Device Control and Data Access" is now two lists: **System & App Protection Override**, where an
app like this one lands, and an **Accessibility** list reserved for apps with an Accessibility
designation. The grant also has a scope now (the whole Mac, or chosen apps; "Ask First" or
"Always"), and approving it shows a dialog about bypassing system protections and asks for an
admin password.

The app is wrong about this in three ways:

- **It destroys a grant it should keep.** On the development Mac, the first launch after the
  update read both permissions as false three minutes after boot. The app took that single reading
  as "reset after update", ran `tccutil reset` on its own Accessibility and Input Monitoring
  entries, and the user had to approve both again through the new flow. Apple's note says grants
  made before 27.3 remain in effect. Whether that first reading was real is not known; the reset
  made the loss certain either way.
- **It names a list that no longer exists.** The checklist says "Device Control and Data Access".
- **It says nothing about the scope.** A user who picks "Choose Apps" gives the app a grant that
  cannot do its job, and nothing tells them which option it needs.

## What Changes

- The app no longer resets its own permission entries on its own initiative. A missing permission
  on an install that had them is re-checked for a short while before anything is shown, and the
  reset becomes a button the user presses.
- The onboarding checklist names the list the running macOS shows: "Accessibility" before 27,
  "Device Control and Data Access" on 27.0 to 27.2, "System & App Protection Override" from 27.3,
  in Apple's own translation for each interface language that macOS has.
- From 27.3 the checklist says which switch to turn on ("Control Your Entire Mac and All Apps", as
  Apple translates it) and that the system's warning and password request are expected.
- The user guides (en/uk/ru), `README.md` and `NOTES-3WAY.md` describe the 27.3 names and flow.
- Measured with the user before release, because each grant needs the admin password: what the app
  sees under a chosen-apps grant and under "Ask First", whether the settings link opens the new
  list, whether the system prompt appears, and a clean first launch.

macOS only. The Windows app is not affected. No detection-core change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `permission-and-startup-lifecycle`: the app must not discard a permission grant on its own
  initiative; the checklist must name the list the running macOS shows and, where the grant has a
  scope, say which scope the app needs.

## Impact

- `Sources/Switcher3w/AppDelegate.swift` (startup permission flow, the reset),
  `OnboardingWindowController.swift`, `Permissions.swift`, `Localization.swift` (16 languages).
- `docs/user-guide.md`, `.uk.md`, `.ru.md` (also compiled into the Help window), `README.md`,
  `NOTES-3WAY.md`, `CLAUDE.md`.
- Ships as macOS 1.7.11. The Mac App Store flavour builds from the same files and is closed
  (rejected under 2.4.5), so it is compiled but not exercised.
