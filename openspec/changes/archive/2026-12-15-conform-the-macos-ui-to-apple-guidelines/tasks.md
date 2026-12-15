# Tasks

## 1. Status bar and status menu (`AppDelegate.swift`)
- [x] 1.1 Set an accessibility label and matching `toolTip` on `statusItem.button` in
  `updateStatusIcon`, naming the app, the active layout, and the state (active / paused / stopped),
  rebuilt whenever the icon string is rebuilt.
- [x] 1.2 Add an **About** item to the status menu (before Quit) that opens the About surface; add
  its localized title in `Localization.swift`.
- [x] 1.3 Group the custom menu header view for VoiceOver (single accessibility element with a
  combined label), instead of three loose static-text children.

## 2. Settings window and forms (`SettingsWindowController.swift`, `FormUI.swift`)
- [x] 2.1 Give the status-card On/Off label a stable identifier (tag or held reference) and rewrite
  `findTitleLabel` against it, **before** any font change.
- [x] 2.2 Close the window on Esc (`cancelOperation` → `performClose`) and on Cmd+W.
- [x] 2.3 Drive the window title from the selected tab's label (General / Auto-fix / Advanced /
  About) rather than a fixed title.
- [x] 2.4 Set an accessibility label on each `NSSwitch` and `NSPopUpButton` from its row title in
  `FormUI.row`.
- [x] 2.5 Replace hardcoded `systemFont(ofSize:)` with `preferredFont(forTextStyle:)` across
  `FormUI` and the About tab (after 2.1).

## 3. Exceptions list (`ExceptionsPane.swift`)
- [x] 3.1 Remove the selected rows on Delete/Backspace (table `keyDown`), honoring the
  protected-entry guard.
- [x] 3.2 Enable `allowsMultipleSelection`; remove by iterating `selectedRowIndexes` (by value, so
  protected rows are skipped and indices stay valid).
- [x] 3.3 Add a right-click context menu with Remove (disabled on protected rows).
- [x] 3.4 Set an accessibility label on the "−" remove button.

## 4. Auxiliary windows (`OnboardingWindowController.swift`, `PurchaseWindowController.swift`, `HelpWindowController.swift`)
- [x] 4.1 Close onboarding, purchase and help windows on Esc and Cmd+W.
- [x] 4.2 Give the Help window a `setFrameAutosaveName` and stop unconditionally re-centering it.
- [x] 4.3 Replace hardcoded font sizes in onboarding and purchase with semantic text styles;
  replace the hardcoded `.white` checkmark glyph color with a value tied to the accent fill.

## 5. Conversion badge (`CaretIndicator.swift`)
- [x] 5.1 Make the badge legible over any document: raise the backdrop so the light text always
  reads, and make it fully opaque when `accessibilityDisplayShouldReduceTransparency` is set;
  observe `accessibilityDisplayOptionsDidChangeNotification`.
- [x] 5.2 Skip the appear/disappear fade when `accessibilityDisplayShouldReduceMotion` is set (show
  and hide instantly).
- [x] 5.3 Keep the decorative badge out of the accessibility tree
  (`setAccessibilityElement(false)` on the backdrop and label).
- [x] 5.4 Replace hardcoded font sizes with centralized/semantic sizes (compact overlay may keep a
  fixed size, but no stray magic numbers).
- [x] 5.5 Confirm the non-activating / click-through panel configuration and the password/secure
  suppression are unchanged.

## 6. Verification (installed app)
- [x] 6.1 VoiceOver: the status item announces app + layout + state; Settings switches/popups and
  the exceptions remove button are named.
- [x] 6.2 Exceptions list: Delete removes selected rows, Cmd/Shift multi-select works, right-click
  Remove works, and a protected password-manager row resists all three.
- [x] 6.3 Esc and Cmd+W close Settings, Help, onboarding and purchase; Help reopens at its last
  size and position.
- [x] 6.4 The conversion badge is legible over a light document and a dark one; with Reduce
  Transparency on it is opaque; with Reduce Motion on it does not fade; it never appears over a
  password field.
- [x] 6.5 The status-card On/Off label still updates after the font change (seen by the user,
  test build 2). **The other half of this task as first written could not be checked and was
  wrong in part:** it asked that text scale with "Bold Text / larger-text settings". macOS has no
  Bold Text setting (that is iOS), and the Text size slider under Accessibility > Display was not
  found or tried on 27.3. Whether a system setting resizes this app's text is not known.
