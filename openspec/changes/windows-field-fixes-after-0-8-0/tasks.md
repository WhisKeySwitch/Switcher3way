# Tasks

To be applied on the Windows machine. Groups 1 to 3 are core work and can be done and tested without the app; 4 to 7 need a packaged build. Record what was run and what it printed under each task.

Applied on 10 December 2026. Three things did not go as the proposal expected, and the artifacts were corrected to match: the multi-line mismatch is a lagging reader, not a line-break offset (group 4); the Roundcube selection is found, so that fix was not made (group 5); and "Check for updates" points to the Store page instead of asking the Store (group 6).

## 1. Abbreviations and the vowel-less rule

- [x] 1.1 Add a test that enumerates every string `HeldWordSettlesAlone` can convert: each listed English short word rendered on the uk and ru layouts that has no vowel of that language. Verify: it prints 117 per language and, before any other change, fails naming `шт`, `гл` and `фт` as unclassified abbreviations.
  - `VowelLessEnumerationTests` (Windows core). It prints `117 convertible strings` for uk and for ru; the two sets are the same, because no listed English short word uses a key the layouts type differently as a consonant.
  - With the three left out of the table it fails with `unclassified, abbreviation or noise? гл (uk), фт (an), шт (in)`. The other 113 are in the test's reviewed noise list; `см` was already in the fixture.
  - The test also fails on a string listed both ways, and on a noise entry that is no longer convertible.
