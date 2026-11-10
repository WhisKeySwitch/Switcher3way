# Design

## Context

See proposal.md for why. The state this starts from, after PR #116 (Bulgarian):

- `LanguageProfile` holds vowels, canary, script and native name per language; a language without a
  row takes part on the dictionary alone. `ShortWords` holds the short-word lists; `Contractions`
  judges English apostrophe words.
- `NWayResolver.evaluate` renders the buffered keys through every enabled layout, one candidate per
  language. Ties (`.ambiguous`) are settled by `resolveAmbiguity`: the phrase lock if it is tied, else
  the preference — which only offers Cyrillic languages. A Latin–Latin tie therefore always keeps.
- A same-text winner (the typed text is already right, only the layout would move) switches only when
  the phrase corroborates it. Today that only arises between uk and ru.
- **Keys are rendered one at a time** with `kUCKeyTranslateNoDeadKeysMask`. A dead key renders as
  nothing, the render returns nil, and the word has no candidate in that layout. When the dead key is
  on the *current* layout, the word keeps with `noCurrentLanguage` — safe, but it is never judged.
- **The rewrite erases `currentWordLength` characters**, one per buffered key, and Backspace pops one
  key. Both assume one key is one character on screen, which dead keys break.
- `LanguageCombinationTests` reads layouts from the system, measures keep / typos / recall / wrong /
  defaulted per combination, and gates on `LanguageProfile.all`. It knows en, uk, ru, bg, de, fr.

## Goals / Non-Goals

**Goals:**
- German, French, Spanish and Italian admitted in every measured combination with a Cyrillic
  language, or declined with the failing numbers quoted. Outcome: French and Italian admitted,
  German and Spanish declined (decision 8).
- Words with dead-key accents judged as shown on screen, and replaced without erasing anything else.
- No Latin layout flip that changes nothing on screen.

**Non-Goals:**
- Tuning Latin-only combinations (German with French, Spanish with Italian, no Cyrillic language).
- A Latin entry in the ambiguity preference. Same-text Latin ties do not need one (decision 4);
  different-text Latin ties keep, which the measurement must show is rare enough.
- Windows detection of these languages (needs licensed Hunspell dictionaries; separate change).
- Re-deciding the transliterating-layout exemption for Russian Phonetic and Ukrainian QWERTY.

## Decisions

### 1. Profiles and lists, verified against the real spell checker

Rows for de, fr, es, it with Latin script and vowel sets that include the language's accented vowels
(de `aeiouyäöü`, fr `aeiouyàâéèêëîïôûùüÿœæ`, es `aeiouáéíóúü`, it `aeiouàèéìíòóù`). Canaries are a
common word that is not also a word in the other admitted languages (candidates: `nicht`, `bonjour`,
`gracias`, `grazie`), each confirmed by `testCanariesHoldAgainstTheRealSpellChecker`, which already
iterates every profile. Short-word lists written like the existing ones — function words, pronouns,
articles, the short words typed as themselves — and gated by `ShortWordPrecisionTests` at 100% over
each language's prose.

`WordShape` judges these languages by vowels and runs alone, as it does Cyrillic; the English-only
onset table is not extended. Giving German vowels is what stops the `programm`→`зиджиьпп` rescue: the
German rendering becomes plausible, so the rescue sees two candidates across scripts and keeps.

*Alternative considered:* admit the languages without short-word lists, since Latin short words are
"obviously" fine. Rejected: the `wt` defect was exactly that assumption for English.

### 2. Dead keys compose at render time, and the buffer counts what is on screen

`DynamicKeyMapping` gains a word-level render that carries `UCKeyTranslate`'s dead-key state from key
to key (no `NoDeadKeys` mask), so `´` `a` → `á`. A dead key left pending at the end of the word, or a
pair the layout cannot combine, makes that layout's rendering nil for the word — the spec's
"unavailable rather than invented". `SystemLayoutCatalog.render` uses it, so the current layout, every
candidate, and the manual plan all see composed text.

