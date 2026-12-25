# Tasks

## 1. Measure first (Windows core, runs on the Mac)

- [x] 1.1 Add the two field cases (Russian layout) and the spec's mirror examples (Ukrainian layout: `очень горжусь сыном`, `сыном очень горжусь`, `пахло сіном`) to `TypingSimulationTests` as phrase cases asserting today's result, so the baseline is recorded before any change. Check each example word against Hunspell for the validity the spec assumes; replace any example that fails.
  25 December 2026, `TypingSimulationTests.Sibling_pairs_baseline` (SIBLING FIELD / WORD lines). **Printed, not asserted**: asserting today's wrong result would fail the moment the rule is switched on; the rule's own tests (2.4) assert the wanted result. Today all five are left as typed with 0 layout switches: `так обламала мены прогулянку лысом`, `та да обломала мены прогулянку лысом`, `очень горжусь сіном`, `сіном очень горжусь`, `пахло сіном`. Every example word has the validity the spec assumes under Hunspell: `мені`, `лісом`, `прогулянку`, `обламала`, `сіном` uk only; `мены`, `лысом`, `обломала`, `да`, `очень`, `горжусь`, `сыном` ru only; `так`, `та`, `пахло` both. None needed replacing.
- [x] 1.2 Add the fix row: phrases of `PrecisionRecallCorpus.Uk` typed on the Russian layout, counting exact phrases. Run it and record the figure.
  SIBLING FIX uk typed on ru: **269/341 phrases exact**, 82/2,046 words wrong, 253 layout switches. 29 of the 72 failed phrases hold a sibling pair, and 29 of the wrong words are sibling pairs: that is the most this direction can gain. The corpus holds 6 distinct sibling pairs typed this way (`мены/мені`, `роботы/роботі`, `сестры/сестрі`…) and 114 words spelled the same and real only in Ukrainian (SIBLING REACH).
- [x] 1.3 Add the risk row: phrases of `PrecisionRecallCorpus.Ru` typed on the Russian layout, each with one Ukrainian-only word inserted, counting phrases changed. Run it and record the figure (expected 0 today).
  SIBLING RISK ru on ru with one uk-only word inserted (104 candidates, one per phrase at a rotating position): **0/387 phrases changed**, 0 layout switches.
- [x] 1.3a Add the mirror's fix row: phrases of `PrecisionRecallCorpus.Ru` typed on the Ukrainian layout, counting exact phrases. Run it and record the figure.
  SIBLING FIX ru typed on uk: **276/387 phrases exact**, 154/2,322 words wrong, 139 layout switches. 84 of the 111 failed phrases hold a sibling pair, and 91 of the wrong words are sibling pairs: the mirror direction has about three times the reach, as the field log suggested. 12 distinct pairs (`бістро/быстро`, `новій/новый`, `біло/было`, `мі/мы`, `сін/сын`…), 186 words spelled the same and real only in Russian. Two of the pairs are under four letters (`мі`, `сін`): the open question on short pairs is live.
- [x] 1.3b Add the mirror's risk row: phrases of `PrecisionRecallCorpus.Uk` typed on the Ukrainian layout, each with one Russian-only word inserted, counting phrases changed. Run it and record the figure (expected 0 today).
  SIBLING RISK uk on uk with one ru-only word inserted (173 candidates): **0/341 phrases changed**, 0 layout switches.
- [x] 1.4 Record the current damage counts and exact-phrase figures of the existing rows, from one full `dotnet test` run, as the gate's "must not move" list.
  One full run, 25 December 2026: `Total tests: 374`, `Passed: 374` (373 on main plus the baseline test). Every measured figure of that run is in `measurements/baseline.txt`, which is the gate's "must not move" list. The two damage counts named in design decision 5 read as stated: LONE on 6/12,271 + 3/18,820 + 4/8,294 = 13 of 39,385; CARRY on 8/30,309 + 14/35,498 + 8/22,036 = 30 of 87,843.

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
