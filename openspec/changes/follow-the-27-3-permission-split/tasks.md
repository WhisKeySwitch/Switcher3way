# Tasks

## 1. Stop discarding the grant

- [x] 1.1 `AppDelegate.runPermissionWizard`: with a permission missing on an install that had them, start the watcher, wait 15 s, then show the checklist; no `tccutil` call. The manual check shows it at once. Verify: build, and read the code path for each of first launch, lost, manual. **Done, built, not run.** First launch shows the checklist as before; lost shows it after 15 s; the menu check shows it at once with the notice. `tccutil` is reached only from the Reset button.
- [ ] 1.2 Log the outcome: granted after N s with nothing shown, or still missing after the wait. Verify: both lines appear in the log in task 4.5.
- [ ] 1.3 Checklist: a "Reset Permissions" button shown with the missing-permissions notice; it runs the reset, logs it, clears `permissionsWereGranted`. Verify: task 4.6.

## 2. Name what 27.3 shows

- [x] 2.1 `Permissions.accessibilityPane` with three cases, replacing `accessibilityPaneIsRenamed`. Verify: `swift build`. Done. Both flavours build (`swift build`, and `SWITCHER_APPSTORE=1 swift build`).
- [x] 2.2 `Localization.swift`: the 27.3 list name and whole-Mac switch name from the system's loctable (12 languages; be/bg/hy/ka English), the guidance sentence, the reworded notice and the button title, 16 languages. Verify: a script confirms every language table holds all five keys and that the Apple names equal the loctable's. Done. 16 languages, 0 problems: every table holds the five keys, each guidance sentence has one `%@`, and the two Apple names equal the 27.3 loctable byte for byte (ru and pl carry its no-break spaces). The sentences in be, bg, hy and ka were not checked by a native speaker.
- [ ] 2.3 Checklist shows the 27.3 title and the guidance under the list. Verify: task 4.4.

## 3. Documents

- [x] 3.1 `docs/user-guide.md`, `.uk.md`, `.ru.md`: the permissions section for 27.3. Verify: `scripts/md2html.py` builds all three. Done. `md2html.py` builds the three guides; each holds the 27.3 paragraph. The guides do not say "Always": whether the whole-Mac switch has that choice is task 4.2.
- [x] 3.2 `README.md`, `NOTES-3WAY.md`, `CLAUDE.md`. Verify: no remaining statement that 27 has a single "Device Control and Data Access" list without the 27.3 note. Done. The user guide's older sentence that macOS 27 "merged" Input Monitoring into the one list is left as written: 27.3 still has an Input Monitoring list in System Settings' service table, and what the user sees is task 4.7.

## 4. Measure on macOS 27.3, installed app, with the user (each grant needs the admin password)

- [ ] 4.1 Chosen-apps grant (TextEdit only): what `AXIsProcessTrusted` reports, and whether a word converts in TextEdit and in another app. Record the log lines.
- [ ] 4.2 "Ask First": what the user sees at the first conversion, and whether the rewrite completes.
- [ ] 4.3 The checklist's button: whether the system prompt appears, and whether the link opens System & App Protection Override with System Settings closed and with it already open.
- [ ] 4.4 Clean state (entries reset by hand): the checklist's title, guidance and step count read correctly in en, uk and ru.
- [ ] 4.5 Restart the Mac twice with the app as a login item: record the first `Permissions:` line and the outcome line each time.
- [ ] 4.6 Switch the grant off in System Settings and relaunch: checklist after 15 s with the notice; Reset clears both entries; granting again starts monitoring.
- [ ] 4.7 Input Monitoring: its list, prompt and the restart after granting behave as before.

## 5. Record

- [x] 5.1 `swift test`, count as printed. 207 tests, 1 skipped, 0 failures, three runs in a row. **A run before those three printed "1 failure" and its output was not kept, so the failing test is not known.** This change touches no file the suite compiles.
- [x] 5.2 `openspec validate follow-the-27-3-permission-split`. Valid.
- [ ] 5.3 `version.json` 1.7.11 with notes in en/uk/ru, once group 4 is done.