The erase count and Backspace follow the screen, not the keys:
- the erase count for a replacement becomes the length of the **current layout's composed rendering**
  of the buffered keys (today `currentWordLength`), computed where the rewrite is planned;
- Backspace in `KeyboardMonitor` pops keys until the current layout's composed rendering is one
  character shorter, so a dead-key pair leaves together.

Where the current layout's rendering is nil (an uncombinable sequence), nothing is rewritten, as today.

*Alternative considered:* keep rendering per key and drop dead keys from the buffer. Rejected: the
dead key is part of the keystrokes in *other* layouts (on ЙЦУКЕН it is a letter), so dropping it
corrupts every candidate.

### 3. The digit veto is checked per key

The resolver needs to know, for each key, whether it is a letter in the current layout and a digit in
the candidate's. `LayoutCatalog` gains `renderEachKey(_:layoutID:) -> [Character?]`, with a default
implementation that renders one key at a time through `render` (dead keys come out nil and are not
judged). A candidate in which any current-layout letter becomes a digit is not valid and not
plausible: it cannot win, be rescued or tie. Punctuation is not affected — the `,`→`б`, `.`→`ю`
conversions Cyrillic relies on stay as they are.

*Alternative considered:* compare letter-core lengths of the current and candidate renderings.
Rejected: punctuation keys legitimately differ in length between layouts (`[`→`х`), which is the
existing `he[[` lesson.

### 4. Latin ties: same text converts, different text keeps, same-text flips never

In `evaluate`, when `trusted.count > 1` and every winner is Latin-script:
- **all winners render the same letter core** → one `.convert` decision. The target is the phrase's
  language if tied, else the first tied language in `catalog.installedLayouts()` order;
- **different texts** → `.ambiguous` as today; the phrase lock still settles it, the preference never
  does (it holds no Latin language).

And the same-text rule for a *single* winner gains a script check: between two Latin layouts, a
same-text winner keeps even when the phrase corroborates it. Moving between US and Spanish changes
nothing on screen, and for someone who types Spanish on the US layout by choice it would change the
layout under them for no gain. The uk/ru same-text switch is unchanged.

`installedLayouts()` order must be the macOS input-source order for the target rule to mean "the
user's first Latin layout"; task 3.1 verifies that `TISCreateInputSourceList` returns enabled sources
in the order System Settings lists them, and if it does not, the rule falls back to English first, then
the profile table's order.

*Alternative considered:* add Latin languages to the preference popup. Rejected: one preference must
then answer two unrelated questions (uk vs ru, and en vs es), and the same-text case — the common one —
does not need an answer at all.

### 5. Elision joins the contraction rule

`Contractions.admits` becomes per-language. French: an elided `c d j l m n s t qu jusqu lorsqu puisqu
quoiqu presqu` + `'` + a word of two or more letters. Italian: `l dell all dall nell sull coll un
c d m t s quest quell bell sant` + `'` + word, plus the fixed `po'`. English unchanged. German and
Spanish: apostrophes are not part of their words, so any apostrophe string is not a word (German
`geht's` is colloquial and measured; if the keep run moves it, it joins a fixed list rather than the
rule changing).

### 6. The measurement grows to seven languages and gates on Cyrillic partners

`CombinationCorpus` gains Spanish and Italian prose on the existing pattern (work, an evening out,
parents), with their accents typed as the user would — dead keys included, so the keep measurement
exercises decision 2. The harness:
- adds `es` → `Spanish-ISO` and `it` → `Italian-Pro` as default layouts, and measures `French-PC`,
  `Italian` (typewriter) and `SwissGerman` as variants, like `bgPh`;
- builds `keys(for:on:)` with dead-key sequences (the inverse lookup must find `´`+`a` for `á`);
- gates only combinations that contain at least one Cyrillic language; others are printed;
- keeps `SWITCHER3W_MEASURE_ONLY` for working on one language.

Seven languages give 56 two- and three-language combinations plus variants, roughly ten minutes; the
fast subset in the default suite gains `en+uk+de` and `ru+es`.

