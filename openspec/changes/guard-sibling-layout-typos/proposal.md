## Why

Ukrainian and Russian share a keyboard except for a few keys: the same key types `і` on one layout and `ы` on the other, `є` and `э`, `ї` and `ъ`. When someone writes Ukrainian with the Russian layout active, most words come out identical, and the app rightly waits for evidence before moving the layout. The evidence is a word with one of those letters: `версыя` can only be `версія` typed on the wrong layout.

The typo guard throws that evidence away. It asks whether the language being typed has a real word one edit from what was typed, and Russian usually does, because the two languages share most of their vocabulary: `версыя` is one substitution from `версия`, `договыр` from `договор`. The substitution it finds is at the very letter where the two layouts differ. So the guard reads the one letter that proves the layout is wrong as a slip of the finger.

A user reported this from Gmail in December 2026 ("it does not work at all, up to the word зовсім"): a whole sentence stayed on the Russian layout, and `версыя` was logged "reads as another language, but this one has a word one key away — treating it as a typo". Their three-day log has eight typo-guard keeps, among them `версыя`, `договыр` and `ынтерфейсы`. On the corpus it is a third of the cases: of 53 Ukrainian words of six letters or more that contain `і`, `ї` or `є`, typed on the Russian layout, 33 are fixed and 17 are kept as typos.

## What Changes

- When the only winner is a sibling layout of the same script, the typo guard no longer counts a substitution at a position where the two layouts type different letters. Dropped, doubled, swapped and inserted letters, and substitutions anywhere else, still count as before.
- Measured before writing this, with the rule tried behind a switch: the same 53 words go from 33 fixed to 43, and of 3,373 Ukrainian typos of six letters or more typed on the Ukrainian layout, 0 convert before and 0 after.
- The rule is general to sibling layouts of one script (Ukrainian, Russian, and on macOS Bulgarian), not a list of letters: the positions are found by comparing the two renderings of the same keys.
- Both ports, in the shared decision cores. No setting.

Not in this change: words under six letters (the guard does not run there), words that are spelled the same on both layouts (decided by the phrase, unchanged), and any change to the guard for English against a Cyrillic layout.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `layout-switching-and-language-detection`: the typo guard gains an exception for the letter that distinguishes two sibling layouts.

## Impact

- **Cores**: `TypoGuard.nearMiss` / `NearMiss` take the positions to skip; `NWayResolver.evaluate` works them out when there is a single same-script winner.
- **Tests**: a Russian corpus and its typos do not exist yet and are needed, because the risk runs in that direction too: a Russian writer's typo that contains `ы` and reads as a Ukrainian word.
- **Risk**: this loosens a guard that exists because a false conversion once cost a user. The abandon condition is in the design.
- **Docs**: the "A typo is not treated as a wrong layout" paragraph of the user guides (en/uk/ru), `CLAUDE.md`.
