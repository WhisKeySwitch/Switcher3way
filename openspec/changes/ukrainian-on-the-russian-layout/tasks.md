# Tasks

## 1. Measure first (Windows core, runs on the Mac)

- [ ] 1.1 Add the two field cases to `TypingSimulationTests` as phrase cases typed on the Russian layout, asserting today's result (both left as typed), so the baseline is recorded before any change.
- [ ] 1.2 Add the fix row: phrases of `PrecisionRecallCorpus.Uk` typed on the Russian layout, counting exact phrases. Run it and record the figure.
- [ ] 1.3 Add the risk row: phrases of `PrecisionRecallCorpus.Ru` typed on the Russian layout, each with one Ukrainian-only word inserted, counting phrases changed. Run it and record the figure (expected 0 today).
- [ ] 1.4 Record the current damage counts and exact-phrase figures of the existing rows, from one full `dotnet test` run, as the gate's "must not move" list.

## 2. Windows core

- [ ] 2.1 `PhraseTracker.WordKind.SiblingPair(Typed, Other)`: keeps its text like `Neutral`, retro-correctable toward `Other`; never locks.
- [ ] 2.2 `NWayResolver.KeptKind(outcome, keys)`: a kept word valid only where typed → `Locked`; same text and valid in both sibling languages → `Neutral`; different renderings, both valid → `SiblingPair`; a same-text word valid only in the other sibling language (`прогулянку`) → `Locked(other)` without a layout switch. Behind `SiblingPairsFollowThePhrase`, per direction; off reproduces today's kinds exactly.
- [ ] 2.3 The correction: with Ukrainian one-language evidence and no Russian, re-render every `SiblingPair` toward Ukrainian in one replacement through the existing phrase-correction path; a later sibling pair converts through the lock.
- [ ] 2.4 Unit tests for 2.1 to 2.3, including both field cases, a Russian phrase with no Ukrainian-only word, `так` as no evidence, and the switch off.
- [ ] 2.5 `TypingSimulationTests` calls `KeptKind` instead of its own copy of the lock.

## 3. The gate

- [ ] 3.1 Run 1.2, 1.3 and 1.4 with the rule on, Ukrainian-on-Russian direction. Record every figure beside its baseline.
- [ ] 3.2 Run the mirror direction the same way (Russian typed on the Ukrainian layout, with its own fix and risk rows). Record it.
- [ ] 3.3 Decide per direction against design decision 5: ship, or abandon and leave the switch off. The maintainer decides any middle ground. If the mirror ships, add its requirement to the spec delta.

## 4. Swift core (only if 3.3 ships a direction)

- [ ] 4.1 Port 2.1 to 2.3 to `Sources/Switcher3wCore` (`WordKind.siblingPair`, `NWayResolver.keptKind`, `siblingPairsFollowThePhrase`).
- [ ] 4.2 Swift unit tests mirroring 2.4; the two field cases checked against this Mac's NSSpellChecker (are `мены`, `мені`, `лысом`, `лісом`, `прогулянку` valid where the rule needs them to be).
- [ ] 4.3 Full `swift test` run passes; record the count.

## 5. Apps

- [ ] 5.1 `Engine.cs`: the keep branch calls `KeptKind`; the correction is applied with the layout switch. Built on Windows.
- [ ] 5.2 `AppDelegate.swift`: the keep branch calls `keptKind`; the same.
- [ ] 5.3 By hand on a Mac test build: both field cases in TextEdit and a messenger, the trigger undoing a correction, and a Russian sentence with `мены` left alone.
- [ ] 5.4 By hand on a Windows test package: the same.

## 6. Records

- [ ] 6.1 User guides (en/uk/ru, bg for Windows): one paragraph under Auto-fix, if a direction ships.
- [ ] 6.2 CLAUDE.md: the measured figures, what shipped, and what was abandoned.
- [ ] 6.3 `openspec validate ukrainian-on-the-russian-layout --strict` passes.
