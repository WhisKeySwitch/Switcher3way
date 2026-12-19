# Tasks

## 1. The winning decision is logged

- [x] 1.1 In `NWayResolver.evaluate`, write `nway: win → <lang> [dump]` at the final single-winner return when the same-text line was not written. Confirm by reading every `return .convert` and `return .rescued` that each is now preceded by a line with the dump. Done: all four `return .convert`/`.rescued` sites now have a line with the dump before them.
- [x] 1.2 Test with a capturing `CoreLog`: a plain single-winner conversion produces exactly one `nway:` line and it holds the renderings; a same-text conversion still produces one, not two. Done for the single-winner case (`testAnOrdinaryWinWritesOneLineWithTheRenderings`). The same-text case has no test of its own: the two lines are the branches of one `if`/`else`.
- [x] 1.3 Check the Windows port: does `Engine` or `NWayResolver.cs` log the renderings when a word wins outright? Record the answer here. If it does not, write that down as a follow-up; do not change Windows in this change. Checked: Windows already logs it. `Engine.cs` writes `auto: "<typed>" -> "<converted>" [lang] via … : <result>` for every applied conversion. Nothing to follow up.

## 2. Same-text candidates follow the ones that change the screen

- [x] 2.1 In `manualPlan`, before promotion, stable-partition the candidates: text different from `original` first, text equal to it after. Update the comment above the de-duplication, which calls the step "the price of being able to reach it". Done as `NWayResolver.visibleChangesFirst`.
- [x] 2.2 Tests in `ManualPlanTests`: `п1` on uk with order en, uk, ru gives en then ru; a Russian-only word on the uk layout still leads with ru; the uk/ru ambiguous case still follows the preference; three same-text and different-text candidates keep rotation order within each group. Done: three new cases; the ambiguous-preference case is the existing `testAmbiguousWordFollowsThePreference`, unchanged and passing.
- [x] 2.3 Read every existing `ManualPlanTests` case that fails after 2.1 and decide each on its merits. A case that asserted the old order for a no-evidence token changes; a case that fails for any other reason is a finding. None failed. The existing rotation-order cases all type on the English layout, where every candidate changes the screen.
- [x] 2.4 Apply the same ordering to the selection steps in `TextConverter`. Share the function if it can live in the core; otherwise repeat the rule and add a test that would fail if the two drift. Shared: `TextConverter.buildSelectionSteps` calls the same core function. The call itself is in the app target and has no test; only the function is tested.
- [x] 2.5 Test that an automatic conversion still seeds its cycle with the applied step first. Covered by the existing winner-first cases (`testDictionaryWinnerIsOfferedFirst`, `testASameTextStepTheEvidencePointsAtStillLeads`): the seed is `manualPlan`, whose first step is the promoted winner. No test drives `AppDelegate` itself.

## 3. Verify and record

- [x] 3.1 `swift test`, and state the count and failures as printed. 199 tests, 1 skipped, 0 failures (2026-12-10).
- [ ] 3.2 In the installed app, with debug logging on: type `п1` on the Ukrainian layout in TextEdit and tap the trigger once; the text reads `g1` and the log shows English first. Tap again: layout Russian, text `п1`. Tap again: restored.
- [x] 3.3 In the installed app: convert one ordinary wrong-layout word automatically and find its `nway: win` line. **Found in the installed app's log (46 `nway: win` lines by 19 December 2026).** For example, 2026-12-18 09:31:01 in VS Code: `nway: win → uk [en:'dsluer' ru:'выдгук' uk:'відгук' VALID]`, then `auto: convert 6 keys (+1 sp) → com.apple.keylayout.Ukrainian-PC`.
- [x] 3.4 `docs/user-guide.md`, `.uk.md`, `.ru.md`: change the trigger section only if it states the cycle order. No change made. The guides do not state the order this change touches. Found while reading: the section "When two layouts spell a word the same way" says such a word gets one cycle step, not two; the code and the spec have offered two since 1.5.2. That is an older inaccuracy and is left for a decision.
- [x] 3.5 `CLAUDE.md`: correct "the log never records which key was pressed" to say what the log does hold (rendered words, debug flag on, after the password guard), and add this change under Current state. Done.
- [x] 3.6 `openspec validate explain-wins-and-skip-unchanged-cycle-steps`. Valid, one warning about the length of the logging requirement.
