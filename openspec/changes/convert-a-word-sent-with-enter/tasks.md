# Tasks

## 1. Measure before changing behaviour

- [ ] 1.1 Log how long a word's decision takes, split into the password check and the dictionary evaluation, under debug logging, on both ports (`auto: decided in N ms (password M ms)`). No behaviour change. Verify: the line appears for every automatic decision in a test build of each port. **Written 22 December 2026. Seen on the Mac; Windows not yet built.** Mac: `auto: decided in N ms (queued Q, password P, dictionary D)`, timed from `KeyboardMonitor.wordBoundaryAt` (set when the boundary fires) in `AppDelegate.logDecisionTiming`; `swift build` succeeds. Windows: `auto: decided in N ms (queued Q, describe S, password P, dictionary D)` in `Engine.LogDecisionTiming`, timed from the hook's `Stopwatch` timestamp. `describe` is the debug-only `SecureField.Describe()`, which a release build does not pay, so subtract it. Engine.cs parses (Roslyn, 0 syntax diagnostics) but has not been compiled. On the Mac, text forwarded over remote desktop takes its own path and logs no timing.
  - **Mac, test build `1.7.12-enter-timing-1`, 22 December 2026, 17:34 to 17:37 UTC:** 11 `auto: fired`, 11 `auto: decided in` lines. Words typed by the user to try the line, not a day of ordinary use, so these are not the 1.3 figures. Queued 0.1 ms every time.

    | words | n | total ms | password ms | dictionary ms |
    | --- | --- | --- | --- | --- |
    | left alone (keep) | 8 | 14.3 to 37.5 | 10.7 to 25.2 | 2.6 to 22.8 |
    | converted (`привіт`, `перевірка`, `journey`) | 3 | 94.5 to 129.6 | 0.9 to 42.4 | 86.7 to 105.7 |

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
- [ ] 1.3 **Gate.** From a day of 1.1's lines on each port: the time an Enter would wait when the word is left alone, with decision 2 of `design.md` (dictionary only) and without it (whole decision). If the dictionary-only 90th percentile is over 100 ms on either port, or 1.2 adds more than 5 ms per key at the 90th percentile, stop and bring the numbers to the user. If the whole decision is already under 100 ms, drop decision 2 and record that here.

## 2. Windows

- [ ] 2.1 `KeyboardMonitor`: when Enter (VK_RETURN, main and numpad) arrives with a word buffered and focus unchanged, swallow it, record the Shift state, start the hold, and report the word with a flag saying its Enter is held. An Enter with an empty buffer passes through as today. Constant `HoldsEnterAfterAWord`; off restores today's path exactly.
- [ ] 2.2 One release function for the held Enter, idempotent: replays the Enter first with its recorded Shift state, then the queued keys. Called on keep, after a rewrite and layout switch, on failure (`finally`), on focus change or click, and by a 1.5 s cap (`logAlways`).
- [ ] 2.3 `Engine`: replace the `hardBoundary` refusal for an Enter-held word with the ordinary decision; rewrite without a boundary character; after it clear both buffers, end the phrase, seed no cancel cycle, show the chip without the trigger hint. A Tab, and an Enter that was not held, keep today's refusal.
- [ ] 2.4 If 1.3 kept decision 2: evaluate before the password check for an Enter-held word; on keep, release, then run the check and log as today.
- [ ] 2.5 `ReadBackJudge` or `TextRewriter`: the expected text for a rewrite with no boundary. Unit tests in Core for the expectation.
- [ ] 2.6 `DOTNET_ROLL_FORWARD=LatestMajor dotnet test windows/tests/Switcher3way.Core.Tests`: full suite, total in the output. Record the count here.
- [ ] 2.7 Build the App on Windows. Record that it compiled.

## 3. macOS

- [ ] 3.1 `KeyHold`: an "Enter only" mode that swallows keyDown of Return and keypad Enter (with their keyUp) and passes everything else at once; enabled from a word's first key to its end. Constant `holdsEnterAfterAWord`.
- [ ] 3.2 `KeyboardMonitor`: Enter with a word buffered fires the word boundary with a held-Enter flag instead of `fullReset()`; the reset follows the release.
- [ ] 3.3 `AppDelegate` / `TextConverter`: the auto path for an Enter-held word, a rewrite with `boundaryCount` 0, then layout switch, then the Enter replayed with its recorded flags (`kSwitcher3wReplayMarker`). No cycle seeded; chip without the trigger hint. One release function with the same paths and cap as 2.2.
- [ ] 3.4 If 1.3 kept decision 2: the same reordering as 2.4.
- [ ] 3.5 Core tests for any rule that moves into `Switcher3wCore` (the release decision, the held-Enter state).
- [ ] 3.6 `swift test`: full suite, total in the output. Record the count here.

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
