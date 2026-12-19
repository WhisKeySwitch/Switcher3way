**Closed at the gate on 19 December 2026 (task 1.4), by the maintainer's decision.** Section 1 was done and its hold line is kept. Sections 2 to 5 were not started and are not to be picked up from this list: the measurement did not show the cost they remove.

All of sections 1, 3 and 4 are done on the Windows machine. Section 2 can be done on any machine.

## 1. Measure before changing anything (gate)

- [x] 1.1 Add the hold line (`hold: N ms, K key(s) queued`, debug logging) to `KeyboardMonitor.EndHold`. Nothing else changes. Build a sideload test package with its own Identity/Name and activator CLSID.
  - The line is `hold: N ms, K key(s) queued`, with `, R ms to send them on` added when keys were replayed. N runs from the start of the hold to the moment the first held key is sent on; the replay is counted apart because it grows with what was typed (about 15 ms a key).
  - Test package `Switcher3way-0.9.0.11-x64-sideload.msix`, read back from the artifact as `IronMade.Switcher3Way.HoldTest` 0.9.0.11, Developer-signed, its own activator CLSID. Installed beside the Store 0.9.0.0, which was stopped for the runs. The line is in the log of every rewrite below.
- [x] 1.2 With scripted keys and a sentinel word first, type 20 wrong-layout words, each followed at once by a right-layout word, into: Notepad; a plain `<textarea>`; a `contenteditable` box; the heavy test page from 0.8.1 (rebuilds 200 elements per key), in Edge and Chrome; and by hand in Gmail compose. Record per target: the hold's median and 90th percentile, the longest, and how many rewrites logged `the reader caught up after`. Write the table here.
  - **Scripted part done 19 December 2026; Gmail by hand the same day, below.** Each pair: English layout forced, a Ukrainian word typed on it, a space, 150 ms, then `друже` and a space. Each field already held a 200-character paragraph with the caret at its end, so the caret count was saturated (`caret 76` to `84`) as on a real page; in an empty field the count is usable and the wait cannot engage at all.
  - **The 0.8.1 heavy page was not kept and was rebuilt from its description** (2,200 static elements, 200 rebuilt on every input event). It may be lighter than the original: that one logged catch-ups of 242 to 1,122 ms, this one none.

    | target | rewrites | result | hold median | 90th pct | longest | went past reading 2 | `caught up after` |
    |---|---|---|---|---|---|---|---|
    | Notepad | 20 | 20 Ok | 303 ms | 349 | 384 | 0 | 0 |
    | Edge, plain | 20 | 20 Ok | 319.5 | 374 | 389 | 0 | 0 |
    | Edge, rich text | 20 | 20 Ok | 320 | 363 | 378 | 0 | 0 |
    | Edge, heavy (200 per key) | 20 | 20 Ok | 489 | 593 | 725 | 0 | 0 |
    | Chrome, plain | 20 | 20 Ok | 320.5 | 354 | 384 | 0 | 0 |
    | Chrome, rich text | 20 | 20 Ok | 316.5 | 380 | 399 | 0 | 0 |
    | Chrome, heavy (200 per key) | 20 | 20 Ok | 447.5 | 491 | 524 | 0 | 0 |

  - **Gmail compose, typed by the maintainer, Chrome, 19 December 2026** (HoldTest 0.9.0.11; figures from the debug log, first rewrite 08:58, last 09:03). 12 automatic rewrites, 11 in the compose body (`class='Am aiL Al editable …'`, caret 78 to 82, so saturated), 12 `Ok`. Hold median 318.5 ms, 90th percentile 369, longest 432. 10 were settled by the first reading and 2 by the second; none went past reading 2 and none logged `caught up after`. Keys were queued in 3 of the 12 (1, 1 and 2 keys), so in most of them the typist had paused anyway. No word was left because the user had typed on. Fewer than the 20 the scripted targets had.
  - Medians are the mean of the two middle values. The first version of this table gave the lower middle value; the merge verifier recomputed them from the log on 19 December 2026 and they are corrected here. The 90th percentiles are nearest-rank and were right.
  - All 140 field lines read `<word> друже`. **The wait this change removes did not run once.** The heavy page is slower because each read-back call takes longer there (the first reading arrived 250 to 600 ms after the erase), not because the app waited.
  - The log for the day holds 8 more rewrites than the 199 counted in this section: two pilots of the rig at 08:26 to 08:27, two pairs each on two targets, run before the first table run. All 8 were `Ok` and none went past reading 2. The first pilot ran in empty fields, where the caret count was usable (`caret 15`); that is what showed the fields had to be prefilled. Longest hold among them 840 ms, on the heavy page in Edge.
  - Two heavier pages were added to find where the wait starts: "mid" (6,000 static, 600 rebuilt per key) and "max" (10,000 and 1,500). 10 pairs each.
    - **With the 150 ms pause, the first word was mostly not converted at all** on these pages: the decision arrived after the next word had begun (`the user typed on before the rewrite could start`). Edge mid: 9 of 10 first words left as typed; Chrome max: 0 rewrites in 10 pairs. Chrome mid at this pause did convert: 10 rewrites, 9 Ok and 1 Unverified, hold median 648 ms, 90th 872, longest 2,245; 4 went past reading 2 and 3 caught up (283, 438, 472 ms); 8 of its 10 field lines came out as wanted. That is a separate cost from the hold and this change does not touch it.
    - With a 600 ms pause, mid page, 10 rewrites per browser: Edge 9 Ok and 1 Unverified, hold median 676.5 ms, 90th 694, longest 1,933; 3 went past reading 2 (`caught up after` 368, 375, 399 ms). Chrome 9 Ok and 1 Unverified, median 656, 90th 741, longest 1,906; 7 past reading 2, 6 caught up (288, 290, 295, 308, 338, 410 ms). The second reading on this page lands about 230 to 250 ms after the erase, so the wait added roughly 50 to 200 ms to a hold of about 600.
    - The two holds near 1.9 s were the first rewrite after each browser started: readings 1 and 2 showed the photograph unchanged, and the third single read-back call took 1.5 s to return (`unverified … before and after`). That one would move out of the hold under this change.
    - Max page, 600 ms pause, Edge: 0 rewrites in 10 (typed on before the rewrite could start). With the 150 ms pause it had 8 rewrites of the second word, 5 of them `caught up after` 1,752 to 1,992 ms with holds of 2.4 to 2.6 s: each read-back call there takes several hundred milliseconds, so the 1.2 s budget is overrun by the calls themselves.
