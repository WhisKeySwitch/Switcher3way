# Tasks

## 1. Measure before changing behaviour

- [x] 1.1 Log how long a word's decision takes, split into the password check and the dictionary evaluation, under debug logging, on both ports (`auto: decided in N ms (password M ms)`). No behaviour change. Verify: the line appears for every automatic decision in a test build of each port. **Written 22 December 2026. Seen on the Mac, and on Windows on 23 December (below). Every automatic decision has the line on both ports: on the Mac on 23 December, 359 `auto: fired`, 359 `secure: password=` and 359 `auto: decided in` lines.** Mac: `auto: decided in N ms (queued Q, password P, dictionary D)`, timed from `KeyboardMonitor.wordBoundaryAt` (set when the boundary fires) in `AppDelegate.logDecisionTiming`; `swift build` succeeds. Windows: `auto: decided in N ms (queued Q, describe S, password P, dictionary D)` in `Engine.LogDecisionTiming`, timed from the hook's `Stopwatch` timestamp. `describe` is the debug-only `SecureField.Describe()`, which a release build does not pay, so subtract it. Engine.cs was compiled on 23 December (below). On the Mac, text forwarded over remote desktop takes its own path and logs no timing.
  - **Mac, test build `1.7.12-enter-timing-1`, 22 December 2026, 17:34 to 17:37 UTC:** 11 `auto: fired`, 11 `auto: decided in` lines. Words typed by the user to try the line, not a day of ordinary use, so these are not the 1.3 figures. Queued 0.1 ms every time.

    | words | n | total ms | password ms | dictionary ms |
    | --- | --- | --- | --- | --- |
    | left alone (keep) | 7 | 17.0 to 37.5 | 10.7 to 25.2 | 2.7 to 22.8 |
    | converted (`привіт`, `перевірка`, `journey`, and one of five keys) | 4 | 14.3 to 129.6 | 0.9 to 42.4 | 2.6 to 105.7 |

    Corrected 23 December (merge check of #181): the first version put the 14.3 ms decision at 17:35:06 among the keeps (8 and 3); it was followed by `auto: convert 5 keys`.

  - The password check is 10 to 42 ms here. The 90 ms in `design.md` was the whole decision window measured for `hold-keys-during-rewrite`, not the check alone, so decision 2 saves less than the design assumed. The dictionary is the slow part of a conversion.
  - **Mac, same build, 23 December 2026, 05:39 to 05:54 UTC: 154 `auto: decided in` lines.** All typed in one session to feed the tap-cost runs of 1.2, not a day of ordinary use, so these are still not the 1.3 figures. Queued at most 1.2 ms. All lines together: total median 16.1 ms, 90th percentile 83.8.

    | outcome | n | total ms, median / p90 / max | password ms, median / p90 | dictionary ms, median / p90 |
    | --- | --- | --- | --- | --- |
    | left alone (keep) | 125 | 15.2 / 29.1 / 76.4 | 12.2 / 17.5 | 2.8 / 9.0 (max 70.9) |
    | held for the next word | 7 | 11.3 / 18.8 / 18.8 | 9.0 / 16.0 | 2.3 / 3.5 |
    | layout switched only | 1 | 19.4 | 5.9 | 13.4 |
    | converted | 18 | 110.7 / 147.3 / 186.2 | 13.6 / 19.8 | 97.7 / 130.5 |
    | ambiguous, converted on the preference | 3 | 89.3 / 95.0 / 95.0 | 5.1 / 6.8 | 82.1 / 92.5 |

  - Read against 1.3 on this sample alone: an Enter after a word left alone would wait 29.1 ms at the 90th percentile for the whole decision (76.4 at worst), and 9.0 ms with decision 2. Both are under 100 ms, so on these figures decision 2 would be dropped. The gate still needs a day of ordinary use, and the Windows lines.
  - **Windows, 23 December 2026: compiled and run.** `Engine.cs` builds with the timing code (first compile). Test package `Switcher3way-0.9.0.21-x64-sideload.msix`, read back from the artifact as `IronMade.Switcher3Way.TimingTest` 0.9.0.21, Developer-signed, own activator CLSID, run beside the stopped Store 0.9.0.0. The line is `auto: decided in N ms (queued Q, describe S, password P, dictionary D)`.
  - **Scripted keys, 13:56:54 to 14:10 local, 329 decisions; not ordinary use, so not the 1.3 figures.** The rig from `release-held-keys-before-the-read-back`: a Ukrainian word typed on the English layout, then `друже`, 20 pairs per target (10 on the "mid" pages), each field already holding a 200-character paragraph. Every decision that reached the password check has the line: `secure:` lines and `decided in` lines are equal on all nine targets (41 or 21 each). The whole log holds nine more `secure:` lines that day, 13:56:03 to 13:56:25 in a Chrome window, with no timing line: that is the Store 0.9.0 build, before it was stopped for the test build. A word in a password field or a denied app returns before the line is written, by the code; neither was typed. Below, **net is the total with `describe` subtracted**, which is what a build with debug logging off would pay. Median / 90th percentile / longest, ms.

    | target | n | net | password | dictionary | describe (debug only) |
    | --- | --- | --- | --- | --- | --- |
    | Notepad | 41 | 6.9 / 12.5 / 18.6 | 5.2 / 10.1 / 12.5 | 0.8 / 2.0 / 11.4 | 14.0 / 16.6 / 63.3 |
    | Edge and Chrome, plain and rich text | 164 | 7.9 / 10.0 / 21.0 | 7.1 / 9.2 / 20.6 | 0.3 / 1.4 / 3.4 | 14.4 / 17.4 / 38.6 |
    | Edge, heavy page (200 rebuilt per key) | 41 | 11.6 / 44.9 / 50.5 | 10.3 / 43.0 / 47.4 | 0.9 / 4.1 / 6.0 | 15.9 / 68.3 / 113.1 |
    | Chrome, heavy page | 41 | 12.7 / 35.2 / 42.6 | 10.8 / 34.2 / 42.1 | 0.9 / 2.2 / 3.1 | 12.9 / 15.6 / 74.0 |
    | Edge, mid page (600 rebuilt per key) | 21 | 21.6 / 110.3 / 121.4 | 17.9 / 107.6 / 119.4 | 1.9 / 4.0 / 4.5 | 105.7 / 166.7 / 409.0 |
    | Chrome, mid page | 21 | 83.1 / 104.7 / 121.8 | 79.5 / 101.9 / 118.7 | 2.5 / 3.4 / 5.3 | 78.7 / 104.0 / 288.8 |
    | all | 329 | 8.9 / 40.0 / 121.8 | 7.9 / 36.1 / 119.4 | 0.7 / 2.8 / 11.4 | 14.6 / 68.3 / 409.0 |

  - Queued is 0.5 ms or less in all but five decisions (0.8, 3.0, 15.8, 17.2, 17.5). A converted word and a kept word cost about the same here (net 9.45 against 8.1 at the median, 160 and 169 decisions). The mid pages were typed with a 600 ms pause after the space, the others with 150 ms.
  - **The two ports are slow in opposite places.** On the Mac the dictionary is the slow part of a conversion (97.7 ms at the median) and the password check is 12 to 14. On Windows the dictionary is about 1 ms and the password check is nearly the whole decision: 5 to 7 ms at the median in Notepad and on light pages; about 10 at the median and 34 to 43 at the 90th percentile on the heavy page; 18 and 80 at the median and 102 to 108 at the 90th on a page three times heavier. So without decision 2 what an Enter would wait for on Windows is the password check. Decision 2 releases the Enter after the dictionary and runs the password check afterwards, so on Windows it removes nearly all of the wait (corrected 23 December: this sentence first said decision 2 saves almost nothing on Windows, which has it backwards; see 1.3).
  - **`describe` is larger than the decision it describes**, and it runs before the hold can begin: about 14 ms on light targets and 79 and 106 ms at the median on the mid pages, up to 409. `release-held-keys-before-the-read-back` recorded on 19 December that on a heavy page "the decision arrives after the next word has begun" (9 of 10 words left as typed at a 150 ms pause). That was measured with debug logging on. With `describe` subtracted the mid-page decision is 22 and 83 ms at the median and 105 to 110 at the 90th percentile, under the 150 ms pause, so most of that finding may be the cost of the log line, not of the app. Not checked with debug logging off, where there is no timing line to read.
  - **The maintainer's own typing, same build, 23 December 2026, 14:18 to 15:16 local: 51 decisions, every one with the line (51 `secure:` lines), all in one Qt application** (window class `Qt6120QWindowIcon`; no browser, no Notepad). Net 7.7 / 11.5 / 16.2 ms (median / 90th percentile / longest), password 6.9 / 10.4 / 15.7, dictionary 0.2 / 0.8 / 9.7, `describe` 13.3 / 21.0 / 26.0, queued 0.1 or less in all 51. 46 kept, 4 converted (three words and one phrase correction, all `Ok`), and **one word ended with Enter that would have been converted and was not** ("the word ends with Enter, whose boundary character cannot be re-typed"): its decision took 10.2 ms net (password 9.2, dictionary 0.8; 31.4 with `describe`). The four holds ran 214, 221, 251 and 637 ms with 0 keys queued. It agrees with the scripted light targets. One Enter word is one reading, not a distribution.
  - Not done on Windows: a browser by hand, and more than one word ended with Enter.
- [x] 1.2 Mac: measure the cost to each keystroke of `KeyHold`'s active tap enabled in an "Enter only" mode while a word is typed (timestamp at the tap against timestamp at the main tap, 200 keys in TextEdit). Verify: the median and 90th percentile are written here. **Script written 22 December 2026: `scripts/enter-tap-cost.swift`; run three times on 22 and 23 December, the third run counts (below).** It differs from the wording above: rather than comparing the two taps' timestamps for the same key, it switches the head tap off and on in alternating blocks of 25 real key presses and compares, per phase, how long each key takes from its own timestamp to the tail tap. The difference between the phases is the tap's cost, and both phases see the same typing. It also times the head callback and the enable/disable call. Checked from this terminal: both taps are created, Ctrl-C prints the summary. Run: `swift scripts/enter-tap-cost.swift`, then type 400 key presses anywhere.
  - **First run, 22 to 23 December 2026, typed by the user: the latencies are void.** 200 presses per phase were counted, but the script compared an event's timestamp (in `mach_absolute_time` ticks, 125/3 ns each on this Mac) with nanoseconds, so every latency read about 236,000,000 ms and the on - off difference was elapsed time. Fixed to compare in ticks; the warning now also fires on latencies over a second. Two figures from that run do not depend on the timestamp and stand: the Enter check inside the head callback, median 0.003 ms, max 0.012 (n=200); enabling or disabling the tap, median 0.053 ms, max 0.103 (n=15). They are the tap's own work, not the cost of passing every key through an active tap, which is what the gate needs. 4 Enter presses were recognised.
  - **Second run, 23 December 2026, typed by the user, ticks compared: 81 of 400 latencies were negative** (none over a second), so the figures (on - off median 0.565 ms, 90th percentile 0.402) were not trusted. The script then kept negative latencies apart, reported them per phase, and left them out of the figures; they still count toward a phase, so the typing is shared out as before.
  - **Third run, 23 December 2026, typed by the user, development Mac with test build `1.7.12-enter-timing-1` running: the tap adds 0.310 ms per key at the median and 0.341 ms at the 90th percentile, against a gate of 5 ms.** 200 presses per phase.

    | head tap | presses kept | median ms | p90 | p99 | max |
    | --- | --- | --- | --- | --- | --- |
    | off | 168 | 2.329 | 2.656 | 9.405 | 20.268 |
    | on | 160 | 2.639 | 2.997 | 6.238 | 75.418 |
    | on - off | | 0.310 | 0.341 | | |

  - **The negatives are timestamps in nanoseconds, not jitter.** All 72 (32 off, 40 on) lie between -9,871,872,526 and -9,879,382,171 ms, which is what a nanosecond timestamp read as `mach_absolute_time` ticks gives on this Mac (×125/3, minus the arrival time). So about one key event in five carries its timestamp in nanoseconds and the rest in ticks; which input path does that was not traced. Such a timestamp always reads hugely negative, never as a small positive delay, so leaving the negatives out removes every one of them and the 328 kept are clean. The one 75 ms value with the tap on is a single outlier; the tap-on 99th percentile is below the tap-off one.
  - The tap's own work, again: the Enter check median 0.004 ms, max 0.030 (n=201); enabling or disabling it median 0.071 ms, max 0.140 (n=15). 2 Enter presses recognised. One machine, about 400 presses typed to test, not a day's use; the gate in 1.3 asks only for this measurement.
- [x] 1.3 **Gate.** From a day of 1.1's lines on each port: the time an Enter would wait when the word is left alone, with decision 2 of `design.md` (dictionary only) and without it (whole decision). If the dictionary-only 90th percentile is over 100 ms on either port, or 1.2 adds more than 5 ms per key at the 90th percentile, stop and bring the numbers to the user. If the whole decision is already under 100 ms, drop decision 2 and record that here.
  - **Decided 23 December 2026, on less than a day: passed on both ports; decision 2 dropped on the Mac, kept on Windows.** The maintainer does not type a day's worth of words, so the sample is what 1.1 gathered: on the Mac 204 decisions of ordinary use (08:36 to 11:38 UTC, 199 of them keeps); on Windows 51 of the maintainer's own (one Qt application) and the 329 scripted ones across Notepad, Edge and Chrome. The 05:40 Mac batch typed for 1.2 is left out. 90th percentile, ms, for a word left alone where the port logs it per outcome, otherwise all decisions:

    | | Mac | Windows |
    | --- | --- | --- |
    | with decision 2: dictionary only | 11.1 | 0.8 own typing; 4.1 at most on any scripted target |
    | without it: whole decision (Windows net of `describe`) | 15.2 (86.3 longest) | 11.5 own typing; 12.5 Notepad, 10.0 light pages, 35 to 45 heavy pages, 105 to 110 mid pages |
    | 1.2, the tap per key | 0.34 | no tap on Windows |

  - Neither stop condition is met: dictionary only is far under 100 ms on both ports, and the tap adds 0.34 ms against 5.
  - **Mac: decision 2 is dropped.** The whole decision is under 100 ms, so the Enter waits for it as a space does and the password check keeps its place before the dictionary. Task 3.4 does not apply.
  - **Windows: decision 2 is kept.** The whole decision is the password check, and on the mid pages its 90th percentile is over 100 ms; with decision 2 the Enter waits only for the dictionary. Task 2.4 applies.
  - Not covered: Windows typing in a browser by hand; on the Mac, conversions in ordinary use (2 of them; the 18 in the 1.2 batch took 90 to 186 ms, but a conversion waits for the rewrite anyway and is not what this gate measures).

## 2. Windows

- [ ] 2.1 `KeyboardMonitor`: when Enter (VK_RETURN, main and numpad) arrives with a word buffered and focus unchanged, swallow it, record the Shift state, start the hold, and report the word with a flag saying its Enter is held. An Enter with an empty buffer passes through as today. Constant `HoldsEnterAfterAWord`; off restores today's path exactly.
- [ ] 2.2 One release function for the held Enter, idempotent: replays the Enter first with its recorded Shift state, then the queued keys. Called on keep, after a rewrite and layout switch, on failure (`finally`), on focus change or click, and by a 1.5 s cap (`logAlways`).
- [ ] 2.3 `Engine`: replace the `hardBoundary` refusal for an Enter-held word with the ordinary decision; rewrite without a boundary character; after it clear both buffers, end the phrase, seed no cancel cycle, show the chip without the trigger hint. A Tab, and an Enter that was not held, keep today's refusal.
- [ ] 2.4 If 1.3 kept decision 2: evaluate before the password check for an Enter-held word; on keep, release, then run the check and log as today.
- [ ] 2.5 `ReadBackJudge` or `TextRewriter`: the expected text for a rewrite with no boundary. Unit tests in Core for the expectation.
- [ ] 2.6 `DOTNET_ROLL_FORWARD=LatestMajor dotnet test windows/tests/Switcher3way.Core.Tests`: full suite, total in the output. Record the count here.
- [ ] 2.7 Build the App on Windows. Record that it compiled.

## 3. macOS

- [x] 3.1 `KeyHold`: an "Enter only" mode that swallows keyDown of Return and keypad Enter (with their keyUp) and passes everything else at once; enabled from a word's first key to its end. Constant `holdsEnterAfterAWord`. **Written 23 December 2026: `KeyHold.setEnterWatch`, `enterKeyCodes` (36, 76), `holdsEnterAfterAWord`.** Enter or Shift+Enter, not repeating; Command, Control and Option chords pass. The watch is on while `currentWordLength > 0` with Auto-fix on, the app not paused, and not in remote-desktop mode (`KeyboardMonitor.syncEnterWatch`). The swallowed Enter starts a hold with itself at its head (`HeldKeys.holdEnter`), so its keyUp and everything typed after it are queued behind it. Built; not yet run in the app (4.2).
- [x] 3.2 `KeyboardMonitor`: Enter with a word buffered fires the word boundary with a held-Enter flag instead of `fullReset()`; the reset follows the release. **Written 23 December 2026: `KeyboardMonitor.enterWasHeld`.** The hold tap tells the main thread how many key presses it let through since the watch began; the boundary waits (2 ms steps, 50 ms at most) until the main tap has seen them, so the word is complete, and otherwise delivers the Enter as typed. The reset follows when the replayed Enter reaches the main tap, as any Enter's does. Built; not yet run in the app.
- [x] 3.3 `AppDelegate` / `TextConverter`: the auto path for an Enter-held word, a rewrite with `boundaryCount` 0, then layout switch, then the Enter replayed with its recorded flags (`kSwitcher3wReplayMarker`). No cycle seeded; chip without the trigger hint. One release function with the same paths and cap as 2.2. **Written 23 December 2026.** `handleAutoConvert` takes the held Enter first and releases it in a `defer`, so every path out releases it (keep, held, bail, failure). A rewrite begun inside it joins the hold, so the Enter goes after the rewrite and the layout switch. Before a rewrite, `claimHeldEnter` (`HeldKeys.claimEnter`): if the 1.5 s limit has already delivered the Enter, the word is left as typed, because erasing its length would erase the line break. A click releases the Enter at once; a focus change is the existing `focus-changed` bail. No cycle seeded; `lastAutoConverted` cleared; the chip takes `undoable: false` and leaves the trigger hint off. A trigger press during the hold is queued behind the Enter. Built; not yet run in the app.
- [ ] 3.4 If 1.3 kept decision 2: the same reordering as 2.4. **Not applicable: 1.3 dropped decision 2 on the Mac.** Left unticked; nothing to build.
- [x] 3.5 Core tests for any rule that moves into `Switcher3wCore` (the release decision, the held-Enter state). **`HeldKeys` in the core gains the held Enter (`holdEnter`, `claimEnter`, `releaseEnter`, `expireEnter`; `next` pauses while it is held). `HeldEnterTests`, 7 cases:** the Enter first then the keys behind it; after a claimed rewrite, not inside it; the limit releases an undecided Enter and then forbids the rewrite; the limit does not cut into a claimed rewrite; an old limit leaves a later Enter alone; an Enter during a rewrite is an ordinary held key; releasing twice delivers once.
- [x] 3.6 `swift test`: full suite, total in the output. Record the count here. **23 December 2026: `Test Suite 'All tests' passed`, `Executed 225 tests, with 1 test skipped and 0 failures`** (218 before, plus the 7 above).

## 4. Verify in the shipping flavour

- [ ] 4.1 Windows packaged test build (own Identity/Name), scripted: `ghbdsn` + Enter in Notepad gives `привіт` and one line break; `hello` + Enter is untouched; Shift+Enter with Shift released early gives a line break; 20 words + Enter with the next word typed 0 to 300 ms after: nothing lost, nothing doubled.
- [ ] 4.2 The same on the Mac in TextEdit, on a test build.
- [ ] 4.3 By hand, both ports: Telegram and Viber, a single word sent with Enter: one message, converted. Teams on Windows.
- [ ] 4.4 By hand: Enter with a suggestion popup open (a Teams @mention, a Telegram emoji or command suggestion). Record what happens. If the popup chooses something else or the message is wrong, stop and bring it to the user.
- [ ] 4.5 The cap: force a decision that never returns (debug switch) and confirm the Enter arrives at 1.5 s with a `logAlways` line.
- [ ] 4.6 With each constant off, confirm today's behaviour (Windows logs the refusal, the Mac resets).

## 5. Records

- [ ] 5.1 User guides (en/uk/ru): a word sent with Enter is corrected; a short word sent alone is not; no undo after Enter.
- [ ] 5.2 `CLAUDE.md`: Current state entries for both ports, with what was measured and what was not.
- [ ] 5.3 `openspec validate convert-a-word-sent-with-enter --strict`.
