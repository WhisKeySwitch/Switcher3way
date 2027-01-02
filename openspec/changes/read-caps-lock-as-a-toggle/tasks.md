## 1. Measure before changing anything

- [x] 1.1 Shift timing on the Store build 0.10.1.0, scripted keys in Notepad, 2 January 2027:
      `Ghbdtn` and `GHbdtn` on the English layout, the same keys on the Russian layout, Shift
      released 0, 5, 30, 100 and 1,000 ms before the next letter, with and without Shift coming up
      while the letter is still down. 40 of 40 gave `Привет`. The report is not reproduced this way.
- [x] 1.2 Which call reports the lock, in a probe with its own low-level hook: 18 key-downs.
      `GetKeyState(VK_CAPITAL) & 1` right on 18. `GetAsyncKeyState(VK_CAPITAL) & 1` was 1 on the
      first key after each of the two Caps Lock presses and 0 on the other 16.
- [x] 1.3 The Caps Lock cases on the Store build 0.10.1.0, Notepad, three rounds of five: 14 of 15
      wrong, as in the proposal's table. The one right was the first case of the first round,
      before any Caps Lock press; the same case was wrong in rounds two and three, which follow a
      Caps Lock press.
- [x] 1.4 The reporter's log, 2 January 2027: with Caps Lock off, a word kept with
      `kept — Caps Lock is on`. Their Windows setting turns Caps Lock off with the Caps Lock key;
      they found no keyboard utility and no key remapping.

## 2. The change

- [x] 2.1 `KeyboardMonitor` reads `GetKeyState(VK_CAPITAL) & 1`; `Native.GetKeyState` declared.
- [x] 2.2 `dotnet test windows/tests/Switcher3way.Core.Tests`: 413 passed, 0 failed. No test was
      added; the reading is outside the core.

## 3. Measure after, on test package 0.10.1.5 (own identity)

- [x] 3.1 The Caps Lock cases, three rounds of five: 15 of 15. The script's expectation for the
      fifth case left out the first word and marked `ТАК ПРИВЕТ` as a failure; the text is right.
- [x] 3.2 Shift timing, the 40 cases of 1.1: 40 of 40.
- [x] 3.3 The Notepad Enter suite: 27 of 27.

## 4. Not done

- [ ] 4.1 The reporter's machine. The Shift symptom occurs only there.
- [ ] 4.2 Anything outside Notepad, and anything by hand.
- [x] 4.3 A release: Windows 0.10.2, built 2 January 2027 (#212). Store package read back as
      0.10.2.0 with the `GetKeyState` import in its main binary; submitted the same day, on the
      maintainer's word. The package itself was not installed or typed into.
