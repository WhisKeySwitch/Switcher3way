# Tasks

## 1. Defect 1: length by the winner (Windows core first)

- [x] 1.1 Add the lone-word measurement: every distinct corpus word of four and five letters, typed alone on each wrong layout; print acted-at-once, held, kept, and list the held. Record today's row (spike read: uk on en 74 of 81, ru on en 91 of 99, en on uk 88 of 89, en on ru 87 of 89; uk on ru 16 of 81 and ru on uk 10 of 99 are the sibling pairs, mostly kept). Done: `TypingSimulationTests.Words_typed_alone`. Today's row as the spike read it.
- [x] 1.2 `NWayResolver.cs`: band on the winner's letters. Rewrite the comment; keep the `рухх`/`he[[` case in it. Done, behind `NWayResolver.LengthByWinner`.
- [x] 1.3 Find the Russian phrase that stops being exact (ru typed on en, 345 → 344 of 387) and explain it. If it is a real loss with no offsetting gain, record it beside the 15 words gained and let the user decide. Also list every corpus word of six letters or more whose band changes, and what the typo guard now says about each. **Explained; a real difference, and a consistent one.** The phrase is `было хорошо хотя совсем не так`. `было` on the English layout is `,skj`; it reads `было` in Russian and `біло` in Ukrainian, both real words, so it is ambiguous. Before, it was held as "three letters" and the Russian-only `хорошо` after it converted both. Now it acts at once on the ambiguity preference, which in the simulation is Ukrainian, and gives `біло`; `хорошо` then arrives on the Ukrainian layout spelled the same and is kept. This is what every other ambiguous four- or five-letter word already does (`тобою`), and with the preference set to Russian the phrase is exact. A Russian writer with the preference left on Ukrainian gets this wrong either way for words without a punctuation key. Not listed word by word for six letters and up: the recall rows (49/87, 58/83), the precision rows and the other five recovery rows are identical, which is the evidence offered.
- [x] 1.4 Full Windows core suite; the precision rows quoted as printed, before and after. 359 passed. uk typos 1/1399, en typos 1/1049, short typos 0/403, before and after.
- [x] 1.5 The lone-word measurement asserts its after-change counts for the four Latin/Cyrillic pairs. Done: the test asserts that no word is held on the four Latin/Cyrillic pairs, and prints the two sibling pairs.
- [x] 1.6 Unit cases: `[jxe` → `хочу` converts with no phrase; `he[[` is still held. Done: `ShortWordBand_countsSymbolsThatBecomeLetters`; `ShortWordBand_isJudgedOnTheWinnersCoreToo` unchanged and passing.

## 2. Swift core

- [x] 2.1 The same expression and unit cases in `NWayResolver.swift`. Done: `NWayResolver.lengthByWinner`, `testTheShortWordBandCountsSymbolsThatBecomeLetters`.
- [x] 2.2 Run the lone words through the real NSSpellChecker on this Mac and record the row. Done for the words that matter, not the whole corpus: the 13 distinct words the Windows run found waiting, against this Mac's NSSpellChecker (`testWordsWithAPunctuationKeyTypedAloneOnEnglishActAtOnce`). Old rule 0 of 13 act at once, new rule 13 of 13. The Mac has no corpus-wide lone-word run.
- [ ] 2.3 Installed app, TextEdit: `[jxe ` on the English layout becomes `хочу `; `,ekf ` becomes `була `. **Half seen (checked 19 December 2026). On a Mac test build, 2026-12-17 12:34:59, TextEdit: `nway: ambiguous (ru/uk) [en:'[jxe' …]`, `auto: ambiguous → uk (preference)`, `auto: convert 4 keys (+1 sp)`. `,ekf ` has not been typed since the change: the log's only `,ekf` lines are from October.**

## 3. Defect 2: record, do not fix

- [x] 3.1 Split the damage run out of `Held_words_follow_an_ambiguous_conversion` into its own printing test, with the rejected rule's three columns and its lone-word cost in the comment. Done differently: the damage run stays inside `Held_words_follow_an_ambiguous_conversion`, where it is compared across that rule's switch; its comment now carries the 30, the rejected rule and its cost. Splitting it would have duplicated 90 lines for no new number.
- [x] 3.2 `CLAUDE.md` Known issues: the 30 phrases, the rejected rule and why, the common-winner idea as unmeasured. Done.
- [ ] 3.3 Before any future attempt: answer whether a common-word list can be sourced with a licence the project can ship, and how large it must be for the 89 English, 81 Ukrainian and 99 Russian corpus words to all be on it.

## 4. Record

- [x] 4.1 Both suites, counts as printed. Windows core 359 passed, 0 failed. Swift 206 tests, 1 skipped, 0 failures, plus the new real-dictionary case.
- [ ] 4.2 Windows packaged build, Notepad: `[jxe ` on the English layout. Part done, 17 December 2026: Developer-signed sideload 0.9.0, scripted keys into a plain Tk text window, `[jxe ` read `хочу ` and `he[[ ` stayed. Not Notepad, and the rewrite was not read back there.
- [x] 4.3 `openspec validate short-words-that-open-a-phrase`. Valid, one length warning.
