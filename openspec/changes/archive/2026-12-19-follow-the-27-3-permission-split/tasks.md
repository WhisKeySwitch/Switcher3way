# Tasks

## 1. Stop discarding the grant

- [x] 1.1 `AppDelegate.runPermissionWizard`: with a permission missing on an install that had them, start the watcher, wait 15 s, then show the checklist; no `tccutil` call. The manual check shows it at once. Verify: build, and read the code path for each of first launch, lost, manual. **Done; the lost path was run in 4.6 and 4b.4 (wait, then checklist, nothing reset).** First launch shows the checklist as before; lost shows it after 15 s; the menu check shows it at once with the notice. `tccutil` is reached only from the Reset button.
- [x] 1.2 Log the outcome: granted after N s with nothing shown, or still missing after the wait. Verify: both lines appear in the log in task 4.5. **Seen: the still-missing line (4.6). The granted-within line has not occurred.**
- [x] 1.3 Checklist: a "Reset Permissions" button shown with the missing-permissions notice; it runs the reset, logs it, clears `permissionsWereGranted`. Verify: task 4.6. Seen in its first form; see 4.6 for what was wrong with it.

## 2. Name what 27.3 shows

- [x] 2.1 `Permissions.accessibilityPane` with three cases, replacing `accessibilityPaneIsRenamed`. Verify: `swift build`. Done. Both flavours build (`swift build`, and `SWITCHER_APPSTORE=1 swift build`).
- [x] 2.2 `Localization.swift`: the 27.3 list name and whole-Mac switch name from the system's loctable (12 languages; be/bg/hy/ka English), the guidance sentence, the reworded notice and the button title, 16 languages. Verify: a script confirms every language table holds all five keys and that the Apple names equal the loctable's. Done. 16 languages, 0 problems: every table holds the five keys, each guidance sentence had one `%@` then (two positional ones, `%1$@` and `%2$@`, since 4b.3), and the Apple names equal the 27.3 loctable byte for byte (ru and pl carry its no-break spaces). The sentences in be, bg, hy and ka were not checked by a native speaker.
- [x] 2.3 Checklist shows the 27.3 title and the guidance under the list. Verify: task 4.4. Title seen; the rewritten guidance and the Choose Apps message were seen in 4b.4.

## 3. Documents

- [x] 3.1 `docs/user-guide.md`, `.uk.md`, `.ru.md`: the permissions section for 27.3. Verify: `scripts/md2html.py` builds all three. Done. `md2html.py` builds the three guides; each holds the 27.3 paragraph. The guides do not say "Always": whether the whole-Mac switch has that choice is task 4.2.
- [x] 3.2 `README.md`, `NOTES-3WAY.md`, `CLAUDE.md`. Verify: no remaining statement that 27 has a single "Device Control and Data Access" list without the 27.3 note. Done. The user guide's older sentence that macOS 27 "merged" Input Monitoring into the one list is left as written: 27.3 still has an Input Monitoring list in System Settings' service table, and what the user sees is task 4.7.

## 4. Measured on macOS 27.3 (build 26C62), installed test builds, with the user, 15 December 2026