- [x] 6.6 Run the `merge-verifier` agent on the branch before merge (per `CLAUDE.md`); the core
  suite is expected unchanged (no core files touched).
  Run three times on PR #162: not verified at 262625f (Cmd+W on a Cyrillic layout), verified at
  a7f49ab, verified at 8834066, the commit that was merged. Ticked after the merge, so that the
  tick did not change the commit being verified.

## 7. What was run, and what was not (15 December 2026, test build `1.7.11-hig-test-1`)

Read from the installed app through the accessibility API, by script:
- Status item: label and tooltip both `Switcher3Way is On — U.S. International – PC`; title `🇺🇸`.
  The paused and fault wordings were not seen.
- Status menu: `About Switcher3Way` sits before Quit and opens Settings on the About tab. The
  header is one static-text element reading `U.S. International – PC, ⇧ converts the last word ·
  v1.7.11-hig-test-1`.
- Settings: the window title was `About`, then `General`, then `Auto-fix` as the tabs were
  clicked. On Auto-fix the two switches and the popup carry their row titles, and the `−` button
  reads `Remove`.

Not run by script: anything that needs a key pressed, since this environment's synthetic
keystrokes are refused. Those checks were done by hand afterwards and are recorded below.

Choices made while implementing, where the tasks left room:
- No new words for the status item's state. It reuses `settings.status.on` / `.off` and
  `menu.monitoringStopped`, so paused and switched off read the same ("Switcher3Way is Off"), as
  the spec's "paused or disabled" allows. Two strings are new, in all 16 languages: `menu.about`
  and `common.remove`. Not read by a native speaker in be/bg/hy/ka.
- About opens the existing About tab; no separate About window was added.
- The badge's backdrop is black at 82% (it was 28%), fully opaque under Reduce Transparency. Its
  secondary text went from white at 55% and 45% to 72% and 62%. The numbers are a judgement, not
  a measured contrast ratio.
- The badge and the menu header keep fixed sizes or frames: the header view is laid out by frame
  and will clip at much larger text. Settings, the setup window and the purchase window use text
  styles.
- A right-click on a row outside the selection moves the selection to that row, as Finder does.
- Both flavours build. `swift test`: 207 tests, 1 skipped, 0 failures; no core file changed.

By hand, on test build 1 (the user): Esc and Cmd+W close the windows as wanted (6.3). One fault:
the Help window reopened at the top of the guide every time. `show()` reloaded the guide on every
open, which predates this change; it now reloads only when the interface language has changed
since the last load. In test build 2, where the user confirmed it: Help reopens where it was left.

By hand, on test build 2 (the user): the exceptions list as task 6.2 describes it, confirmed.

By hand, on test build 2 (the user): the badge as task 6.4 describes it, confirmed, at the
opacity and text brightness chosen above.

By hand, on test build 2 (the user): VoiceOver as task 6.1 describes it, confirmed.

**Task 6.3 reopened after the merge verifier's read of 262625f.** Cmd+W was tested against
`charactersIgnoringModifiers == "w"`, which is "ц" or "ш" on every Cyrillic layout, so the hand
check passed only because the English layout was active. Now `characters`, which is "w" with Cmd
held on those layouts (read from this Mac's layout tables by the verifier, not pressed). Caps Lock
no longer defeats it. In test build 3, where the user confirmed it under a Cyrillic layout.

What the hand checks above do and do not cover:
- Test build 1 was the tree before the Help reload fix; test build 2 added that fix and is the
  code of commit 262625f except for comment and record edits; test build 3 adds the Cmd+W fix.
- The purchase window exists only in the App Store flavour, which was built and not opened. Its
  Esc and Cmd+W rest on sharing `KeyClosableWindow` with the windows that were pressed.
- Help's remembered size and position: confirmed by the user together with its place in the
  guide, on test build 2.

From the merge verifier's second read (a7f49ab, verified), fixed afterwards. In test build 4, where the
About item was seen by script to open Settings titled `About`; the rest was not run in the app:
- The About tab's app name had gone from 20 pt bold to 17 pt. It is now the title1 style, 22 pt
  today: larger than before by two points, and no fixed size.
- Help marked the guide as loaded when the load was requested. A failed load, or a web content
  process that ended, now clears the mark so the next open reloads. The failure itself was never
  seen, and was not provoked.
- About is found by its label, not by being the fourth tab.
