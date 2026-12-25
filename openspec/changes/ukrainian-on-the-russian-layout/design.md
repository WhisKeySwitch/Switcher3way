## Context

See proposal.md for the two field cases. Three facts shape the design.

- **The lock is decided in the apps, not the cores.** A word kept as "valid in the current language" becomes `locked(currentLang)` in `AppDelegate.swift` (keep branch, line 899) and `Engine.cs` (line 469), gated only by `settlesPhrase`. `TypingSimulationTests.cs` (line 197) copies the engine's version. So `так` and `мены` both lock a phrase to Russian, though both are just as real in Ukrainian.
- **Two renderings of the same keys on the Russian and Ukrainian layouts can only differ at the keys the layouts place differently:** ы/і, э/є, ъ/ї, and ё/ґ where present. `siblingLayoutPositions` already finds those positions by comparing the renderings, with no letter table. So "valid in both, renderings differ" already means "differs only at sibling keys".
- **The measurement tools exist and run on the Mac.** `TypingSimulationTests` scores whole phrases with Hunspell, including the "fumbling your own language" damage rows (39,385 and 87,843 phrases). `PrecisionRecallCorpus.Ru` and `.Uk` hold real prose. `dotnet test` runs here; the Swift suite runs with the system dictionary.

## Goals / Non-Goals

**Goals:**
- Both field cases behave as the spec says, in both ports.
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
The same-text Ukrainian word (`прогулянку`) counts as Ukrainian evidence. Today it is kept as `sameTextUncorroborated` and recorded `neutral`. It becomes `locked(uk)` as a kept word, without moving the layout itself; the layout moves only when there is a sibling pair to convert.

**4. The mirror direction is measured, not assumed.** Russian typed on the Ukrainian layout produces the same shape (`ты` lands as `ті`), with the roles swapped. The rule is written symmetrically, behind a per-direction switch. A direction ships only if it passes decision 5's gate. The spec above covers Ukrainian on the Russian layout only, and a second requirement is added if the mirror passes.

**5. The gate, measured in `TypingSimulationTests` with the rule off and on:**
- **Must not move:** both "fumbling your own language" damage counts (13 of 39,385, and the 30 of 87,843 of the wider run); the corpus lines; every existing exact-phrase figure.
- **New row, the risk:** phrases of `PrecisionRecallCorpus.Ru` typed on the Russian layout with one Ukrainian-only word inserted (a quotation, a name). Report how many phrases change.
- **New row, the fix:** phrases of `PrecisionRecallCorpus.Uk` typed on the Russian layout. Report exact phrases before and after.
- **Abandon** if any damage count moves, or if the Russian-with-a-Ukrainian-word row changes more phrases than the fix row repairs. The maintainer decides any middle ground from the numbers, as for the four- and five-letter rule.

**6. A switch in each core,** `SiblingPairsFollowThePhrase` / `siblingPairsFollowThePhrase`, restores today's locking and behaviour exactly when off.

## Risks / Trade-offs

- [A Russian writer's typo that is a Ukrainian-only word becomes "Ukrainian evidence" and converts their real sibling-pair words] → measured by the fumble damage rows, which already type one fumble per phrase. A single changed phrase abandons the rule.
- [A Russian phrase quoting a Ukrainian word converts its `мены`] → the new risk row measures it, and the abandon condition covers it.
- [Unlocking `так`-like words changes other rules' behaviour: the ambiguity default, the contradictory-phrase check] → decision 1's cost. It is covered by the existing exact-phrase figures, which must not move.
- [The Swift and Windows dictionaries disagree on which words are valid in both] → the Swift side is checked with its own dictionary on the two field cases. The phrase measurement is Windows-only, as for every phrase rule so far.

## Migration Plan

Ships behind the switch, on in a build only after the gate passes, in both ports. Rollback is the switch.

## Open Questions

- Whether a sibling pair under four letters (the mirror's `ті`/`ты`) needs the short-word lists' corroboration. Answered by the mirror's measurement; it does not affect the Ukrainian-on-Russian direction, whose field words are four letters and up.
