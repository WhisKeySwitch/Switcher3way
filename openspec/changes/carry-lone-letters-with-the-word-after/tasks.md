# Tasks

## 1. The cores

- [x] 1.1 C# `PhraseTracker`: `TakeLoneLetters`, called by `BuildCorrection` and
  `BuildHeldCorrection`, behind `CarriesLoneLetters`. `Correction.LoneLetters` counts what was
  taken, for the measurement.
- [x] 1.2 Swift `PhraseTracker`: `takeLoneLetters`, behind `carriesLoneLetters`, and
  `LoneLetterTests.swift` (five cases). Written on Windows, where `swift build` and
  `swift test` cannot run; built and tested on the Mac afterwards, unchanged (task 3.4).

## 2. Measure

- [x] 2.1 `TypingSimulationTests.Lone_letters_follow_the_word_after_them`, switch off and on.
  It keeps one-letter words (every other measurement in the file drops them) and scores the
  six-word phrases that hold one. The simulation's tracker now gets the word check, as `Engine`
  gives it; the CARRY, REVISIT, ALONE, recovery and fumble lines printed by the older
  measurements are the same before and after, line for line.

  | phrases exact | off | on |
  |---|---|---|
  | uk typed on en | 137/171 | 171/171 |
  | ru typed on en | 173/251 | 219/251 |
  | en typed on uk | 123/157 | 155/157 |
  | en typed on ru | 123/157 | 155/157 |
  | uk typed on ru | 115/171 | 121/171 |
  | ru typed on uk | 170/251 | 170/251 |

  | own language, own layout, one fumble anywhere | off | on |
  |---|---|---|
  | uk phrases changed | 6/12,271 | 6/12,271 |
  | ru phrases changed | 3/18,820 | 3/18,820 |
  | en phrases changed | 4/8,294 | 4/8,294 |
  | letters the rule took | 0 | 0 |

  The test asserts that the damage count does not move and that recovery improves. The 13
  damaged phrases are the known four- and five-letter fumbles (CLAUDE.md, Known issues), not
  this rule.
- [x] 2.2 `A_lone_letter_follows_the_word_after_it`: the field sentence, a single winner, the
  other direction (`a keyboard` typed on Ukrainian), and the three refusals.
- [x] 2.3 Windows core suite: 361 passed, 0 failed (359 before, two tests added).

## 3. The apps

- [x] 3.1 Windows, Developer-signed test package 0.9.0.1, scripted keys into a plain test window
  with a sentinel word in front (`ok`), so a wrong erase count would show:
  `ok z p nj,j.` → `ok я з тобою`, `ok z [jxe` → `ok я хочу`, `ok x ghjuhfvscn` →
  `ok x програміст`, `ok z plan ghjuhfvscn` → `ok z plan програміст`. Without the sentinel:
  `z ghjuhfvscn` → `я програміст`, `f ghjuhfvscn` → `а програміст`.
  The first runs without the sentinel lost their first letter; that was the test rig (an Alt tap
  used to take focus swallowed the next key), not the app.
- [ ] 3.2 Windows: the trigger after such a conversion puts all the words back. Not tried.
- [ ] 3.3 Windows: Notepad and a browser rich-text box. Not tried; the window above exposes no
  readable text, so every rewrite there was `Unverified`.
- [x] 3.4 Mac: build, `swift test`, and the sentence in the installed app. 17 December 2026,
  commit 48b6d98: `swift build` completes and `swift test` reads 212 tests, 1 skipped, 0
  failures, with the five `LoneLetterTests` passing as written. Then typed by the user into
  test build `1.7.11-main-test-1` (`main` at `ef71090`), English layout, in TextEdit and in a
  Gmail compose box: `123 z p nj,j.` gives `123 я з тобою` (log: `+ held words (2 word(s),
  erase 10)`), `123 a nj,j.` and `123 x nj,j.` keep the letter, `123 a p nj,j.` gives
  `123 a з тобою`, and one tap of the trigger undid the conversion. Not looked at: whether the
  undo put the layout back, Russian as the target, and a day of ordinary typing.
  **Found there:** `test z p nj,j.` gives `test z p тобою`. `test` settles the phrase as
  English, `тобою` is converted on the preference, and `heldCorrection` returns before the
  lone-letter step when the phrase is settled in another language. The C# `BuildHeldCorrection`
  has the same line. Open, both ports.

