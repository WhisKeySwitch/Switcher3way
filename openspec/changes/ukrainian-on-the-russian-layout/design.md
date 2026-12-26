## Context

See proposal.md for the two field cases. Three facts shape the design.

- **The lock is decided in the apps, not the cores.** A word kept as "valid in the current language" becomes `locked(currentLang)` in `AppDelegate.swift` (keep branch, line 899) and `Engine.cs` (line 469), gated only by `settlesPhrase`. `TypingSimulationTests.cs` (line 197) copies the engine's version. So `так` and `мены` both lock a phrase to Russian, though both are just as real in Ukrainian.
- **Two renderings of the same keys on the Russian and Ukrainian layouts can only differ at the keys the layouts place differently:** ы/і, э/є, ъ/ї, and ё/ґ where present. `siblingLayoutPositions` already finds those positions by comparing the renderings, with no letter table. So "valid in both, renderings differ" already means "differs only at sibling keys".
- **The measurement tools exist and run on the Mac.** `TypingSimulationTests` scores whole phrases with Hunspell, including the "fumbling your own language" damage rows (39,385 and 87,843 phrases). `PrecisionRecallCorpus.Ru` and `.Uk` hold real prose. `dotnet test` runs here; the Swift suite runs with the system dictionary.

## Goals / Non-Goals

**Goals:**
- Both field cases behave as the spec says, in both ports.
- The mirror direction (Russian typed on the Ukrainian layout) behaves as its own requirement says. It is a goal, not an option: the maintainer's log suggests it is the more common miss (of 11 trigger presses on a kept word real in both languages, 8 had the Ukrainian layout active and 3 the Russian; proposal.md gives the count and its script).
- One rule in each core, used by the macOS app, the Windows app and the simulation.
- The rule is admitted by measurement, with a stated abandon condition.

**Non-Goals:**
- Deciding by how common each reading is. That needs a frequency list, and it is a separate idea (CLAUDE.md, Known issues).
- Phrases with Russian-only evidence. `та да, обломала…` stays as typed; a genuinely mixed phrase is the user's to fix with the trigger.
- Bulgarian. It shares the script, but its sibling keys and corpus were not part of either field case.

## Decisions

**1. A kept word valid in both Russian and Ukrainian does not lock the phrase.** Same text in both (`так`) is recorded as `neutral`. Different renderings, both valid (`мены`/`мені`), get a new kind, `siblingPair(typed:, other:)`. It keeps its text like `neutral` but is retro-correctable toward `other`. Words valid only where they were typed still lock as today.
*Alternative:* leave the locks alone and count one-language evidence separately for this rule only. Rejected: the phrase would then hold a Russian lock from `так` beside a Ukrainian correction, and every later rule would read it as contradictory.
*Cost:* this changes what `так`-like words do to every phrase, not only to this case. That is exactly what the damage rows must show is harmless; see decision 5.

**2. The kind is decided in the core.** A new core function takes the evaluate outcome, the typed keys and the catalog, and returns the kind for a kept word (`NWayResolver.keptKind` / `KeptKind`). The two apps and the simulation call it instead of building `locked` themselves. That removes the copy in `TypingSimulationTests` that could drift from the engine.

**3. When the rule fires.** After each word's decision, the phrase is read for one-language evidence: words locked to Ukrainian (converted or kept) and words locked to Russian. With at least one Ukrainian word and no Russian one, every `siblingPair` with `other == uk` is re-rendered to Ukrainian. That happens in one replacement, together with the current word if it is the one that settled it, through the existing phrase-correction path (erase cap, generation check, undo). The layout then switches. A sibling pair typed after that point reads as Ukrainian through the lock and converts as it comes.
The same-text Ukrainian word (`прогулянку`, `обламала`) counts as Ukrainian evidence. Today it is kept as `sameTextUncorroborated` and recorded `keptAsTypo(uk, sameText)`. It becomes `locked(uk)` as a kept word, without moving the layout itself. **One consequence, seen in the first run:** with the phrase now locked to the sibling, the next same-text word of the sibling alone is corroborated by the phrase and converts through the existing 1.6.0 rule, which moves the layout without changing any text. `очень горжусь сыном` on the Ukrainian layout switches to Russian at `горжусь`, before `сыном` is typed, so `сыном` lands right and needs no fix. That is a layout move with no sibling pair, and the gate counts it.

**4. One rule, two directions, each gated on its own.** Russian typed on the Ukrainian layout produces the same shape with the roles swapped (`сыном` lands as `сіном`, `ты` as `ті`). The rule is written once, in terms of "the active layout's language" and "its sibling", and decisions 1 to 3 read the same with uk and ru exchanged: a same-text Russian-only word (`очень`) becomes `locked(ru)` on the Ukrainian layout, and a `siblingPair` with `other == ru` goes to Russian. Each direction has its own switch and its own fix and risk rows (decision 5), and ships or is abandoned on its own numbers. Neither direction's result decides the other's. The spec delta carries both requirements; one that is abandoned is removed from the delta before archive.
*Why not one switch:* the directions face different dictionaries. Russian Hunspell and Ukrainian Hunspell accept different sets of sibling-key variants, so one direction can pass while the other converts real words.

