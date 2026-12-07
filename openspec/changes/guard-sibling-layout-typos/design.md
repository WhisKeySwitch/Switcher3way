## Context

`NWayResolver.evaluate` converts a word when exactly one other language validates the typed keys, after two checks that weigh the dictionary hit. For words of six letters or more it asks `TypoGuard.nearMiss`: is there a word of the language being typed one edit away (a letter dropped, two swapped, one inserted, one substituted)? If so the word is kept as a typo. This guard took typo conversion from 2.9% to 0% in August 2026 and is the reason a Ukrainian writer's slip is no longer thrown into English.

The Ukrainian and Russian PC layouts differ at four keys in the letter block: `s` (і/ы), `'` (є/э), `]` (ї/ъ), and the key that holds ґ or ё. A word typed on the wrong one of the two differs from what was meant only at those keys.

Measured on the Windows core with the real dictionaries, December 2026 (the rule below tried behind a temporary switch, then removed):

| | Today | With the rule |
|---|---|---|
| Ukrainian words with і/ї/є, six letters or more, typed on the Russian layout: fixed | 33 of 53 | 43 of 53 |
| … kept as a typo | 17 | 7 |
| … other (ambiguous, held) | 3 | 3 |
| Ukrainian typos of six letters or more, typed on the Ukrainian layout: converted | 0 of 3,373 | 0 of 3,373 |

The same numbers hold with the phrase settled and with it unsettled. The 10 words gained include `кілька`, `літеру`, `забирає`, `сторінок`, `короткі`, `клавіатура`, `ввечері`, `поїздки`, `університет`, `вільну`. The 7 still kept (`звіряю`, `цікава`, `вранці`, `показує`, `містах`, `країнах`, `хотіли`) have a Russian neighbour by some other edit.

## Goals / Non-Goals

**Goals:**

- A Ukrainian word typed on the Russian layout, or the reverse, converts when its only "typo" reading is a substitution at a letter the two layouts type differently.
- No typo of the language being typed converts that did not convert before. Zero, in both directions.
- One rule in both cores, derived from the layouts, with no table of letters.

**Non-Goals:**

- The four- and five-letter band, where the guard does not run.
- Words spelled identically on both layouts; the phrase decides those.
- Keyboard adjacency as a general measure of how likely a substitution is. It would be a better typo model everywhere, and it is a much larger change with its own measurement.

## Decisions

### 1. Skip substitutions at distinguishing positions, and nothing else

The guard's four kinds of edit stay. Only one is narrowed: a substitution at index `i` is not tried when the typed letter at `i` differs from the winner's letter at `i`. Those are exactly the positions typed on a key where the two layouts disagree.

Why this is sound: at such a position the typed letter is fully explained by the wrong layout. The typo story needs the user to have pressed a different key from the one they meant; the layout story needs nothing. Elsewhere in the word the two stories are as they were.

Alternative considered: skip the guard entirely for a sibling winner. Rejected: it would unprotect every dropped or swapped letter in a Russian word that happens to render as Ukrainian, the direction that cannot be measured yet (see 4).

Alternative considered: require that the word contain a letter which does not exist in the typed language. Rejected: `ы`, `э` and `ъ` exist in Russian, and `і`, `є`, `ї` exist in Ukrainian; only the pairing is foreign.

### 2. When it applies

Only when there is a single winner, its script is the script of the language being typed, and the two letter cores are the same length. The positions are computed by comparing the typed core with the winner's core, so the rule needs no knowledge of which keys differ and covers Bulgarian on macOS for free. With several winners (the uk/ru ambiguity) nothing changes.

`TypoGuard.nearMiss` gains an optional parameter, a predicate over positions. The rescue path's own call to the guard is not given one: a rescued word has no dictionary winner to compare against.

### 3. No setting, and no change to the logged reason

The guard either keeps the word, logged as today, or does not. When the exception is what let a word through, the log says so (`near miss only at a sibling-layout letter — not a typo`), so that a field log can show how often the rule fires.

### 4. A Russian corpus first

The measurement above covers one direction: Ukrainian meant, Russian layout active, and Ukrainian typos on the Ukrainian layout. The other direction has never been measured for anything, because the test suite has no Russian prose: a Russian writer on the Russian layout whose typo contains `ы`, `э` or `ъ` and renders as a Ukrainian word. The rule could unprotect such a typo only if its sole Russian neighbour is a substitution at that letter, which means the writer typed `ы` for another letter by mistake. That is the case to count.

So the first task is a Russian corpus of the same size and kind as the Ukrainian one, with the same typo generator, and the two-direction table reproduced on it before the rule is merged.

### 5. Abandon condition

If, with the Russian corpus in place, any typo of the language being typed converts that does not convert today, in either direction, the rule is not shipped as written. The fallback is to apply it only when the phrase has not settled in the language being typed, and to re-measure.

## Risks / Trade-offs

- **A loosened guard converts a typo and takes the layout** → the rule only removes one edit kind at positions the layout itself explains; measured 0 of 3,373 in the direction that can be measured, and the other direction is a precondition.
- **The corpora are small** (53 words carry the pattern) → the field log is the second source: its `версыя`, `договыр`, `ынтерфейсы` are test cases by name, and the new log line counts real firings after release.
- **macOS decides with a different dictionary** → the unit tests share cases; the corpus measurement is Hunspell only, as for every threshold so far. The macOS spelling service may hold different neighbours.
- **Seven of seventeen words are still kept** → accepted; they have a real neighbour by another edit, which is the guard doing its job.

## Migration Plan

Core-only change with no stored state. Ships in the next release of each app. Rollback is removing the predicate at the one call site.

## Open Questions

- Does the same reasoning apply to the rescue path (words no dictionary knows)? Not without a winner to compare against; left alone.
- Should `Unverified`/quarantined dictionaries change anything here? No: the guard runs before the trust check and is unaffected.
