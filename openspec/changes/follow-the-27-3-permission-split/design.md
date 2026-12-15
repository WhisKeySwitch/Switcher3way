# Design

## Context

See proposal.md for what changed in macOS 27.3. What shapes the approach:

- The startup flow (`AppDelegate.runPermissionWizard`) reads both permissions once. When one is
  missing and `permissionsWereGranted` is set, it calls `tccutil reset` for `Accessibility` and
  `ListenEvent` and shows the checklist with "macOS reset permissions after an update".
- A watcher already polls both permissions every two seconds while monitoring is off and starts
  monitoring when they appear, with no relaunch.
- The reset exists for a real case: after a change of code signature, System Settings shows the
  switch on and the grant does not count. Only removing the stale entry clears that.
- What is measured on 27.3 (this Mac, build 26C62): the pane's strings and anchors
  (`Privacy_Accessibility` and a new `Privacy_AccessibilityApps`; `Privacy_ListenEvent` unchanged),
  and one first launch that read both permissions as false and read them as true four minutes
  later, after a reset and a re-grant. Not measured: everything in task group 4.

## Goals / Non-Goals

**Goals:**

- A transient false reading costs the user nothing.
- The reset stays available for the stale-entry case, as the user's act.
- The checklist matches what System Settings shows on the running version.

**Non-Goals:**

- Requesting the Accessibility designation. Apple reserves it for assistive technology and has
  not published the entitlement.
- Detecting the scope of the grant. No API for it is documented; task 4.1 measures what
  `AXIsProcessTrusted` says under a chosen-apps grant, and the app acts on that only if it turns
  out to be readable.
- The Mac App Store flavour beyond compiling.

## Decisions

**Wait, then show; never reset unasked.** With `permissionsWereGranted` set and a permission
missing, start the existing watcher and wait 15 seconds before showing the checklist. If the
watcher starts monitoring in that time, nothing is shown. The manual "Check Permissions…" menu
item shows the checklist at once. Alternative considered: keep the automatic reset but only after
the wait. Rejected: the app cannot tell a stale entry from a grant the user switched off or macOS
has not reported yet, and the cost of a wrong reset rose with 27.3.

**15 seconds.** Long enough for a login-item launch during a busy boot, short enough that a user
who really lost the grant is not left wondering; the status item already shows the not-working
state during it. The one observation here cannot say how long a transient reading lasts (the app
reset at once), so the number is a judgement and the log line in the spec exists to replace it
with a measurement.

**`permissionsWereGranted` is no longer cleared at launch.** It is cleared only by the reset
button. So a later launch with the permission still missing takes the same wait-then-show path.

**One pane value, three cases.** `Permissions.accessibilityPane` returns `.accessibility`,
`.deviceControl` or `.protectionOverride` from the OS version, replacing the boolean
`accessibilityPaneIsRenamed`.

**Apple's translations, copied.** The list name and the whole-Mac switch name are read from
`SecurityPrivacyExtension.appex`'s `Localizable.loctable` on 27.3 (`ACCESSIBILITY` and
`ACCESSIBILITY_DESTINATIONS_GLOBAL_SWITCH`) for en, ru, de, fr, es, pt (pt_BR), zh (zh_CN), ja, ko,
uk, pl, el. macOS has no be, bg, hy or ka interface, so those carry the English names their users'
System Settings shows, as the 27.0 name already does. The sentence around the switch name is ours,
with the name inserted, so a later rename by Apple is a two-string edit per language.

**The settings link is unchanged** (`Privacy_Accessibility`) until task 4.3 says otherwise: the
27.3 binary still holds that anchor and the old list's string key now reads "System & App
Protection Override".

## Risks / Trade-offs

- [A stale entry now needs the user to press Reset] → the notice says when to use it: when System
  Settings already shows the switch on.
- [15 s of an idle app after a real loss] → the status item shows not-working at once; the menu's
  check opens the checklist immediately.
- [A chosen-apps grant may read as granted and work in some apps only] → the checklist asks for
  the whole-Mac switch; task 4.1 measures the rest and is a release blocker.
- [Guidance names a switch Apple may rename] → the strings are isolated per language.
- [The hy and ka sentences were not written by a native speaker] → same standing as the rest of
  those two tables; flagged in tasks.

## Open Questions

- How long a transient false reading lasts after boot, if it exists at all. Answered by the new
  log line once 1.7.11 has been through a few restarts.
