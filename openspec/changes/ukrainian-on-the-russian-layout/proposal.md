## Why

Ukrainian typed with the Russian layout active is left on screen whenever its wrong-layout words happen to be real Russian words. On 25 December 2026 the maintainer typed `так, обламала мены прогулянку лысом` on macOS 1.8.0, meaning `так, обламала мені прогулянку лісом`, and nothing was converted. The only word that exists in one language alone is `прогулянку`, which is Ukrainian; no word in the sentence exists only in Russian. The app still read the sentence as Russian. `мены` (Ukrainian `мені`) and `лысом` (Ukrainian `лісом`) are real in both languages, and a kept word that is real in the active layout's language locks the phrase to that language. That happens in `AppDelegate.swift:899` and `Engine.cs:469`, without asking whether the word is just as real in the sibling language. So `мены` locked the phrase to Russian, and `прогулянку`, spelled the same on both layouts, could not move it.

The words that make this case are always the same kind. `мены`/`мені` and `лысом`/`лісом` differ only at a key the Russian and Ukrainian layouts place differently (ы/і, э/є, ъ/ї). That is the same evidence `guard-sibling-layout-typos` already uses in the typo guard.

## What Changes

- **A kept word that is real in both Russian and Ukrainian, where the two readings differ only at sibling keys, no longer locks the phrase.** It is recorded as a sibling pair, retro-correctable like a defaulted word.
- **When a phrase holds a word that exists only in Ukrainian and no word that exists only in Russian, its sibling-pair words go to Ukrainian.** Pairs typed earlier in the phrase are corrected in one rewrite with the word that settles it (`мены` → `мені`). Pairs typed later convert as they come (`лысом` → `лісом`). The layout switches to Ukrainian.
- **A phrase with a Russian-only word stays as typed.** `та да, обломала мены прогулянку лысом` holds `обломала` and `да`, which exist only in Russian, so it is genuinely mixed and is left alone. The second field case pins this.
- **The mirror direction** (Russian typed on the Ukrainian layout, where `ты` lands as `ті`) is measured and shipped only if it passes the same gate. It is not assumed.
- **Both ports, both cores.** The decision about what a kept word means for the phrase moves into the core, so the macOS app, the Windows app and the Windows typing simulation share one rule instead of three copies.
- **A build switch** in each core (`SiblingPairsFollowThePhrase` / `siblingPairsFollowThePhrase`) restores today's locking.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `automatic-conversion-on-word-boundaries`: a word real in both Russian and Ukrainian, differing only at sibling keys, follows the phrase's language when the phrase holds one-language evidence for Ukrainian and none for Russian (ADDED requirement). The new requirement states its own exception to the phrase-correction rule that a word valid where it was typed keeps its text, rather than modifying that requirement.

## Impact

- **Cores:** `Sources/Switcher3wCore/NWayResolver.swift` and `PhraseTracker.swift`; `windows/src/Switcher3way.Core/NWayResolver.cs` and `PhraseTracker.cs`. A new word kind and the evidence count.
- **Apps:** `Sources/Switcher3w/AppDelegate.swift` (the keep branch at line 899) and `windows/src/Switcher3way.App/Engine.cs` (line 469) call the core instead of deciding the lock themselves. `TypingSimulationTests.cs` mirrors the engine and must call the same code.
- **Precision is the gate.** A Russian writer's real `мены` or `лысом` must not be converted, and their layout must not move. The rule ships only if the damage rows of `TypingSimulationTests` and the Russian corpus (`PrecisionRecallCorpus.Ru`) are unchanged with it on. A Russian phrase can hold a Ukrainian word (a quotation, a name, a borrowed word), and that is the case most likely to fail.
- **No new data.** No frequency list is needed for this rule. Deciding by how common each reading is (`мені` over `мены`) stays the separate, unmeasured idea in CLAUDE.md's Known issues.
- **User guides** (en/uk/ru, and bg for Windows): one paragraph under Auto-fix, if the rule ships.