- [x] 1.2 Add `VowelLessAbbreviations` to both cores (the fixture's tokens plus `шт`, `гл`, `фт` for uk and ru) and make `HeldWordSettlesAlone` return false for a listed word. Keep `шт` in `ShortWordReview.mirrors`. Verify: `шт` typed alone on uk and on ru is `Defer`, not converted; `щт` still settles; the enumeration test passes with every string classified.
  - `VowelLessAbbreviations.cs` and `.swift`: 28 uk, 28 ru, 26 en. `HeldWordSettlesAlone` takes the typed language and answers no for a listed word.
  - `VowelLessHeldWordTests.An_abbreviation_typed_alone_is_held_and_noise_still_settles`, real Hunspell, uk and ru: `шт` is `Defer` reading as `in` and does not settle; `щт` is `Defer` reading as `on` and settles.
  - `шт` is still absent from the short-word lists (`ShortWords.cs` untouched apart from a read accessor for the test); `ShortWordReview.mirrors` untouched.
- [x] 1.3 Rewrite the comment on `VowelLessHeldWordEnabled` and the fixture test's wording: "0 of 76" is now true by construction, and the enumeration is the evidence. Verify: `VowelLessHeldWordTests` and the paragraph simulation print the same numbers as before for everything except the new table.
  - Comments rewritten on `VowelLessHeldWordEnabled` (C#) and `vowelLessHeldWordEnabled` (Swift), and on both fixture tests. The C# fixture test now also asserts every fixture token is in the production table.
  - Printed numbers compared against an untouched checkout of the same commit, all 139 tests that existed: the only measurement line that differs is the reworded `vowel-less rule: 0/76 listed abbreviations would convert (zero by construction)`. Recall 57.5% and 69.9%, 0 mangled paragraphs, against-the-phrase 20/34 and 15/29, the kept-typo table: all identical.
  - The paragraph simulation does not model the vowel-less rule at all, so it could not have moved. That is a gap in the simulation, not a result.
- [x] 1.4 A script that fails when the Swift and C# tables differ. Verify: it passes, and fails when one entry is removed from either.
  - `scripts/vowel-less-tables.py --check`: `the tables match`, exit 0. With `шт` removed from the Swift table: exit 1, `uk: missing from the Swift table: шт`. With `кг` removed from the C# table: exit 1, `uk: missing from the C# table: кг`.

## 2. The exception list on held runs

- [x] 2.1 In `Engine.SettleHeldRun`, skip a word the never-convert list names and convert the rest; rewrite nothing and leave the layout when nothing is left. Verify: a unit or engine-level test for a listed word inside a held run, and for a run made only of a listed word.
  - Done in `PhraseTracker.BuildCorrection`, not in `SettleHeldRun`: the tracker takes a never-convert check the way it takes its renderer, and `Engine` passes `IsNeverConvert`. So the list holds for every correction that would re-render a held word, including the one a later long word starts, which the design's wording would have missed.
  - A listed word is reproduced as typed and the rest convert; the segment starts at the first word that really changes; a run of only listed words has no correction, and `SettleHeldRun` then logs `held words agree, but there is nothing to convert` and neither rewrites nor switches.
  - Tests in `PhraseTrackerTests`: `skipsAWordOnTheExceptionList_andConvertsTheRest` (`щт шт ьн` becomes `on шт my`), `startsAfterAListedWordAtTheFront`, `ofARunMadeOnlyOfListedWords_isNull`, `theExceptionListAlsoMatchesTheConvertedForm`.
- [x] 2.2 On a packaged build, add `шт` to Exceptions and type `in my` on the Ukrainian layout, then `шт` between two English short words. Verify: the log lines are recorded here and `шт` stays in the second case.
  - Sideload test build, Notepad, scripted keys, `шт` added to `NeverConvertWords` for the run and removed after.
  - `in my` on the Ukrainian layout: screen `шт my`, layout en. Log: `"шт" reads as in [en] — too short to act on`, `"ьн" has no vowel in uk, settling -> [en]`, `2 short words agree -> [en] "my"`.
  - `is in my`: screen `is шт my`. Log: `2 short words agree -> [en] "is шт"`.
  - `in in`: screen `шт шт`, layout uk. Log: `held words agree, but there is nothing to convert — left alone`.
  - Without the exception, on the same build and again on 0.8.1: `2 in` on uk and on ru stays `2 шт`; `3 ru 2 in` stays `3 кг 2 шт`; `on` becomes `on`; `in my` becomes `in my` (held, then converted with the phrase).

## 3. Rescued words and phrase corrections

- [x] 3.1 `WordKind.Rescued(lang)` in the C# `PhraseTracker`, with an injected word check; `BuildCorrection` re-renders a rescued word only when the result is a word of the target language. `Engine` records rescues with it. Verify: tests for `Ьшскщіщае`/`Microsoft` followed by a word that locks the phrase uk (stays `Microsoft`), for a rescued word whose re-rendering is a real word (converts), and every existing phrase test unchanged.
  - `WordKind.Rescued(lang)`, `PhraseTracker.WordCheck`, `NWayResolver.IsWord` (letter core, dictionary available, short-word list, dictionary hit). `Engine` records a rescue as `Rescued` and passes `IsWord`. Without a word check a rescued word is never re-rendered.
  - Tests: `doesNotTurnARescuedNameBackIntoKeyboardMash`, `reproducesARescuedNameInsideTheSegment`, `overturnsARescueWhenTheResultIsAWord`, `withoutAWordCheck_leavesARescuedWordAlone`, `ARescuedWordDoesNotLockThePhrase`.
  - The 16 phrase tests that existed pass unchanged. Core suite: 340 passed (was 325).
- [x] 3.2 Re-run `TypingSimulationTests` and the corpus tables. Verify: no row changes; the numbers are recorded here.
  - Same comparison as 1.3, after all of groups 1 to 3: no measurement row changed. The simulation's `Session` has no branch for a rescued word, so these tables cannot see this rule either; the unit tests above are its evidence.
- [x] 3.3 In Notepad on a packaged build, type `Microsoft Store була` on the Ukrainian layout. Verify: `Microsoft` stays, with the log lines recorded here.
  - Typed literally, this sentence does not reach the defect, on any build: the rescue moves the layout to English, `Store` is then a valid English word and locks the phrase, and `,ekf` (`була`: the letter `б` is on the comma key, so three letters) is kept as "too short to decide, and the phrase reads as another language". Screen: `Microsoft Store ,ekf`. `Microsoft` stays, for a reason that has nothing to do with this change. How the user's phrase came to be corrected toward uk with `Store` in it is not known; his log line is quoted in the design.
  - A sequence that does produce a phrase correction over a rescued name, on the Ukrainian layout: `Microsoft 365 dthcsz` and `Microsoft wt dthcsz`.
  - **Store 0.8.0** (before): `Ьшскщіщае 365 версія` and `Ьшскщіщае це версія`. Log: `rescue -> [en]`, `"Ьшскщіщае" -> "Microsoft"`, then `phrase -> [uk] "Ьшскщіщае 365 версія"` and `1 short words agree -> [uk] "Ьшскщіщае це"`.
  - **Test build and 0.8.1** (after): `Microsoft 365 версія` and `Microsoft це версія`. Log: `"dthcsz" -> "версія" [uk]` as a single word, and `1 short words agree -> [uk] "це"`.
- [x] 3.4 **On the Mac:** the same kind in `PhraseTracker.swift`, `AppDelegate` recording rescues with it, and the matching tests. Verify: `swift test` passes and the count is recorded here.
  - **Written and partly checked on the Windows machine, still to be run on the Mac.** `PhraseTracker.swift` (`.rescued`, the word check), `NWayResolver.isWord`, `AppDelegate` (records `.rescued`, passes the check; also passes `typedLang` to the vowel-less predicate), `RescuedWordTests.swift` (7 tests).
  - The Swift core compiles with the Windows toolchain (6.3.3). `swift test` cannot run there: the app target needs AppKit, `QuarantinedCandidateTests.swift` does not compile on that toolchain (main-actor `setUp`, not from this change), and its XCTest crashes at discovery on main-actor test classes. Through a stand-in runner in a scratch copy: the 7 new tests, the 6 vowel-less predicate tests and the 18 existing `PhraseTrackerTests` pass, 62 checks, 0 failed.
  - Not compiled anywhere: the `AppDelegate.swift` edits. Not run: the AppKit-guarded tests.
  - **Later, on the Mac, 2026-12-10 (recorded in #144; supersedes the three notes above):** it builds, and `swift test` runs 195 tests with 0 failures in three runs out of four. One run reported "1 failure (0 unexpected)" with no failing test named in its output; it did not recur, and the same thing was seen once before this change, so it is not from this code.
  - **Ticked on 2026-12-11 at the maintainer's instruction.** Installed app: the maintainer reports the two phrases `Microsoft 365 dthcsz` and `Microsoft wt dthcsz`, typed on the Ukrainian layout in TextEdit, confirmed. Reported in one line; the build, the text each line came out as and the `swift test` total of that day were not given and are not recorded here.
  - **What was open on 10 December, before the report above:** the installed app is not checked. `Microsoft Store була` on the Ukrainian layout has not been typed on a Mac build, and the 1.7.9 DMG was cut before this code and does not contain it.

## 4. The read-back after a line break

- [x] 4.1 Reproduce before changing anything. A local page with a `<textarea>`, in Chrome and in Edge, `diagrewrite` on: a wrong-layout word on line 1, on line 2, after a blank line, and at the very start of a line. Verify: a table of case → result (`Ok`/`Mismatch`/`Unverified`), with the reader's raw text, caret offset and slice for each, and whether the converted text was on screen before any repair. If nothing reproduces, ask the user which version his home machine ran and stop this group.
  - **The hypothesis was wrong, and the defect is not about the line break.** On a plain page every case verifies `Ok`, in Chrome and Edge, on the unfixed build: line 1, line 2, after a blank line, mid-line on line 2, line 3 (5 of 5 in Chrome; Edge the same after the fix). The reader's slice agrees with the caret.
  - The user's log lines are reproduced exactly on a page that does work per keystroke (the test page rebuilds 200 elements on every input event, over 2,000 static ones). There the browser's accessibility tree runs 200 to 500 ms behind the field, and the reader shows the past:

    | case | reader before the rewrite | read 1 | read 2 | verdict | field, per the page's own record |
    |---|---|---|---|---|---|
    | Chrome, line 2, `Cnfy? ` | `ий рядок⏎Cnfy?` (no space yet) | `к⏎Cnfy` | `к⏎Cnfy` | Mismatch, repaired to `Cnfy? ` | not captured (the page's record had rolled over) |
    | Chrome, line 2, `ajnj/ ` | `y? zr yf ajnj/` | `f ajnj` | ` фото.` | Mismatch, repaired to `ajnj/ ` | `? zr yf фото. ` then `? zr yf ajnj/ ` |
    | Chrome, line 2 mid, `ghbdsn ` | `ок⏎другий ghbds` | `й ghbds` | `гий при` | Mismatch, repaired | `другий привіт ` then `другий ghbdsn ` |
    | Chrome, line 2 mid, `lhe;t ` | `й ghbdsn lhe;t` | ` lhe;t` | `sn дру` | Mismatch, repaired | ` ghbdsn друже ` then ` ghbdsn lhe;t ` |
    | Edge, line 2, `Cnfy? ` | unreadable (tree not built yet) | | | Unverified | conversion kept |
    | Edge, line 2, `ajnj/ ` | `, zr yf ajnj/ ` (current) | `, zr yf ajnj/ ` | `, zr yf ajnj/ ` | Mismatch, repaired | `, zr yf фото. ` then `, zr yf ajnj/ ` |

  - So: 5 of 6 rewrites were called mismatches and typed back. For four of them the page's record shows the conversion in the field first; the fifth was not captured. In four the photograph already lacked the last typed characters; in the fifth (Edge) the photograph was current and the reader then stood still for the 300 ms the rewrite took. `caret` was 76 or 78 in every row, which is the probe's cap: the caret count is saturated on any real page and says nothing.
  - On a much heavier page (20,000 elements, 3,000 rebuilt per key) the reader does not see the field at all and every rewrite is `Unverified`, which was already harmless.
  - The home machine's version was not needed: the unfixed test build carries the 0.8.0 verification unchanged.
- [x] 4.2 Fix what 4.1 shows, in `TextRewriter`. Verify: every row of the 4.1 table is `Ok` or `Unverified` with the conversion left in place.
  - `TextRewriter.Verify` now waits for a reader that has not caught up, up to 1.2 s, and judges only a reading it can believe; the rules are in its summary comment, and the two text tests are `ReadBackJudge` in the core (`ReadBackJudgeTests`, 12 cases from the logged readings). All of it applies only where the caret count is unusable; where it is usable (Notepad) the judgment is unchanged.
  - Same page, same cases, test build 0.8.0.3 and again 0.8.1: 8 rewrites across Chrome and Edge, 0 mismatches, nothing put back. Log: `the reader caught up after 432 ms`, `257 ms`, `242 ms`, `1122 ms`; three `Unverified` in Edge where the tree was not built yet. The page's record ends `, zr yf фото. ` and ` привіт друже `.
  - Light pages after the fix: 10 of 10 `Ok` (5 cases, both browsers), none slower: a first reading that matches returns at once.
  - One case took 1,122 ms of the 1,200. A page slower than the test page will run out of time; the result is then `Unverified` with the conversion left in place when the reader was behind or frozen, never a repair.
- [x] 4.3 Re-run the case the position check exists for: a replacement that lands beside the original. Verify: still `Mismatch`, and still repaired.
  - Rig: the test page ignores the first 7 Backspaces, so the erase does nothing and the new text lands beside the old. Chrome and Edge: `Mismatch`, `removed the 7 characters it had inserted; the original text is untouched`, field back to `другий ghbdsn `. As before.
  - Second rig, the new text never arrives (the page ignores 7 insertions after the erase): `Mismatch` after 1,269 ms and 1,230 ms, `the reader still shows the rewrite half done … not repairing`. **This is a deliberate change.** The old code would have erased 7 more characters, which never landed, out of the text before the word, and retyped the original. No repair is safe on that reading, because a late reader and a half-finished rewrite look the same and need opposite repairs. The field is left as the reader shows it (the word gone), the user gets the "couldn't convert" notice, and the layout is not switched.
  - Notepad, where the caret can be counted: the seven phrase-correction cases from 0.8.0 give the same results on 0.8.1 (the one that differs is Notepad's own autocorrect of `програмаа`, as recorded in that change).
- [x] 4.4 Re-run the 0.7.3 browser checks (a `contenteditable` page, Gmail compose). Verify: unchanged.
  - A `contenteditable` box on the local test page, Chrome and Edge, fixed build: 6 of 6 rewrites `Ok`.
  - Gmail compose was not done on 10 December: it is the user's mailbox and has to be typed into by hand.
  - **Gmail compose, 2026-12-11, typed by the maintainer; figures read from the debug log** (`%APPDATA%\Switcher3way\Logs\switcher3way.log`, 17:42 to 17:47). The running build was the sideload 0.8.1.0 (Developer-signed), not the Store-signed one, which is also installed. Chrome, the compose body (`class='Am aiL Al editable …'`), three lines: 19 rewrites in the compose box, 17 automatic and 2 by the manual trigger (convert `руддщ` to `hello`, then undo), 19 `Ok`, 0 `Mismatch`, 0 `Unverified`. In 16 of the 19 the first read-back showed the rewrite half done (`привіт hello перев` for `… перевірка `) and the second matched; none needed a third. That is the lagging reader this section is about, waited out, not repaired. Words: `ghbdsn`, `gthtdshrf`, `nhj[b` to Ukrainian and `руддщ`, `црфе`, `удіу` to English, alternating, so the layout switched each time (`via Primary`). Keys typed during a rewrite were held and sent on after it every time (`hold: sent on N key event(s)`).
  - Not covered by that run: Edge, and the Store-signed package. One word ended with Enter and was left as typed, with its reason logged (`the word ends with Enter, whose boundary character cannot be re-typed`); that is existing behaviour.

## 5. A selection in Roundcube's editor

- [x] 5.1 Reproduce in Roundcube's HTML editor (the Docker setup used for 0.7.3): select a word with the mouse, press the trigger. Log the focused element's control type and what `HasSelection` returns. Verify: the result is recorded here. If the selection is found, stop this group and say so.
  - Local Roundcube (current `roundcube/roundcubemail` image, Elastic skin) in Edge. Typed `ghbdsn`, double-clicked it, pressed the trigger.
  - Plain-text editor: focused element `type=50004 class='form-control'`; `selection: read 6 chars after 10 ms`, `"ghbdsn" → 2 candidate(s)`, converted, `Ok`.
  - HTML editor (TinyMCE): focused element `type=50026 class='mce-content-body '`, the editor body itself, not the document; the selection is found and converted, `Ok`.
  - **The selection is found, so this group stops here**, as the task says. The user's failure is not reproduced. Chrome was not tested: my script could not get past Roundcube's sign-in form there.
  - What ships instead is evidence for next time: when the app decides nothing is selected it now logs the focused element, `selection: focused element type=… class=… framework=… reports N range(s), none with text`. His next log will name the element that answered.
  - **Run again on 2026-12-11, in Chrome as well** (sideload 0.8.1.0, Roundcube 1.7.7 with TinyMCE 5 from the same image, Chrome 158 with a fresh profile and Edge as a guest; trigger Ctrl Ctrl). The word `ghbdsn` was typed, selected with a real double-click, and the page was asked what was selected before the trigger was pressed. Counts are small.
    - **His log line is reproduced.** Chrome, HTML editor, the first trigger after the browser starts: in 2 of 7 runs (log 18:12:50, 18:13:53) the word was selected and ignored, with `selection: focused element type=50030 class='' framework='Chrome' reports 1 range(s), none with text` and `(nothing selected …)`. The focused element is a document, its text pattern reports no selection while the editor's frame holds one, and the copy probe is never tried. Of the other five, four converted (18:14:13, 18:14:53, 18:25:55, 18:33:17; in each the focused element was `type=50033`, no text pattern, so the answer was unknown and the copy probe found the word) and one was ignored for the clipboard reason below (18:14:33).
    - **It is not the steady state here.** Attempts two to six in the same Chrome session (18:26:08 to 18:26:58): 5 of 5 converted, with no focused-element line, which means the selection was confirmed. One drag selection (18:15:17): converted. He had twelve refusals in a minute, so on his machine the document keeps the focus; what makes it do so is still unknown, and his browser is still unknown.
    - Chrome, plain-text editor, fresh browser each time: 11 of 12 converted (18:07:39 to 18:10:50; the failure is 18:06:33, below). Edge: plain 1 of 1 (18:23:06), HTML 1 of 1 (18:25:11).
    - **Three earlier trigger presses in the log are rig failures and are not counted** (18:04:30, 18:05:32, 18:05:59). The script's click to focus the editor landed on the editor's toolbar, the six keys went to the page and not into the field, and the page reported the field empty before and after. Nothing was selected, and the app's `reports 1 range(s), none with text` and `(nothing selected …)` were the right answer. Fixed in the script before the counted runs.
    - **Three other ways a real selection is ignored, found on the way.** None is his log line.
      - The copy probe waits 300 ms. With the page made busy when the trigger arrives: 250 ms and 500 ms converted (the copy took 120 and 280 ms); 1,000 ms gave `no copy arrived within 300 ms — treating as nothing selected`. The copy then landed late, and the clipboard was left holding the selected word, not what the user had there.
      - If the clipboard already holds the same text as the selection and the accessibility tree cannot confirm a selection, the copy is discarded (`clipboard unchanged and no selection confirmed`). Seen once, with the clipboard left over from the case above. This is the trade-off the comment in `Selection.Read` describes.
      - **Once, the selected word was replaced by the letter `c`** (Chrome, plain-text editor, the 1 of 12 above): focused element unknown, `no copy arrived within 300 ms`, and the field held `c` where `ghbdsn` had been. The probe's C arrived as a letter. Not explained and not seen again in 11 further runs.
    - **Where the figures come from.** The app's log has the decisions and their times. What the field held, what was selected, the page delays, which browser a run was in, and the versions (Chrome 158, Roundcube 1.7.7, TinyMCE 5) come from the test script's own output, read from the page through the browser's debugging port; the clipboard was read after the run. None of that is in the app's log, and the script's output was not kept.
    - Not run: his Roundcube version and skin, Firefox (not installed), the Store-signed package. Two last runs (a word already in the message, as in a reply) gave no result: the test rig failed.
    - What this says about 5.2: the rule that fits the evidence is narrower than the one written there. A **document whose framework is `Chrome`** that reports no selection is not a flat no, because the selection can sit in a frame under it. That leaves Notepad and Word as they are, if their documents report another framework, which has to be read from a log before the rule is written. Not implemented.
- [ ] 5.2 Make `HasSelection` answer unknown for a focused element that is not an edit control. Verify: the selected word converts in Roundcube's HTML editor and in its plain-text editor.
  - **Not done, on purpose.** Not reproduced, and the proposed rule is not safe as written: Windows 11 Notepad's text area is itself a Document (`type=50030 class='RichEditD2DPT'`, seen in this change's rewrite logs), so "unknown for anything that is not an edit control" would run the copy probe in Notepad and Word on every empty trigger press. The rule has to be drawn from what his log shows.
- [ ] 5.3 Check the backstop: with text selected in Notepad and a word in the buffer, an automatic rewrite must still not erase the selection. Verify: recorded here.
  - Not run: nothing in the selection logic changed.
- [ ] 5.4 With nothing selected and an empty buffer, press the trigger in Notepad and in a browser field. Verify: "nothing to convert", and the clipboard holds what it held before.
  - Not run: nothing in the selection logic changed.

## 6. Check for updates on the Store build

- [x] 6.1 The manual check on a packaged build asks the Store on a pool thread with a timeout and reports one of three answers. Verify: with a sideload build that has no Store entry the answer is "could not check", not "up to date"; the UI thread is never blocked (`UiWatchdog` silent with the network off).
  - **Changed by decision on 10 December: the app does not ask the Store.** The query was built and worked (a sideload build answered "could not check"). It was taken out because the Store listing, in eight places, and the privacy page say the Store build makes no network connections at all, and a request made on the app's behalf would have weakened that promise for a small convenience.
  - What "Check for updates" does on a packaged build now: a window titled "Updates come from the Microsoft Store", the installed version, and the buttons "Open Microsoft Store" and "Later". No call to another process, nothing to time out, so nothing for `UiWatchdog` to catch.
  - Verified on 0.8.1 with the new `diagupdate` switch: the window's text and both buttons read back through UI Automation; log `update: packaged build — pointing to the Store page`.
  - Not verified: pressing "Open Microsoft Store". It uses the same launcher call as the rating fallback.
- [x] 6.2 Run the App Certification Kit on the Store package. Verify: the overall result is PASS, the optional "Blocked executables" test shows no message that is a call of ours, and the result is recorded here. (As first written this asked for that test to pass, which no .NET app does; reworded on 11 December 2026 to what the run can show.)
  - Run by the maintainer on 10 December 2026 against the 0.8.1.0 Store package: **overall PASS**, 23 of 24 tests. The one failure is the optional "Blocked executables" test, as in the only other run on record, the WinUI 3 redesign's (18 messages, recorded there as a test no .NET app can pass). Its 21 messages are the bundled runtime, the WinAppSDK bootstrapper, the apphost's `ShellExecuteW` import, `en.dic` containing "bash" and "reg", and three of ours: `cmd.exe` and `powershell.exe` in `Switcher3way.dll` (the default excluded-apps list) and `cmd` in `Switcher3way.Core.dll` (a listed English short word). None of the three is new in this change, and none is a call.
  - Earlier the same day, before that run, **the kit could not be run from the working session:** it needs an elevated session. Command: `pwsh windows/build-msix.ps1 -Version 0.8.1 -Certify` from an administrator prompt.
  - What was checked instead: the names of blocked programs inside the Store package's own binaries. `Switcher3way.dll` holds `cmd.exe`, `powershell` and `wscript`, exactly as the certified 0.8.0 package does (the default excluded-apps list and `WScript.Shell`). This change adds none, and with the Store query gone it adds no installer or Store API reference either.
- [x] 6.3 Strings for the three answers in the languages the Settings window is translated into. Verify: `windows/tools/check-localization.py` reports no new gaps for these keys.
  - Three keys (`update.store.title`, `update.store.text`, `update.store.open`) in all 16 language blocks. `check-localization.py`: en, uk, ru, bg 143 of 143; the other twelve unchanged at 86 missing. `--require en,uk,ru,bg` exits 0.
  - The twelve partial languages were written by me and not read by a speaker.

## 7. The log folder

- [x] 7.1 On a clean Store install (no `%APPDATA%\Switcher3way` beforehand) and on one that had the MSI first, record where `switcher3way.log` and `settings.json` actually are. Verify: both layouts are written down here.
  - Test package 0.8.0.1 (sideload; the mechanism is the same for a Store-signed package).
  - **Real folder present** (this machine; the direct-download build or an unpackaged run made it): `C:\Users\<user>\AppData\Roaming\Switcher3way\settings.json` and `…\Roaming\Switcher3way\Logs\switcher3way.log`. Nothing under the package.
  - **No real folder** (moved aside for the test, then restored): the first write created `C:\Users\<user>\AppData\Local\Packages\IronMade.Switcher3Way_<id>\LocalCache\Roaming\Switcher3way\Logs\switcher3way.log`, and `%APPDATA%\Switcher3way` did not exist for any other program. `settings.json` was not written during the observation (a first run saves nothing until a setting changes); it is created by the same call and the user's own clean install has it beside the log.
  - Consequence not in the proposal: on a clean machine the Store build and a sideloaded test build do not share settings, and a direct-download install made later does not see the Store build's settings.
- [x] 7.2 Resolve the log directory once and use it for writing, for the path shown in Settings and for "Open log folder". Verify: the button opens the folder that holds the log in both installs of 7.1, and no error dialog appears.
  - `Diagnostics.Dir` creates the folder the way the app always has and then looks where it landed (`PackageInfo.RedirectedRoaming`). Writing, the path in Settings and "Open log folder" all read that value.
  - Verified with the new `diaglogfolder` switch. Real folder present: `the log is in …\AppData\Roaming\Switcher3way\Logs`, and File Explorer opened that folder. No real folder: `the log is in …\Packages\IronMade.Switcher3Way_<id>\LocalCache\Roaming\Switcher3way\Logs`, and File Explorer opened that one. No error dialog in either.
  - A failure to open the folder is now logged with debug logging off.
  - Not verified by hand: the button in the Settings window itself (it calls the same function), and the path text shown there.
- [x] 7.3 Correct `CLAUDE.md`, which says `%APPDATA%\Switcher3way` is shared and not redirected to `LocalCache`. Verify: it states what 7.1 found.
  - `CLAUDE.md`: the "not redirected" sentence is replaced by a bullet stating both layouts and why it went unseen; the debug-log line points to it. The same wrong claim in `PackageInfo.cs` is corrected.

## 8. Ship

- [x] 8.1 `windows/whats-new.md` in its four languages, `CLAUDE.md`, and the user guides where they describe the exception list. Verify: the Store text is under 1,500 characters per language.
  - `windows/whats-new.md`: 930 (en), 1,012 (uk), 1,031 (ru), 1,031 (bg) characters. The Bulgarian has not been read by a Bulgarian speaker.
  - User guides (en, uk, ru): the vowel-less rule and its abbreviations, which the guides had never described, and the exception list holding for held words. The Bulgarian guide is not updated. The guides compile (`scripts/md2html.py`).
  - `CLAUDE.md`: test count, the two new diagnostics switches, the data-folder bullet, the 0.8.1 entry.
  - No change to the Store listing or `docs/privacy.html`: with the Store query dropped, "no network connections" is still true.
- [x] 8.2 Version 0.8.1 in `Package.appxmanifest` and the build script; read the identity back out of the built package. Verify: it reads 0.8.1.0.
  - `Package.appxmanifest` 0.8.1.0, csproj 0.8.1. `windows/dist/Switcher3way-0.8.1-x64-store.msix` and `…-sideload.msix`, both read back as `0.8.1.0` from the manifest inside the artifact (publisher `CN=AF9BB38F-…` and the self-signed one).
  - 352 core tests pass (the suite on 10 December; 359 as of 11 December). On the installed 0.8.1 sideload build: 8 scripted Notepad cases and 10 browser cases as wanted.
- [x] 8.3 `openspec validate windows-field-fixes-after-0-8-0 --strict`. Verify: it passes.
  - `Change 'windows-field-fixes-after-0-8-0' is valid`, after the `windows-platform-support` delta was rewritten to match what was built.
- [x] 8.4 Reply to the user: what was fixed, that `шт` no longer needs an exception, and a request to retest the multi-line field and the update check on his home machine.
  - Drafted in Ukrainian on 10 December and handed to the maintainer. **Sent, as the maintainer reported on 2026-12-11;** the date it went and whether the sent text matches the draft were not given. It asks for a retest of the web form on the home machine and for a debug log of the Roundcube selection with the browser named. The update check is described as it now is.
