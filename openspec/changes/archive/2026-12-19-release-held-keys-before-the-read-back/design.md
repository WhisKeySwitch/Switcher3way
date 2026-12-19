## Context

`Engine` runs each automatic rewrite inside a hold: `ArmedRewrite` calls `KeyboardMonitor.TryBeginHold`, `TextRewriter.Rewrite` erases, types and verifies, and the `WordCompleted` handler calls `EndHold` in a `finally` after the layout has been switched. The hold has a 4 s cap.

`TextRewriter.Verify` reads the text back in a loop. Reading 1 is immediate, reading 2 follows 60 ms later, and from then on it reads every 100 ms for as long as the reading is one of three kinds that mean "the reader has not caught up" (`unchanged`, `passing`, `behind`), up to `VerifyBudgetMs` = 1200. That waiting happens only where the caret's position cannot be counted (`!countUsable`), which is every real web page.

What each outcome of the waiting does today:

| Reading when the wait ends | Result | Repair |
|---|---|---|
| the wanted text | `Ok` | none |
| still `passing` at 1.2 s | `Mismatch` | none (0.8.1 removed it) |
| still `unchanged` | `Unverified` | none |
| still `behind` | `Unverified` | none |
| a believed reading that is wrong | `Mismatch` | `Repair` or `EraseTyped` |

`Engine` treats `Ok` and `Unverified` alike: applied, layout switched, chip shown, cancel cycle seeded. So in four of the five rows the 1.2 s bought a log line and nothing the user can see, and the typist paid for it in held keys.

## Goals / Non-Goals

**Goals:**
- A typist in a browser is not held for longer than the rewrite itself plus two readings.
- No repair ever runs over text the user typed after the rewrite.
- The log still says what the reader showed and when it caught up.
- The numbers that justify the change, and the one behaviour it removes, are measured on Windows before and after.

**Non-Goals:**
- Changing what is judged a mismatch where the caret can be counted. That path does not wait and is untouched.
- The manual trigger. It does not hold keys; its verification keeps its wait.
- The gibberish rescue and anything else in the decision core.
- The Mac app.

## Decisions

**1. Split the verification at the second reading.**
`Verify` returns after reading 2 in every case. Where it returns `Ok`, `Unverified` or a repaired `Mismatch` today, nothing changes. Where it would go on waiting, it returns a new result, `Pending`, carrying what the later readings need (the photograph, the wanted text, the prefix). `Engine` treats `Pending` as applied, exactly as it treats `Unverified`, and the hold ends on the ordinary path.

Alternative, a shorter budget (say 300 ms): still holds the typist for 300 ms on every conversion on a heavy page, and loses the readings between 300 and 500 ms that the 0.8.1 measurement says are the common case. Rejected.

Alternative, end the hold before any reading: the two readings are where today's real repairs are decided (the replacement landing beside the original). A repair needs the hold. Rejected.

**2. The late reading observes and does not act.**
After the hold ends, a worker continues the same loop to the same budget and writes the same log lines. It makes no repair in any row of the table. The last row therefore changes: a late, believed, wrong reading is logged with `logAlways` as a mismatch that was not repaired, the phrase is reset, and the cancel cycle is dropped so the trigger cannot "undo" text that is not there. The layout is left where it is.

Why not repair: `Repair` erases the last `typed` characters before the caret. After the release those may be the user's next word.

**3. The late reading stops at the first key, or at the first queued job.**
`KeyboardMonitor` already numbers keys (`_keySeq`). The worker takes the number after the held keys have been replayed and stops when it changes, logging that the verification was abandoned. If keys were queued during the hold, the number has already moved by the time the worker starts and it does not read at all.

This means a fast typist on a slow page gets no verdict. That is accurate: there is none to be had. Extending the comparison to "wanted text followed by whatever was typed since" was considered and left out: it needs the replayed keys rendered in the new layout and it would still be judged by a reader known to be behind.

**4. The decision is a pure function in the core.**
`ReadBackJudge` gains the classification that `Verify` computes inline today (`unchanged`, `passing`, `behind`, believed), given the photograph, the reading and the counts. `Verify` and the late worker both call it. This is the only part that can be tested off Windows, and it is the part whose mistake would be silent.

**5. Measure the hold itself.**
`EndHold` logs `hold: N ms, K key(s) queued` under debug logging. The 4 s cap already logs with `logAlways`.

## Risks / Trade-offs

- [A wrong landing that only shows late is no longer put back] → Task 1.3 counts these on the heavy test page and in Gmail before anything is changed. If they are common, stop and bring the number to the user; the 0.8.1 run recorded 0 real failures of this kind in 8 rewrites, which is too few to rely on.
- [The late worker reads another process while the user types] → It runs on the rewrite's worker thread, never the UI thread, and every read is the existing bounded `ReadBack`. It ends at the first key or at 1.2 s.
- [The next word's rewrite starts while the late worker is reading] → Both run on `Engine`'s one work queue (`_work`, a single consumer), so they cannot overlap. The cost is the other way round: a job queued behind the late reading waits for it.
- [The trigger, a click or an app switch waits behind the late reading] → The trigger is a modifier and does not move the key number, and it is the one-tap undo of the conversion just made. So the late reading also stops the moment anything is waiting in the work queue, and it checks between readings and before each one. Worst case a queued job waits for one bounded `ReadBack`. Task 4.6 measures the trigger straight after a conversion.
- [The hypothesis is wrong and the review's "hangs" is something else] → Section 1 is a gate. If the measured hold on real pages is under about 150 ms at the 90th percentile, close the change and say so; the measurement line from task 1.1 is still worth keeping.
- [A `Pending` result reaches code that expects the old six values] → Every `switch` and `is` over `TextRewriter.Result` is listed in the tasks; the notify mapping at `Engine.cs:167` must not show a toast for it.

## Migration Plan

Ships in the next Windows build after 0.9.0. No stored state. Rollback is one constant: with the split disabled `Verify` waits inside the hold as it does now.

## Open Questions

- After a late mismatch, should the layout be put back? Today a mismatch that is found inside the hold never switches it. Left as "no" here because the user has typed in the new layout by then; ask the user if task 1.3 finds any.
- Whether to tell the reviewer anything before this is measured.
