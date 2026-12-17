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