- [x] 1.3 In the same runs, count rewrites whose reading after the second one was believed and wrong (a `MISMATCH` line with a repair, at read 3 or later). These are the repairs this change gives up. Write the count and the lines here.
  - Scripted runs: **0 of 187 rewrites** (140 in the table, 47 on the heavier pages). No `MISMATCH` line at any reading. Gmail by hand: 0 of 12.
- [x] 1.4 **Gate.** If the 90th-percentile hold on the browser targets is under about 150 ms, stop: record that the review's "hangs" is not explained by this, keep 1.1, and close the change. If 1.3 is more than a rare case, stop and bring the numbers to the user before section 3.
  - **Closed here, on the maintainer's decision, 19 December 2026. The review's "hangs" is not explained by the wait; the hold line from 1.1 is kept.** By its letter the gate passes: the 90th percentile is 354 to 593 ms on the browser targets and 1.3 is 0. But the threshold does not separate anything: Notepad, where nothing is waited for, reads 349 ms. The hold is the rewrite and its first two readings, which this change keeps. What the change would remove was 0 ms on the seven targets the task names and in Gmail, about 50 to 200 ms in half the rewrites on a page three times heavier, and 1.5 s once per browser start. A hold of up to 1.2 s from the wait, as the proposal supposes, was not seen on any page where the first word converts.

## 2. The decision, in the core (not done: closed at the gate)

- [ ] 2.1 Move the classification of a reading (`unchanged`, `passing`, `behind`, believed) from `TextRewriter.Verify` into `ReadBackJudge` as a pure function of the photograph, the reading, the wanted text and the caret counts. `Verify` calls it; behaviour unchanged.
- [ ] 2.2 Tests in `ReadBackJudgeTests`: each of the four classes from the 0.8.1 field readings (`f ajnj`, ` фото.`, the frozen header labels, a believed wrong landing), with and without a usable caret count.
- [ ] 2.3 `DOTNET_ROLL_FORWARD=LatestMajor dotnet test windows/tests/Switcher3way.Core.Tests`: full suite, total in the output. Record the count here.

## 3. Release the keys at the second reading (not done: closed at the gate)

- [ ] 3.1 `TextRewriter.Result.Pending`, returned by `Verify` after reading 2 where it would go on waiting today, with the state the later readings need. A constant switches the split off (rollback).
- [ ] 3.2 Go through every use of `TextRewriter.Result` in `Engine.cs` (the notify mapping near line 167, the four `ArmedRewrite` callers near 526, 594, 649, 677, and the trigger path near 946) and make `Pending` behave as `Unverified` does. The trigger path must never receive it: it does not hold keys and keeps its wait.
- [ ] 3.3 The late reading: after `EndHold`, on the same worker, continue the loop to `VerifyBudgetMs`. Take `KeyboardMonitor`'s key number after the replay and stop when it changes (`rewrite: verification abandoned, the user typed on`). Stop also when `_work` has anything queued (a trigger tap, a click, an app switch), checked before every reading. Same log lines as today for caught up, unverified and half done.
- [ ] 3.4 A late, believed, wrong reading: `logAlways` the mismatch as not repaired, reset the phrase, drop the cancel cycle. No erase, no retype, no layout change.
- [ ] 3.5 Compile `Switcher3way.App`. The two lines of `Engine.cs` from #172 are also uncompiled; this is their first build too.

## 4. Measure after (not done: closed at the gate)

- [ ] 4.1 Rerun 1.2 on the new build and write the second table beside the first. Wanted: the browser holds drop to the rewrite plus two readings; Notepad unchanged.
- [ ] 4.2 The 0.8.1 cases again on the heavy page and the rich-text box: correct conversions are still not undone (0 of 8 then), the replacement beside the original is still a repaired mismatch when it shows by the second reading.
- [ ] 4.3 Typing straight on at gaps of 0 to 300 ms after the space, in Notepad and on the heavy page: every line clean, the next word in the new layout.
- [ ] 4.4 With the split constant off, one run of 1.2 to confirm the old behaviour returns.
- [ ] 4.5 By hand: a paragraph in Gmail and in Teams.
- [ ] 4.6 The trigger tapped straight after a conversion on the heavy page, 10 times at 50 to 300 ms: each tap undoes the conversion, and the time from the tap to the undo starting is no longer than on 0.9.0.

## 5. Records (not done as written; CLAUDE.md has an entry for the measurement)

- [ ] 5.1 `CLAUDE.md`: the rewrite bullet in the Windows section (the reader can be behind) and a Current-state entry, with what was measured and what was not.
- [ ] 5.2 `windows/RELEASING.md` if the test procedure gains the heavy-page hold check.
