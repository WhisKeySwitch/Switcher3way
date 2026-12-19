All of sections 1, 3 and 4 are done on the Windows machine. Section 2 can be done on any machine.

## 1. Measure before changing anything (gate)

- [ ] 1.1 Add the hold line (`hold: N ms, K key(s) queued`, debug logging) to `KeyboardMonitor.EndHold`. Nothing else changes. Build a sideload test package with its own Identity/Name and activator CLSID.
- [ ] 1.2 With scripted keys and a sentinel word first, type 20 wrong-layout words, each followed at once by a right-layout word, into: Notepad; a plain `<textarea>`; a `contenteditable` box; the heavy test page from 0.8.1 (rebuilds 200 elements per key), in Edge and Chrome; and by hand in Gmail compose. Record per target: the hold's median and 90th percentile, the longest, and how many rewrites logged `the reader caught up after`. Write the table here.
- [ ] 1.3 In the same runs, count rewrites whose reading after the second one was believed and wrong (a `MISMATCH` line with a repair, at read 3 or later). These are the repairs this change gives up. Write the count and the lines here.
- [ ] 1.4 **Gate.** If the 90th-percentile hold on the browser targets is under about 150 ms, stop: record that the review's "hangs" is not explained by this, keep 1.1, and close the change. If 1.3 is more than a rare case, stop and bring the numbers to the user before section 3.

## 2. The decision, in the core

- [ ] 2.1 Move the classification of a reading (`unchanged`, `passing`, `behind`, believed) from `TextRewriter.Verify` into `ReadBackJudge` as a pure function of the photograph, the reading, the wanted text and the caret counts. `Verify` calls it; behaviour unchanged.
- [ ] 2.2 Tests in `ReadBackJudgeTests`: each of the four classes from the 0.8.1 field readings (`f ajnj`, ` фото.`, the frozen header labels, a believed wrong landing), with and without a usable caret count.
- [ ] 2.3 `DOTNET_ROLL_FORWARD=LatestMajor dotnet test windows/tests/Switcher3way.Core.Tests`: full suite, total in the output. Record the count here.

## 3. Release the keys at the second reading

- [ ] 3.1 `TextRewriter.Result.Pending`, returned by `Verify` after reading 2 where it would go on waiting today, with the state the later readings need. A constant switches the split off (rollback).
- [ ] 3.2 Go through every use of `TextRewriter.Result` in `Engine.cs` (the notify mapping near line 167, the four `ArmedRewrite` callers near 526, 594, 649, 677, and the trigger path near 946) and make `Pending` behave as `Unverified` does. The trigger path must never receive it: it does not hold keys and keeps its wait.
- [ ] 3.3 The late reading: after `EndHold`, on the same worker, continue the loop to `VerifyBudgetMs`. Take `KeyboardMonitor`'s key number after the replay and stop when it changes (`rewrite: verification abandoned, the user typed on`). Stop also when `_work` has anything queued (a trigger tap, a click, an app switch), checked before every reading. Same log lines as today for caught up, unverified and half done.
- [ ] 3.4 A late, believed, wrong reading: `logAlways` the mismatch as not repaired, reset the phrase, drop the cancel cycle. No erase, no retype, no layout change.
- [ ] 3.5 Compile `Switcher3way.App`. The two lines of `Engine.cs` from #172 are also uncompiled; this is their first build too.

## 4. Measure after

- [ ] 4.1 Rerun 1.2 on the new build and write the second table beside the first. Wanted: the browser holds drop to the rewrite plus two readings; Notepad unchanged.
- [ ] 4.2 The 0.8.1 cases again on the heavy page and the rich-text box: correct conversions are still not undone (0 of 8 then), the replacement beside the original is still a repaired mismatch when it shows by the second reading.
- [ ] 4.3 Typing straight on at gaps of 0 to 300 ms after the space, in Notepad and on the heavy page: every line clean, the next word in the new layout.
- [ ] 4.4 With the split constant off, one run of 1.2 to confirm the old behaviour returns.
- [ ] 4.5 By hand: a paragraph in Gmail and in Teams.
- [ ] 4.6 The trigger tapped straight after a conversion on the heavy page, 10 times at 50 to 300 ms: each tap undoes the conversion, and the time from the tap to the undo starting is no longer than on 0.9.0.

## 5. Records

- [ ] 5.1 `CLAUDE.md`: the rewrite bullet in the Windows section (the reader can be behind) and a Current-state entry, with what was measured and what was not.
- [ ] 5.2 `windows/RELEASING.md` if the test procedure gains the heavy-page hold check.
