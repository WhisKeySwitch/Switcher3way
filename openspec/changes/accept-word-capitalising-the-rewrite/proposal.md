## Why

A one-star Store review of Windows 0.10.0 (26 December 2026) says the app "does not work in Word" and
"slows down manual keyboard layout switching". Both were reproduced on the installed Store build
0.10.0.0 on 27 December 2026, in a blank Word document, by scripted keys with debug logging on. They
are one defect.

Word capitalises the first letter of a sentence as it is typed. The app types `привіт `, Word shows
`Привіт `, and the read-back compares exactly. What follows depends on how much text precedes the
caret:

- **Under about 78 characters** (the caret can be counted): `Mismatch`. The wrong-layout text is typed
  back and "Couldn't convert that word here" is shown. 5 of 5 sentence-initial words, at the start of a
  paragraph and after a full stop. The hold was 567 to 791 ms.
- **From about 78 characters** (it cannot, which is every real document): Word had already capitalised
  the typed word, so the photograph taken before the rewrite does not end with what the user typed, the
  reader is taken to be behind, and the verification waits out its 1.2 s limit and answers
  `Unverified`. The conversion stays. The user's keys were held for 1,540 to 1,602 ms, 6 of 6, and a
  Ctrl+Shift pressed 50 to 300 ms after the space took effect 1,203 to 1,467 ms later, against 78 ms
  when nothing is being rewritten. That late Ctrl+Shift then moves the layout off the one the app had
  just set.

Words in the middle of a sentence converted 4 of 4 (`Ok`, hold 263 to 289 ms), a word ended with Enter
2 of 2, the manual trigger 2 of 2. The first word of a sentence is where a wrong layout is usually
noticed, so the common case in Word is the broken one.

This is not new in 0.10.0: the exact comparison dates from 0.3.0 and the wait from 0.8.1. It is the
same class of defect as the no-break space fixed in 0.7.3, where the target stores what was typed
differently and the app called its own correct rewrite a failure. Word was last typed into by hand on a
0.8.0 test build.

## What Changes

- The read-back accepts a word-initial capital the target application put there. Where the screen
  differs from the text the app typed, or from the text the user typed, only in that a lowercase
  letter at the start of a word reads as its capital, the two are treated as the same text, in both
  places the comparison is made: the photograph before the rewrite, and the reading after it.
- The same for the apostrophe. Measured at the gate (task 1.3): Word turns the straight apostrophe the
  app types into a typographic one, so `комп'ютер` and `don't` are put back anywhere in a sentence,
  12 of 12. A typed U+0027 that reads as U+2019 or U+2018 is treated as the same text.
- Nothing else about the comparison loosens. A letter anywhere but the start of a word, a capital the
  app typed that reads as lowercase, and any other difference remain differences. The two-capitals
  correction, whose whole effect is the case of a word's second letter, is judged as before.
- The capital stays on screen. The app does not type the lowercase letter back: the capital is what
  the application's user asked it for.
- A gate before any code: the same cases measured on a test package built from `main`, so the numbers
  above are confirmed on the code that will be changed, and an enumeration of what else Word changes
  in text as it is typed, so the rule is sized against what Word does, not against one example.
- No change to the hold, the wait or its 1.2 s limit. The long hold in Word is a consequence of the
  comparison failing; it is measured again after the fix and has its own abandon condition.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `windows-platform-support`: the read-back of a rewrite treats a word-initial capital, and a
  typographic apostrophe, applied by the target application as the text that was typed.

## Impact

- `windows/src/Switcher3way.Core/ReadBackJudge.cs`: one pure comparison, with unit tests.
- `windows/src/Switcher3way.App/TextRewriter.cs`: `Verify` uses it where it now compares ordinally, for
  the photograph and for the reading. This is the rewrite path, the most dangerous code in the app.
- The manual trigger's cycle goes through the same `Verify`, so each step and its undo are affected.
- Windows only. The Mac never reads the text back after a rewrite.
- Outlook's editor is Word's and is expected to behave the same; it has not been run.
- No settings, no strings, no change to what is converted. A Windows release (0.10.2 or the pending
  0.10.1 rebuilt) carries it.