### 7. Found by the measurement: three dictionary answers that are not evidence

The first "after" run made German *worse* (typos up to 0.69% from 0.31%) and left French and
Bulgarian combinations over the bar. Three mechanisms, each fixed where the knowledge belongs:

- **German nouns.** The German dictionary rejects `buchstaben` and accepts `Buchstaben`; the resolver
  lower-cases before asking. A German noun typed correctly was "not a word here", and a German noun's
  typo had no real neighbour — which only showed once German had vowels and the rescue could act.
  `LanguageProfile.capitalizesNouns` (German only) makes `isWord` also try the capitalised form, for
  the resolver and the typo guard alike.
- **Roman-numeral letters.** Every Latin dictionary accepts any string of `i v x l c d m` (`mdxd`,
  `iicm`). Those letters are ЙЦУКЕН `ш м ч д с в ь`, so Cyrillic text built from them read as a word
  of every Latin language. `RomanLetters` disbelieves such strings from four letters up unless they
  are listed words (`civil`, `mille`, …); below four, `ShortWords` already decides.
- **Hyphens.** The digit veto (decision 3) widens to hyphens: the Spanish, Italian and German layouts
  type `-` where Bulgarian has a letter, and `e-te` passed as a hyphenated word.

### 8. German and Spanish declined (2026-11-10)

After decision 7, 74 of 77 combinations passed. The three that did not were German and Spanish, each
one typo over the 0.28% bar, all in a triple with Bulgarian: ru+bg+de Russian 9/3196, ru+bg+es and
uk+bg+es Spanish 9/2912. The failing typos are 4–5 letters and real words in another language
(`ntre`→`теку`, `укву`→`erde`) — below the band the typo guard covers, the same mechanism that sets
the bar itself. A fix would mean running the near-miss guard on 4–5-letter words again, which 1.6.0
(`stop-missing-wrong-layout-words`) took out because every word it kept there was a real word.

Decision: drop German and Spanish rather than move the bar or reopen the guard. Their profiles,
short-word lists, the German capitalised-noun rule (`capitalizesNouns`), their apostrophe rules and
their Roman-letter word lists are removed; they take part on the dictionary alone, as before this
change. What stays because it is not language-specific: dead-key composition (French needs it), the
Latin-tie rule, the digit and hyphen vetoes, and the measurement harness, which keeps reporting
German and Spanish combinations ungated so the numbers are there if either is reconsidered. The
removed code is in the stash `western-languages snapshot before dropping de/es (2026-11-10)`.

## Risks / Trade-offs

- [Spanish and Italian dictionaries are large and accept many short strings; Cyrillic typos could
  render as Romance words] → short-word lists below four letters, the typo gate per combination, and
  the near-miss guard from six letters. A language that misses the gate is not admitted.
- [Dead-key composition touches the erase path, the app's most dangerous code] → the erase count is
  derived from the same composed rendering the user sees, the uncombinable case rewrites nothing, and
  task 2.4 drives it end to end on a real Spanish and French layout before anything ships.
- [English typed on Cyrillic with a second Latin language loses recall to different-text ties] →
  measured per combination (43/220 ties in en+ru+de today); recall is reported and quoted in the user
  guide, not gated, matching the precision-first rule.
- [Input-source order is not what the user thinks of as "primary"] → the phrase lock overrides it as
  soon as one unambiguous word is typed, and the fallback is English first.
- [German `geht's`, Italian `po'` and similar edge words are not covered by the rule] → the keep
  measurement types the prose with its apostrophes; anything it moves is added explicitly.

## Migration Plan

- No stored settings change; the ambiguity preference keeps its Cyrillic values.
- Ship in the macOS release after Bulgarian, after the gated run passes for every admitted language.
  A declined language ships with no profile, which is today's dictionary-alone behaviour.
- Rollback is a revert. `ShortWords.cs` rides the next `windows-v*` tag after `dotnet test`.

## Open Questions

- Whether the French-PC or Swiss layouts need their own tuning — answered by the
  variant rows of the measurement, without changing the approach.