**5. The gate, measured in `TypingSimulationTests` with each direction off and on:**
- **Must not move, for either direction:** both "fumbling your own language" damage counts (13 of 39,385, and the 30 of 87,843 of the wider run); the corpus lines; every existing exact-phrase figure.
- **Ukrainian on the Russian layout.** Fix row: phrases of `PrecisionRecallCorpus.Uk` typed on the Russian layout, exact phrases before and after. Risk row: phrases of `PrecisionRecallCorpus.Ru` typed on the Russian layout with one Ukrainian-only word inserted (a quotation, a name), phrases changed.
- **Russian on the Ukrainian layout.** Fix row: phrases of `PrecisionRecallCorpus.Ru` typed on the Ukrainian layout, exact phrases before and after. Risk row: phrases of `PrecisionRecallCorpus.Uk` typed on the Ukrainian layout with one Russian-only word inserted, phrases changed.
- **Abandon a direction** if any damage count moves with it on, or if its risk row changes more phrases than its fix row repairs. The maintainer decides any middle ground from the numbers, as for the four- and five-letter rule.

**6. A switch per direction in each core,** under `SiblingPairsFollowThePhrase` / `siblingPairsFollowThePhrase` (one flag for Ukrainian on Russian, one for Russian on Ukrainian). Both off restores today's locking and behaviour exactly; with one off, that direction behaves as today.

**7. What shipped: both directions, with two constraints the gate forced** (decided by the maintainer on 26 December 2026, from tasks 3.1 to 3.5). The rule as first written fixed nearly every target phrase in each direction and moved both damage counts, by two separate routes. A writer's own typo that happens to be a real word of the sibling (`мого` beside `много`, `дивился` beside `дивилися`) counted as sibling evidence: so a word real only in the sibling is evidence only when the typed language holds no word one edit away (`SiblingEvidenceSkipsNearMiss`, the typo guard's own test). And a sibling pair or a long shared word no longer locked the phrase, so it no longer protected it against a typo that the sibling-letter rule converts (`мой ноутбук уже стрый` → `стрій`): so every word that locked before still guards the judgement of the next word, though it is no evidence and corrections ignore it (`SiblingPairsStillProtect`, `GuardLang`). Each constraint alone still failed; together, every line outside the recovery rows equals the baseline in both directions. The price is about half the first version's gain: 269 → 307 of 341 instead of 340, and 276 → 340 of 387 instead of 382. Risk rows 1 of 387 and 3 of 341.

## Risks / Trade-offs

- [A Russian writer's typo that is a Ukrainian-only word becomes "Ukrainian evidence" and converts their real sibling-pair words] → measured by the fumble damage rows, which already type one fumble per phrase. A single changed phrase abandons the rule.
- [A Russian phrase quoting a Ukrainian word converts its `мены`, or a Ukrainian phrase quoting a Russian word converts its `сіном`] → each direction's risk row measures it, and the abandon condition covers it.
- [The two directions together make a phrase flip back and forth] → a direction fires only when the other sibling has no one-language evidence in the phrase, so at most one can fire on a given phrase. A unit test holds a phrase with evidence for both and asserts nothing moves.
- [Unlocking `так`-like words changes other rules' behaviour: the ambiguity default, the contradictory-phrase check] → decision 1's cost. It is covered by the existing exact-phrase figures, which must not move.
- [The Swift and Windows dictionaries disagree on which words are valid in both] → the Swift side is checked with its own dictionary on the two field cases. The phrase measurement is Windows-only, as for every phrase rule so far.

## Migration Plan

Ships behind the switch, on in a build only after the gate passes, in both ports. Rollback is the switch.

## Open Questions

- Whether a sibling pair under four letters (the mirror's `ті`/`ты`, `мі`/`мы`) needs the short-word lists' corroboration. Answered by the mirror's fix and risk rows, run with and without that corroboration; the Ukrainian-on-Russian field words are four letters and up.
- Whether the spec's example words are valid where the rule needs them on both dictionaries (`очень` and `горжусь` Russian-only, `сіном` and `сыном` both valid; `пахло` in both). Checked in tasks 1.1 and 4.2; an example that fails is replaced, not the rule bent to fit it. **Replaced on 26 December 2026:** the mirror examples used `очень горжусь`, both Russian-only, but under decision 7 neither is evidence, because Ukrainian holds a word one edit from each (as from `спасибо`, `только`, `здесь`, `вчера`). They became `сегодня горжусь сыном` and `сыном сегодня горжусь`; `сегодня`, `сейчас`, `всегда` and `ребенок` still count.
