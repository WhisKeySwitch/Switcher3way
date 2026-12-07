## Why

Someone writing Ukrainian with the Russian layout active types `привіт`, and it lands as `привыт`. The typo guard keeps it: Russian has `привык` one ordinary letter away, so a slipped finger is the likelier story for that word taken alone. The sibling-letter rule of `guard-sibling-layout-typos` does not help, because the neighbour differs at the last letter, not at the і/ы key.

The next word usually proves the layout was wrong, and the layout moves. The greeting is never revisited. It was recorded as a neutral word, and a phrase correction only goes back for words recorded as held or unrecognised. The most common opening of a Ukrainian message stays on screen as `привыт`. Found on Windows on 7 December 2026 while verifying 0.8.0.

Checking it in the installed app showed two older defects in the same code path, both present since phrase corrections were added:

- A phrase correction of two or more words sometimes lost the letter typed straight after a space, or replaced it with the next one (`привіт це зустріч` landed as `привіт ее зустріч`). The read-back caught it each time and put the original back, with a "couldn't convert" notification. Measured in Windows 11 Notepad: 8 of 21 multi-word corrections failed.
- When the replacement had landed one character short, the repair erased the full count anyway and took a character that was not ours. Twice that was the line break above, and two lines were joined.

## What Changes

- A word kept as a typo remembers the single language it reads as. A phrase correction toward that language converts it, and may start at it.
- A second word kept this way, reading as the same language as an earlier one, is treated as the wrong layout and not as two typos: it converts and the correction goes back for the first. A word spelled the same on both layouts and valid only in the other language (`дякую` on the Russian layout) counts as one of the two. Two such same-text words do not count on their own.
- Nothing changes when the phrase is locked to another language, when the later evidence points to a different language, or for a word that stands alone.
- Enter or Tab pressed straight after a space ends the phrase. It used to leave the phrase memory alive across the line break.
- The rewrite pauses 30 ms after a space that has more text behind it.
- A repair erases the number of characters the caret shows actually landed.
- Windows only. The macOS core does not carry the rule yet.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `layout-switching-and-language-detection`: a word kept as a typo is revisited when the phrase settles in the language it reads as.

## Impact

- **Core**: `Outcome.Keep.WouldBe`, `PhraseTracker.WordKind.KeptAsTypo`, `PhraseTracker.AgreesWithAKeptTypo`, `PhraseTracker.RevisitsKeptTypos` (the switch the measurement flips).
- **App**: `Engine.AutoConvert` (the keep branch), `KeyboardMonitor.CompleteWord`, `TextRewriter` (`AfterSpaceMs`, the repair count).
- **Tests**: `TypingSimulationTests.A_word_kept_as_a_typo_is_revisited_when_the_phrase_settles` prints recovery and damage with the rule off and on. The simulator now locks the phrase only on a word long enough to settle it, as the engine does.
- **Risk**: this converts words the guard deliberately kept. The measurement and the abandon condition are in `tasks.md`.
