# Tasks

## 1. Measure first

- [x] 1.1 Windows corpus, before any change: add a set of phrases that open with held words reading uk/ru and continue with a shared word (`бути з тобою`, and at least 40 more built from the short-word lists and the existing corpus), typed on the English layout. Record how many come out exact today. Expect close to none. Done differently: no hand-built phrase list. The measurement is every six-word window of the uk, ru and en corpora typed on each wrong layout (`Held_words_follow_an_ambiguous_conversion`), which is larger and not chosen by me. Before: uk on en 318/341 exact, ru on en 340/387.
- [x] 1.2 Record today's numbers for the gates this must not move: fumble-first phrases changed (0 of 8,516), mangled paragraphs (0), uk typos (1/1399), en typos (1/1049), short typos (0/403), the 22 corpus lines. Recorded by the same test with the switch off, and widened: one fumble at **any** position of the window, every word of three letters or more (the existing run fumbles only the first word, six letters and up). Off: uk 8/30,309 phrases changed, ru 14/35,498, en 8/22,036. These are existing damage this run exposes, not caused by this change; see the note at the end.

## 2. The cores

- [x] 2.1 Swift `PhraseTracker`: a held word's record keeps the languages it read as. Update `AppDelegate.handleHeldWord` to pass them. Done: `PhraseWord.heldReads`, passed from `handleHeldWord`.
- [x] 2.2 Swift `PhraseTracker.correction`: the agreement mode described in the design, behind `carriesHeldWordsWithAmbiguous`. Done as a separate function, `heldCorrection(toLang:layoutID:)`, sharing the segment assembly with `correction`. Clearer than a mode flag on a function three callers already use.
- [x] 2.3 Swift tests: the field sentence; the barrier case; no lock afterwards and a later single winner re-renders the run; locked-to-English gives nil; a previously defaulted word is not touched. Done: six cases in `PhraseTrackerTests`.
- [x] 2.4 C# `PhraseTracker`: the same two changes and the same tests. Done: `BuildHeldCorrection`, three cases in `PhraseTrackerTests.cs`. Found while porting: the assembly step was dropping `HeldReads` from words it reproduced verbatim; fixed before the measurement was run.

## 3. The apps and the simulation

- [x] 3.1 `TypingSimulationTests.Session`: the ambiguous step asks for the correction, exactly as the engine will. Done.
- [x] 3.2 Rerun 1.1 and 1.2 with the switch off and on, and write both sets of numbers here. **If any gate in 1.2 moves, stop**: leave the switch off, record the numbers and the phrases that moved, and do not do 3.3 to 4.3. **No gate moved.**

  | | off | on |
  |---|---|---|
  | uk typed on en, phrases exact | 318/341 | 340/341 |
  | uk typed on en, words wrong | 25/2046 | 1/2046 |
  | ru typed on en, phrases exact | 340/387 | 345/387 |
  | ru typed on en, words wrong | 61/2322 | 53/2322 |
  | uk on ru, ru on uk, en on uk, en on ru | 269, 276, 334, 334 | identical |
  | damage uk / ru / en (one fumble anywhere) | 8 / 14 / 8 | 8 / 14 / 8 |
  | rule fired during the damage runs | 0 | 0 of 87,843 phrases |

  The rule fired 22 times in the uk recovery run and 11 in the ru one. It never fired on a writer typing their own language on their own layout with a fumble, which is why damage cannot move. The existing asserting gates pass unchanged (`Fumbling_your_own_language_changes_nothing`, `Typing_a_paragraph_in_the_wrong_layout_still_recovers`, the precision and recall suite): 357 Windows core tests, 0 failures.
- [x] 3.3 `AppDelegate`: the `.ambiguous` path applies word and correction as one rewrite, single-step cycle, log line `auto: ambiguous → <lang> (…) + held words (N word(s), erase M)`. Done. The log line is the existing conversion line with `+ held words (N word(s), erase M)` in place of `+ phrase correction`.
- [x] 3.4 `Engine.cs`: the same on `Outcome.Ambiguous`. Cannot be built on the Mac; compile-check what can be isolated and leave the build for the Windows machine. Written, **not compiled**: `Engine.cs` cannot be built on the Mac. `ApplyCorrection` gained an optional word kind so the ambiguous word is filed as defaulted, not locked. Build and run it on the Windows machine. **Built on Windows, 17 December 2026** (0.9.0 packages; 0 errors).

## 4. Verify and record

- [x] 4.1 `swift test` and the Windows core suite; counts and failures as printed. `swift test`: 205 tests, 1 skipped, 0 failures in two of three runs; the third had one failure, `BulgarianTests.testCanariesHoldAgainstTheRealSpellChecker` ("bg rejects its canary здравей"), which asks the real macOS spelling service and is the intermittent failure seen before without a name. Windows core: 357 passed, 0 failed.
- [ ] 4.2 Installed Mac app, debug logging on, TextEdit and Telegram: `,enb p nj,j.` on the English layout reads `бути з тобою`; one trigger tap restores all three words and the English layout.
- [ ] 4.3 Windows, packaged build, Notepad and a browser rich-text box: the same sentence. Part done, 17 December 2026: Developer-signed sideload 0.9.0, scripted keys into a plain Tk text window, `,enb p nj,j. ` read `бути з тобою `. That window exposes no readable text, so the rewrite was `Unverified`. Notepad and a rich-text box: not tried.
- [ ] 4.4 User guides (en/uk/ru) if the shared-word paragraph needs it; `CLAUDE.md` Current state with the measured numbers.
- [x] 4.5 `openspec validate carry-held-words-with-an-ambiguous-conversion`. Valid, one length warning.

## Found on the way

- **The wider damage run shows existing false conversions**, with this change off and on alike: 30 of 87,843 phrases with one fumble are changed today. Examples: `рукую` → `here.`, `пшиу` → `gibe`, `учше` → `exit`, `ifne` → `шату`, and `day my nmae is helen and` → `day my тьфу ші рудут фтв`, where one fumble takes the layout and the rest of the sentence with it. The existing gate fumbles only the first word and only at six letters or more, and reads 0. Not addressed here; it deserves its own change.
- **A five-letter ambiguous word converts on its own**, where a five-letter single winner is held. Noted in the design; unchanged.
- **The intermittent Swift failure has a name now**: the Bulgarian canary against the live spelling service. It is the same unreliability the uk quarantine episodes in the field logs show.
- **A test race, fixed here.** The measurements flip `PhraseTracker`'s static switches while xUnit runs other classes in parallel. The first full run after adding the C# tracker tests failed two of them for that reason; the older `RevisitsKeptTypos` switch had the same exposure and had not been caught. `PhraseTrackerTests` and `TypingSimulationTests` now share a collection. Three full runs since: 357 passed each time.
