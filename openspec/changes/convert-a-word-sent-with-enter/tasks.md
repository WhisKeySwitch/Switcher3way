# Tasks

## 1. Measure before changing behaviour

- [ ] 1.1 Log how long a word's decision takes, split into the password check and the dictionary evaluation, under debug logging, on both ports (`auto: decided in N ms (password M ms)`). No behaviour change. Verify: the line appears for every automatic decision in a test build of each port. **Written 22 December 2026, not yet seen in a log.** Mac: `auto: decided in N ms (queued Q, password P, dictionary D)`, timed from `KeyboardMonitor.wordBoundaryAt` (set when the boundary fires) in `AppDelegate.logDecisionTiming`; `swift build` succeeds. Windows: `auto: decided in N ms (queued Q, describe S, password P, dictionary D)` in `Engine.LogDecisionTiming`, timed from the hook's `Stopwatch` timestamp. `describe` is the debug-only `SecureField.Describe()`, which a release build does not pay, so subtract it. Engine.cs parses (Roslyn, 0 syntax diagnostics) but has not been compiled. On the Mac, text forwarded over remote desktop takes its own path and logs no timing.
- [ ] 1.2 Mac: measure the cost to each keystroke of `KeyHold`'s active tap enabled in an "Enter only" mode while a word is typed (timestamp at the tap against timestamp at the main tap, 200 keys in TextEdit). Verify: the median and 90th percentile are written here.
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
