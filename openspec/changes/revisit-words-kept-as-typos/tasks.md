# Tasks

## 1. The rule, behind a switch

- [x] 1.1 `Outcome.Keep.WouldBe`: the single winner of a word kept as `LooksLikeATypo` or `SameTextUncorroborated`. `PhraseTracker.WordKind.KeptAsTypo(WouldBe, SameText)`. `BuildCorrection` starts at and converts such a word when the correction is toward `WouldBe`. Verify: unit tests for the correction, for another target language and for a conflicting lock. **Done. `BuildCorrection_goesBackForAWordKeptAsATypo`, `..._towardAnotherLanguage`, `..._whenTheLayoutsOwnLanguageLockedThePhrase`.**
- [x] 1.2 `PhraseTracker.AgreesWithAKeptTypo(lang, sameText)` and its use in `Engine.AutoConvert` and in the simulator. Verify: a session test. **Done. `Two_words_kept_as_typos_that_read_as_the_same_language_convert_together`, `A_greeting_kept_as_a_typo_is_fixed_when_the_next_word_settles_the_phrase`, `A_real_typo_stays_when_the_phrase_carries_on_in_its_own_language`.**

## 2. Measure

- [x] 2.1 `TypingSimulationTests.A_word_kept_as_a_typo_is_revisited_when_the_phrase_settles`, rule off and on, layouts en+uk+ru, real dictionaries. Abandon condition: any fumble-first phrase changed, or any existing corpus line different. **Done 2026-12-07. The condition is not met.**

  Recovery: every six-word run of the corpus, begun on the wrong layout. Phrases exactly as meant / words left wrong:

  | Typed | On layout | Off | On |
  |---|---|---|---|
  | uk | ru | 247 of 341 / 105 of 2,046 | 269 of 341 / 82 of 2,046 |
  | ru | uk | 230 of 387 / 235 of 2,322 | 276 of 387 / 154 of 2,322 |
  | ru | en | 328 of 387 / 85 of 2,322 | 340 of 387 / 61 of 2,322 |
  | uk | en | 318 of 341 / 25 of 2,046 | unchanged |
  | en | uk, ru | 334 of 339 / 5 of 2,034 | unchanged |

  Damage: a phrase on the writer's own layout opening with a fumbled word of six letters or more (every deletion, doubling and swap), then the five words that follow it in the corpus. Phrases changed: uk 0 of 3,204, ru 0 of 3,673, en 0 of 1,639, off and on.

  Exposure: fumbles kept while reading as a word of another language, the only words the rules can touch. uk: 0 kept as a typo and 43 same-text of 4,468. ru: 4 and 39 of 5,205. en: 0 and 0 of 2,732. Two agreeing by chance: never for uk and en (two same-text words are not accepted), about 1 pair of consecutive fumbled words in 82,598 for ru.

  Existing lines, compared before and after as text: all 22 identical (recall, precision, sibling, against-the-phrase, vowel-less, mangled paragraphs).

  Two things to know when reading these. The "off" column moved when the simulator was corrected to lock the phrase only on a word long enough to settle it, as `Engine` does (uk on ru was 234 before that correction). And the en-on-en damage row reports 6 layout switches with no text changed, off and on alike; that is older than this change and was not looked into.
- [x] 2.2 Not fixed by this, and why: `привіт це нова версія`, the sentence first typed. `нова` is a real Russian word of four letters and locks the phrase as Russian before `версія` arrives, so the correction toward Ukrainian is refused. The layout still moves at `версія`. **Recorded; open.**

## 3. The rewrite

- [x] 3.1 Reproduce the lost letter. **Done, Windows 11 Notepad, packaged test build, scripted keys. Multi-word corrections on the Russian layout: 8 failed of 21 (`привіт це версія` 4 of 9, `привіт це зустріч` 3 of 4, `привіт це вікно` 0 of 4, and the older two-word path `це зустріч` 1 of 4). Every failure lost or replaced the letter straight after an interior space. Six-character rewrites with one interior space: 0 of 10. Notepad applies its own autocorrect at a word boundary (it changed a typed `програмаа` to `програма` during these runs), which is the likely cause; that was not isolated.**
- [x] 3.2 Pause after an interior space (`TextRewriter.AfterSpaceMs`, 30 ms), in the typing loop and in the repair. Verify: the same cases again. **Done: 0 failed of 24 (six each of four cases), and 0 of 2 in the later run. Only 30 ms was tried.**
- [x] 3.3 The repair erases what landed. **Done: `Verify` works out the count from the caret when the replacement landed short. Not exercised after 3.2, because no rewrite failed again.**
- [x] 3.4 Enter or Tab with no word in progress resets the phrase (`KeyboardMonitor.CompleteWord`). Verify: `це` typed alone on the line after `привіт це версія ⏎` waits instead of moving the layout. **Done, in Notepad.**

## 4. In the installed app

- [x] 4.1 Packaged test build 0.8.0.2, Notepad, Russian layout. **Done 2026-12-07: `привіт це версія`, `привіт це зустріч`, `привіт це вікно` converted whole (`auto: phrase -> [uk] … : Ok`); `привіт дякую за лист` and `привіт я вже відправив документи` converted (`auto: a second word reads as uk — not two typos, the wrong layout`); a lone `привыт` stayed; `привыт работать каждый день` typed as Russian stayed, layout unmoved.**
- [ ] 4.2 A browser rich-text box and a chat application, by hand.
- [ ] 4.3 A day of normal typing with debug logging on. Verify: count the `a second word reads as` lines and the undos that follow them.

## 5. Ship

- [ ] 5.1 macOS core: the same rule in `Switcher3wCore`, with its own run of the measurement.
- [x] 5.2 User guides (en/uk/ru) and `whats-new.md` at release. **Done: one paragraph in each guide, marked as Windows; `whats-new.md` carries it in the 0.8.0 entry (en/uk/ru/bg).**
- [x] 5.3 `CLAUDE.md`; `openspec validate revisit-words-kept-as-typos --strict`.
