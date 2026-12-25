# Tasks

## 1. Measure first (Windows core, runs on the Mac)

- [ ] 1.1 Add the two field cases (Russian layout) and the spec's mirror examples (Ukrainian layout: `очень горжусь сыном`, `сыном очень горжусь`, `пахло сіном`) to `TypingSimulationTests` as phrase cases asserting today's result, so the baseline is recorded before any change. Check each example word against Hunspell for the validity the spec assumes; replace any example that fails.
- [ ] 1.2 Add the fix row: phrases of `PrecisionRecallCorpus.Uk` typed on the Russian layout, counting exact phrases. Run it and record the figure.
- [ ] 1.3 Add the risk row: phrases of `PrecisionRecallCorpus.Ru` typed on the Russian layout, each with one Ukrainian-only word inserted, counting phrases changed. Run it and record the figure (expected 0 today).
- [ ] 1.3a Add the mirror's fix row: phrases of `PrecisionRecallCorpus.Ru` typed on the Ukrainian layout, counting exact phrases. Run it and record the figure.
- [ ] 1.3b Add the mirror's risk row: phrases of `PrecisionRecallCorpus.Uk` typed on the Ukrainian layout, each with one Russian-only word inserted, counting phrases changed. Run it and record the figure (expected 0 today).
- [ ] 1.4 Record the current damage counts and exact-phrase figures of the existing rows, from one full `dotnet test` run, as the gate's "must not move" list.

## 2. Windows core

- [ ] 2.1 `PhraseTracker.WordKind.SiblingPair(Typed, Other)`: keeps its text like `Neutral`, retro-correctable toward `Other`; never locks.
- [ ] 2.2 `NWayResolver.KeptKind(outcome, keys)`: a kept word valid only where typed → `Locked`; same text and valid in both sibling languages → `Neutral`; different renderings, both valid → `SiblingPair`; a same-text word valid only in the other sibling language (`прогулянку`) → `Locked(other)` without a layout switch. Written once for both directions (the active layout's language and its sibling), behind one flag per direction; both off reproduces today's kinds exactly.
- [ ] 2.3 The correction: with one-language evidence for one sibling and none for the other, re-render every `SiblingPair` toward that sibling in one replacement through the existing phrase-correction path; a later sibling pair converts through the lock. Both directions.
- [ ] 2.4 Unit tests for 2.1 to 2.3, including both field cases, the mirror examples, a Russian phrase with no Ukrainian-only word, a Ukrainian phrase with no Russian-only word, a phrase with evidence for both (nothing moves), `так` as no evidence, and each direction's switch off on its own.
- [ ] 2.5 `TypingSimulationTests` calls `KeptKind` instead of its own copy of the lock.

## 3. The gate

- [ ] 3.1 Run 1.2, 1.3 and 1.4 with the rule on, Ukrainian-on-Russian direction. Record every figure beside its baseline.
- [ ] 3.2 Run 1.3a, 1.3b and 1.4 with the rule on, Russian-on-Ukrainian direction, with and without short-word corroboration for pairs under four letters. Record every figure beside its baseline.
- [ ] 3.3 Decide per direction against design decision 5: ship, or abandon and leave that direction's switch off. The maintainer decides any middle ground. Remove an abandoned direction's requirement from the spec delta.

## 4. Swift core (only if 3.3 ships a direction)

- [ ] 4.1 Port 2.1 to 2.3 to `Sources/Switcher3wCore` (`WordKind.siblingPair`, `NWayResolver.keptKind`, `siblingPairsFollowThePhrase`).
- [ ] 4.2 Swift unit tests mirroring 2.4; the two field cases checked against this Mac's NSSpellChecker (are `мены`, `мені`, `лысом`, `лісом`, `прогулянку` valid where the rule needs them to be).
- [ ] 4.3 Full `swift test` run passes; record the count.

## 5. Apps

- [ ] 5.1 `Engine.cs`: the keep branch calls `KeptKind`; the correction is applied with the layout switch. Built on Windows.
- [ ] 5.2 `AppDelegate.swift`: the keep branch calls `keptKind`; the same.
- [ ] 5.3 By hand on a Mac test build: both field cases and the mirror examples in TextEdit and a messenger, the trigger undoing a correction in each direction, a Russian sentence with `мены` left alone, and a Ukrainian sentence with `сіном` left alone.
- [ ] 5.4 By hand on a Windows test package: the same.

## 6. Records

- [ ] 6.1 User guides (en/uk/ru, bg for Windows): one paragraph under Auto-fix, if a direction ships.
- [ ] 6.2 CLAUDE.md: the measured figures, what shipped, and what was abandoned.
- [ ] 6.3 `openspec validate ukrainian-on-the-russian-layout --strict` passes.