- [x] 4.1 Chosen-apps grant. **It does not work, and the app could not tell.** TextEdit chosen, Notes not: `nway: win → uk` and the layout switch in both; `cycle begin: … erase 7` posted and nothing arrived in either; Notes logged `secure: focused element unavailable (AXError -25211)`; startup logged `hold: could not create the tap`. `AXIsProcessTrusted()` true throughout, also with no app chosen. `Permissions: accessibility=true inputMonitoring=true postEvent=false` (that build; since 4b.2 the same grant logs `accessibility=false … postEvent=false — added with Choose Apps`).
- [x] 4.1a Override System Protections: `postEvent=true`, `hold: tap ready`, both words converted, `hold: 1 key event(s) held during a rewrite and sent on` in both apps.
- [ ] 4.2 "Ask First": not run. It is a per-app choice inside Choose Apps, which 4.1 shows cannot work for this app, so it no longer blocks.
- [x] 4.3 The Accessibility row's button: the app appears under **+ → Recently Requested**, so the request reaches macOS; no system prompt was reported. The Input Monitoring row's button did nothing at all (no prompt after a reset); `Privacy_ListenEvent` opened the Input Monitoring list when opened by hand, and the button now opens it. Not checked: which list `Privacy_Accessibility` opens from the button.
- [x] 4.4 Checklist in English, on screen: title "System & App Protection Override", step count, notice and Reset. First version overlapped its rows and cut off its status line; fixed and seen fixed. **uk and ru not seen.** The Choose Apps message was written after 4.1 and was seen in 4b.4.
- [x] 4.5 Two restarts as a login item (15 December 2026, test build 7, booted 14:05 and 14:11 local). Both launches, about two minutes after boot, read `accessibility=true inputMonitoring=true postEvent=true` at once, created the key-hold tap and started monitoring. **The false "missing" reading of the morning did not recur, so the 15-second wait was not exercised by a real boot** and its length remains a judgement; it was exercised only with the grant really removed.
- [x] 4.6 Grant switched off and relaunch: `read as missing … waiting 15 s … nothing reset`, checklist 16 s later. Reset cleared both entries although Input Monitoring was held, was pressed twice because nothing visible happened, and left the running process reading Input Monitoring as granted; now it clears what reads missing and relaunches. **The new Reset has not been pressed.**
- [x] 4.7 Input Monitoring: its own list still exists; after granting, macOS itself offers "Quit & Reopen", and the app restarted and created its tap. New in 27.3: a permanent menu-bar indicator, "Switcher3Way — Accessing keyboard and mouse".

## 4b. Found in that session

- [x] 4b.1 Retry storm: a tap that cannot be created was retried by every caller (watcher every 2 s, each failure its own 5 s retry): 852 failures in a minute. One retry at a time with backoff to 60 s; `.tap` fault after three. Verify: built; the state has not been re-entered since.
- [x] 4b.2 `Permissions.accessibility` on 27.3 is trusted and able to post; `accessibilityIsLimited` drives the checklist's Choose Apps message; a "no" from the post preflight is checked against creating an active tap, because the Input Monitoring preflight proved to be cached per process. Verify: under the override the build starts normally (`postEvent=true`, monitoring started). Seen under Choose Apps in 4b.4, where the first form of the second check (a session-level tap) proved wrong and was replaced by the key-hold tap.
- [x] 4b.3 Strings: the 27.3 list name and both button names from the loctable; the guidance and the Choose Apps sentence, 16 languages. `onboarding.grantedNotRunning` was English only until 4b.5.
- [x] 4b.4 See the Choose Apps message on screen, then upgrade to the override while the app runs. Seen 15 December 2026, test build 6. Choose Apps: row open, orange message naming the cause and the fix, "Step 1 of 2", log `added with Choose Apps: cannot type, treated as not granted`. Override granted with the app running: the row ticked by itself, monitoring started without a relaunch (`hold: tap ready`), and the next word was converted. **`CGPreflightPostEventAccess()` went on saying no in that process after the override was granted**, so the second check is needed, and it has to be the key-hold tap: test build 5 used a session-level tap, which a Choose Apps grant also passes, and the checklist said "working" over an app that could not type. Under Choose Apps macOS also asks per application ("Allow … to temporarily control Viber.app … until tomorrow"); the word was not replaced after allowing it. A removal while running was noticed too (`health: permission revoked while running`).
- [x] 4b.5 Translate `onboarding.grantedNotRunning` (15 languages). Done, with two rewordings in all 16: the finished status line no longer names "Accessibility" (wrong on 27.3), and the notice speaks of one permission, not "these". Checked by script: every table has every key. Not read by a native speaker in be/bg/hy/ka; no language but English seen on screen.

## 5. Record

- [x] 5.1 `swift test`, count as printed. 207 tests, 1 skipped, 0 failures, three runs in a row. **A run before those three printed "1 failure" and its output was not kept, so the failing test is not known.** This change touches no file the suite compiles.
- [x] 5.2 `openspec validate follow-the-27-3-permission-split`. Valid.
- [x] 5.3 `version.json` 1.7.11 (build 64) with release notes in en/uk/ru. The checksum is still 1.7.10's until the DMG is built.
