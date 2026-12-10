# Tasks

To be applied on the Windows machine. Groups 1 to 3 are core work and can be done and tested without the app; 4 to 7 need a packaged build. Record what was run and what it printed under each task.

## 1. Abbreviations and the vowel-less rule

- [ ] 1.1 Add a test that enumerates every string `HeldWordSettlesAlone` can convert: each listed English short word rendered on the uk and ru layouts that has no vowel of that language. Verify: it prints 117 per language and, before any other change, fails naming `шт`, `гл` and `фт` as unclassified abbreviations.
- [ ] 1.2 Add `VowelLessAbbreviations` to both cores (the fixture's tokens plus `шт`, `гл`, `фт` for uk and ru) and make `HeldWordSettlesAlone` return false for a listed word. Keep `шт` in `ShortWordReview.mirrors`. Verify: `шт` typed alone on uk and on ru is `Defer`, not converted; `щт` still settles; the enumeration test passes with every string classified.
- [ ] 1.3 Rewrite the comment on `VowelLessHeldWordEnabled` and the fixture test's wording: "0 of 76" is now true by construction, and the enumeration is the evidence. Verify: `VowelLessHeldWordTests` and the paragraph simulation print the same numbers as before for everything except the new table.
- [ ] 1.4 A script that fails when the Swift and C# tables differ. Verify: it passes, and fails when one entry is removed from either.

## 2. The exception list on held runs

- [ ] 2.1 In `Engine.SettleHeldRun`, skip a word the never-convert list names and convert the rest; rewrite nothing and leave the layout when nothing is left. Verify: a unit or engine-level test for a listed word inside a held run, and for a run made only of a listed word.
- [ ] 2.2 On a packaged build, add `шт` to Exceptions and type `in my` on the Ukrainian layout, then `шт` between two English short words. Verify: the log lines are recorded here and `шт` stays in the second case.

## 3. Rescued words and phrase corrections

- [ ] 3.1 `WordKind.Rescued(lang)` in the C# `PhraseTracker`, with an injected word check; `BuildCorrection` re-renders a rescued word only when the result is a word of the target language. `Engine` records rescues with it. Verify: tests for `Ьшскщіщае`/`Microsoft` followed by a word that locks the phrase uk (stays `Microsoft`), for a rescued word whose re-rendering is a real word (converts), and every existing phrase test unchanged.
- [ ] 3.2 Re-run `TypingSimulationTests` and the corpus tables. Verify: no row changes; the numbers are recorded here.
- [ ] 3.3 In Notepad on a packaged build, type `Microsoft Store була` on the Ukrainian layout. Verify: `Microsoft` stays, with the log lines recorded here.
- [ ] 3.4 **On the Mac:** the same kind in `PhraseTracker.swift`, `AppDelegate` recording rescues with it, and the matching tests. Verify: `swift test` passes and the count is recorded here.

## 4. The read-back after a line break

- [ ] 4.1 Reproduce before changing anything. A local page with a `<textarea>`, in Chrome and in Edge, `diagrewrite` on: a wrong-layout word on line 1, on line 2, after a blank line, and at the very start of a line. Verify: a table of case → result (`Ok`/`Mismatch`/`Unverified`), with the reader's raw text, caret offset and slice for each, and whether the converted text was on screen before any repair. If nothing reproduces, ask the user which version his home machine ran and stop this group.
- [ ] 4.2 Fix what 4.1 shows, in `TextRewriter`. Verify: every row of the 4.1 table is `Ok` or `Unverified` with the conversion left in place.
- [ ] 4.3 Re-run the case the position check exists for: a replacement that lands beside the original. Verify: still `Mismatch`, and still repaired.
- [ ] 4.4 Re-run the 0.7.3 browser checks (a `contenteditable` page, Gmail compose). Verify: unchanged.

## 5. A selection in Roundcube's editor

- [ ] 5.1 Reproduce in Roundcube's HTML editor (the Docker setup used for 0.7.3): select a word with the mouse, press the trigger. Log the focused element's control type and what `HasSelection` returns. Verify: the result is recorded here. If the selection is found, stop this group and say so.
- [ ] 5.2 Make `HasSelection` answer unknown for a focused element that is not an edit control. Verify: the selected word converts in Roundcube's HTML editor and in its plain-text editor.
- [ ] 5.3 Check the backstop: with text selected in Notepad and a word in the buffer, an automatic rewrite must still not erase the selection. Verify: recorded here.
- [ ] 5.4 With nothing selected and an empty buffer, press the trigger in Notepad and in a browser field. Verify: "nothing to convert", and the clipboard holds what it held before.

## 6. Check for updates on the Store build

- [ ] 6.1 The manual check on a packaged build asks the Store on a pool thread with a timeout and reports one of three answers. Verify: with a sideload build that has no Store entry the answer is "could not check", not "up to date"; the UI thread is never blocked (`UiWatchdog` silent with the network off).
- [ ] 6.2 Run the App Certification Kit on the Store package. Verify: the "Blocked executables" test passes and the result is recorded here.
- [ ] 6.3 Strings for the three answers in the languages the Settings window is translated into. Verify: `windows/tools/check-localization.py` reports no new gaps for these keys.

## 7. The log folder

- [ ] 7.1 On a clean Store install (no `%APPDATA%\Switcher3way` beforehand) and on one that had the MSI first, record where `switcher3way.log` and `settings.json` actually are. Verify: both layouts are written down here.
- [ ] 7.2 Resolve the log directory once and use it for writing, for the path shown in Settings and for "Open log folder". Verify: the button opens the folder that holds the log in both installs of 7.1, and no error dialog appears.
- [ ] 7.3 Correct `CLAUDE.md`, which says `%APPDATA%\Switcher3way` is shared and not redirected to `LocalCache`. Verify: it states what 7.1 found.

## 8. Ship

- [ ] 8.1 `windows/whats-new.md` in its four languages, `CLAUDE.md`, and the user guides where they describe the exception list. Verify: the Store text is under 1,500 characters per language.
- [ ] 8.2 Version 0.8.1 in `Package.appxmanifest` and the build script; read the identity back out of the built package. Verify: it reads 0.8.1.0.
- [ ] 8.3 `openspec validate windows-field-fixes-after-0-8-0 --strict`. Verify: it passes.
- [ ] 8.4 Reply to the user: what was fixed, that `шт` no longer needs an exception, and a request to retest the multi-line field and the update check on his home machine.
