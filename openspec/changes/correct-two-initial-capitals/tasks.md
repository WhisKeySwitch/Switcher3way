# Tasks

Depends on the branch `fix-double-capital` (the gate and the repair during a conversion) being merged first.

## 1. Measure before building

- [ ] 1.1 Write `scripts/two-capital-sweep.py`: lists every entry of the bundled Hunspell dictionaries that starts with two capitals followed by lowercase, by length. Verify: it reproduces the 27 entries (6 of five letters or more) recorded in the design, and the output is saved here.
- [ ] 1.2 Count words of the two-capital shape in the field logs on hand (the December 2026 Windows log; the two Mac logs carry no text, so count from the Windows one only and say so). Verify: the count per day and per 1,000 decisions is recorded here.
- [ ] 1.3 Check what Hunspell answers for `ВІтаю`, `ПРивет`, `THanks`, `вконтакте`, `hbase`, as the macOS service was checked. Verify: the answers are recorded here beside the macOS ones.

## 2. The rule in the cores

- [ ] 2.1 Add `TwoCapitalWords.swift` (generated table and its generator) and the generated `TwoCapitalWords.cs`. Verify: a test re-runs the sweep and fails on a dictionary entry missing from the table.
- [ ] 2.2 Add `capitalCorrection(for:outcome:capsLock:)` to both cores. Verify: unit tests for every scenario under "Correct two initial capitals" and "Leave deliberate capitals alone" pass in both suites.
- [ ] 2.3 Lift the layout-only refusal in `repairingShiftSlip` when the setting is on (the apps pass it in), and keep a repair through `PhraseTracker`'s re-rendering. Verify: tests for `ЗНову` and for a phrase correction after a repair pass in both suites, and the existing phrase tests are unchanged.
- [ ] 2.4 Run the design's measurement: every dictionary entry written with two capitals, every legitimate two-capital entry, the prose and typo corpora, and a sample of code. Verify: zero false corrections, every would-be correction on the code sample read and listed here; the existing corpus numbers (recall, mangled paragraphs, typo precision) are unchanged row for row.

## 3. macOS app

- [ ] 3.1 `SettingsManager`: `fixTwoCapitals`, default off. Auto-fix tab: the switch, disabled when auto-fix is off. `Localization.swift`: the label in all 16 languages. Verify: the switch persists across a restart and reads correctly in uk and ru.
- [ ] 3.2 `AppDelegate.handleAutoConvert`: on a `validInCurrent` keep, ask the core and rewrite without a layout switch; chip; one-step undo cycle; session "do not correct" set; learn-from-undo offer. Verify: in TextEdit, `ВІтаю ` becomes `Вітаю `, the trigger restores it, and typing it again leaves it alone.
- [ ] 3.3 Logging without text (`caps: corrected` / `caps: kept — reason`). Verify: both lines appear in the debug log and contain no typed characters.
- [ ] 3.4 Run `scripts/type-during-rewrite.swift` adapted to a two-capital word. Verify: no damaged line at any gap.

## 4. Windows app

- [ ] 4.1 Settings: `FixTwoCapitals` in `settings.json`, the switch in the settings UI and its resources. Verify: it persists and an existing `settings.json` without the key reads as off.
- [ ] 4.2 `Engine`: on a `ValidInCurrent` keep, ask the core and rewrite through `ArmedRewrite` with no layout switch; chip; undo; logging with reasons; not counted by `StoreReview`. Verify: in Notepad on a packaged build, `ВІтаю ` becomes `Вітаю ` with `: Ok`, the trigger restores it, and `ConversionCount` does not change.
- [ ] 4.3 Test where the application corrects capitals itself: Word, Outlook (new and classic), and a browser rich-text box (Gmail). Verify: the final text is `Вітаю ` in each, the results and log lines are recorded here, and if the read-back puts the typed text back the correction is skipped in that case and the test repeated.
- [ ] 4.4 Viber and Telegram desktop, the applications in the report. Verify: `ВІтаю!` is corrected in both, recorded here.

## 5. Ship

- [ ] 5.1 User guides (en/uk/ru): the new switch and what it does and does not correct. `whats-new.md` and the macOS release notes in en/uk/ru. `CLAUDE.md`.
- [ ] 5.2 `openspec validate correct-two-initial-capitals --strict`. Verify: it passes.
- [ ] 5.3 A day of normal typing with debug logging on, on each platform. Verify: the number of `caps:` corrections and undos is recorded here, with no rewrite failures.