## 4. Lone letters across a lock

- [x] 4.1 Both cores: `BuildLoneLetterCorrection` / `loneLetterCorrection`, behind
  `LoneLettersCrossALock` / `loneLettersCrossALock`, null unless the phrase is locked to another
  language. Called after the two builders where a word is converted (the single-winner and the
  ambiguous cases), in `Engine.cs` and `AppDelegate.swift`; not by the held-run settlement.
- [x] 4.2 `TypingSimulationTests.Lone_letters_follow_a_conversion_across_a_lock`, switch off and
  on, sessions resolving ambiguity as `Engine` does. On this Mac, 17 December 2026:

  | An English opener, then six words typed on en | off | on |
  |---|---|---|
  | uk: phrases exact | 701 of 1,026 | 826 of 1,026 |
  | uk: lone letters wrong | 215 of 1,200 | 45 of 1,200 |
  | ru: phrases exact | 1,045 of 1,506 | 1,270 of 1,506 |
  | ru: lone letters wrong | 317 of 1,902 | 57 of 1,902 |

  The opener was changed 0 times in every row.

  | Own language on its own layout, one fumble anywhere | off | on |
  |---|---|---|
  | uk: phrases changed | 6 of 12,271 | 6 of 12,271 |
  | ru: phrases changed | 3 of 18,820 | 3 of 18,820 |
  | en: phrases changed | 8 of 8,294 | 8 of 8,294 |
  | uk after `test` typed on en: phrases changed | 31 of 12,271 | 31 of 12,271 |
  | ru after `test` typed on en: phrases changed | 20 of 18,820 | 20 of 18,820 |
  | words differing from what was typed, all five rows | 79 | 77 |

  Letters taken across a lock in those five rows: 2, both in English, both putting back a letter
  the app's own earlier mistake had displaced (`it fels like i finished`: `fels` is converted,
  which is the existing fault, the layout goes with it, `i` lands as `ш`, and `finished` now
  takes it back to `i`). The test asserts the phrase count does not move and the word count does
  not rise.
- [x] 4.3 The earlier measurement moves, because its sessions now make the same call. In
  `Lone_letters_follow_the_word_after_them`, rule on: uk typed on ru 122 of 171 exact (121
  before), and letters taken in the damage runs 3 (0 before): the two above and
  `toot ytlfdyj z заканчивал` becoming `toot ytlfdyj я заканчивал`. Phrases changed in the damage
  runs are 13 of 39,385 as before. Every other line of the suite's output is identical before
  and after (compared line by line).
- [x] 4.4 Unit cases: `A_lone_letter_follows_a_conversion_across_a_lock` (C#, six assertions and
  the switch) and six in `LoneLetterTests.swift`. Windows core suite 363 passed, 0 failed (361
  before). `swift test` 218 tests, 1 skipped, 0 failures (212 before).
- [x] 4.5 Mac: `test z p nj,j.` in the installed app. Typed by the user into test build
  `1.7.12-lock-test-1`, English layout, 17 December 2026: `test я з тобою`; `test a nj,j.` and
  `test x nj,j.` keep the letter; one tap of the trigger gives back `test z p nj,j.`. Log:
  `ambiguous → uk (preference; lock en not a candidate)`, then `convert 5 keys … + held words
  (2 word(s), erase 10)`, ten being `z p nj,j.` and its space, so `test` was not erased; then
  `cycle restore → …USInternational-PC`. Not tried: a single-winner word after the opener, a
  browser text box, Russian as the target. The build was made eight minutes before commit
  `e84a52c`; only records changed in between.
- [ ] 4.6 Windows: build. The two changed lines in `Engine.cs` were written on the Mac and have
  **not been compiled**; `Switcher3way.App` cannot be built there.

