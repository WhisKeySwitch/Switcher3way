## 1. Gate: measure before changing anything

The figures in the proposal are from the Store 0.10.0.0 build, by scripted keys, one run. Confirm them
on the code that will be changed, and size the rule, before any code is written.

- [x] 1.1 Baseline on a test package built from `main` (own identity, Store build stopped, debug logging on), blank Word document, scripted keys. Sentence-initial wrong-layout words, 10 at the start of a paragraph and 10 after a full stop, each with the caret under 78 characters and again past 200. Record per group: the result (`Ok` / `Mismatch` / `Unverified`), what is left on screen, and the hold's median and 90th percentile.
  **27 December 2026, test package 0.10.1.3** (built from this branch before any code change; the document cleared through Word's object model before each case, a 250-character paragraph inserted first for "past 200"). Typed `ghbdsn `, wanted `привіт `.

  | Group | Caret | Result | Left on screen | Hold median | Hold p90 |
  |---|---|---|---|---|---|
  | start of a paragraph | under 78 | `Mismatch` 10 of 10 | `Ghbdsn ` | 620 ms | 746 ms |
  | after a full stop | under 78 | `Mismatch` 10 of 10 | `… Ghbdsn ` | 634 ms | 763 ms |
  | start of a paragraph | past 200 | `Unverified` 10 of 10 | `Привіт ` | 1,568 ms | 1,635 ms |
  | after a full stop | past 200 | `Unverified` 10 of 10 | `… Привіт ` | 1,567 ms | 1,589 ms |
- [x] 1.2 Same package, same document lengths: 10 mid-sentence words, 5 ended with Enter, 5 by the manual trigger and its undo, and a three-word phrase correction that begins a sentence. Record the same.
  **27 December 2026, same package.**

  | Group | Caret | Result | Left on screen | Hold median | Hold p90 |
  |---|---|---|---|---|---|
  | mid-sentence (`test ghbdsn `) | under 78 | `Ok` 10 of 10 | `test привіт ` | 289 ms | 293 ms |
  | mid-sentence | past 200 | `Ok` 10 of 10 | `Test привіт ` | 290 ms | 292 ms |
  | first word ended with Enter | under 78 | `Ok` 5 of 5 | `привіт` | 280 ms | 284 ms |
  | first word ended with Enter | past 200 | `Ok` 5 of 5 | `Привіт` | 283 ms | 331 ms |
  | trigger three times on a first word, no space | both | `Ok`, `Ok`, `Ok` 10 of 10 | `привіт`, `привыт`, `ghbdsn` | no hold | |
  | trigger three times mid-sentence, no space | both | `Ok`, `Ok`, `Ok` 10 of 10 | `test привіт`, `test привыт`, `test ghbdsn` | no hold | |
  | phrase correction (`z p nj,j. `) beginning a sentence | under 78 | `Mismatch` 5 of 5 | `Z p nj,j. ` | 950 ms | 1,056 ms |
  | phrase correction beginning a sentence | past 200 | `Unverified` 5 of 5 | `Я з тобою ` | 1,764 ms | 1,779 ms |
  | trigger undoing an automatic first-word conversion | under 78 | `Mismatch`, `Mismatch` 3 of 3 | `Ghbdsn ` (nothing to undo) | 616 ms | |
  | trigger undoing an automatic first-word conversion | past 200 | `Unverified`, `Unverified` 3 of 3 | `Привіт `, then `Ghbdsn ` | 1,533 ms | |
  | trigger undoing an automatic mid-sentence conversion | both | `Ok`, `Ok` 6 of 6 | `test привіт `, then `test ghbdsn ` | 290 ms | |

  The trigger with no space typed never meets the capital: Word capitalises when the word ends. Word capitalised `test` only in some runs of a cleared document; that is Word's, and no result depends on it.
- [x] 1.3 Enumerate what Word changes in text as it is typed, with default settings, in English, Ukrainian and Russian proofing: for each AutoCorrect and AutoFormat-as-you-type option that is on, type a case that triggers it and record whether it changes (a) the word the user typed before the photograph, (b) the replacement as the app retypes it. Record which of those are a word-initial lowercase letter becoming a capital and which are something else.
  **27 December 2026.** Options read through Word's object model, this machine's settings (not known to be the defaults in every one): on are sentence capitals, two initial capitals, day names, Caps Lock, replace text (926 entries), quotes, symbols, fractions, ordinals, hyperlinks, bulleted and numbered lists; off are "correct keyboard setting" and plain-text emphasis. Proofing language follows the keyboard.

  *(a) What Word does to typed text, the app stopped* (one run each):

  | Typed | Word left | Kind |
  |---|---|---|
  | `hello world. second one ` | `Hello world. Second one ` | word-initial capital |
  | `see you monday ` | `see you Monday ` | word-initial capital, mid-sentence |
  | `it was i who ` | `It was I who ` | word-initial capital, a lone letter |
  | `привіт …`, `привет …`, `я и ты в ` | first letter capitalised, nothing else | word-initial capital |
  | `see HEllo there `, `це ПРивіт тут ` | `Hello`, `Привіт` | a capital lowered, second letter |
  | `we don't go ` | `We don’t go ` | apostrophe U+0027 to U+2019 |
  | `she said "hello" now ` | `“hello”`; Ukrainian `«привіт»`; Russian `“привет”` | double quotes |
  | `see teh cat ` | `See the cat ` | replace list, same length |
  | `a -- b `, `wait... now `, `a 1/2 cup `, `see (c) here `, `ok :) now ` | `–`, `…`, `½`, `©`, a symbol | replacement that changes the length |
  | `* item one `, `1. item one ` | the marker removed, a list started | text removed |
  | `the 1st time `, `a *bold* word `, `see www.example.com now ` | unchanged text | formatting only |

  *(b) What Word does to the replacement as the app retypes it, the app running* (3 runs each, both caret lengths):

  | Case | Under 78 | Past 200 | Kind |
  |---|---|---|---|
  | `hello`, first word, typed on the Russian layout | `Mismatch` 3 of 3, put back | `Unverified` 3 of 3, `Hello `, hold 1,507 to 1,556 ms | word-initial capital |
  | `monday` mid-sentence, on the Russian layout | `Mismatch` 3 of 3, put back | `Mismatch` 3 of 3, put back | word-initial capital, mid-sentence |
  | lone `i` before `hello`, on the Russian layout | `Ok` 3 of 3, `i hello ` | `Ok` 3 of 3 | Word left the `i` alone here |
  | `don't` mid-sentence, on the Russian layout | `Mismatch` 3 of 3, put back | `Mismatch` 3 of 3, put back | **apostrophe** |
  | `don't`, first word | `Mismatch` 3 of 3 | `Unverified` 3 of 3, `Don’t `, hold 1,507 to 1,614 ms | apostrophe and capital |
  | `комп'ютер` mid-sentence, on the English layout | `Mismatch` 3 of 3, put back | `Mismatch` 3 of 3, put back, hold 802 to 814 ms | **apostrophe** |
  | `комп'ютер`, first word | `Mismatch` 3 of 3 | `Unverified` 3 of 3, `Комп’ютер `, hold 1,638 to 1,712 ms | apostrophe and capital |

  So the replacement is changed in two ways, not one: a word-initial capital, and the straight apostrophe the app types (U+0027) becoming U+2019. A word with an apostrophe is not converted in Word anywhere in a sentence. Nothing else in (a) can occur inside a replacement the app types: a replacement is words of letters, apostrophes and the punctuation the user typed between them. The length-changing rows need `--`, `...`, `1/2`, `(c)` or `:)` in the replacement; none was produced by a conversion here, and they are not covered by this change. Not tried: double quotes inside a phrase correction; a rig fault typed `ю` for the full stop in the two Cyrillic sentence rows, so "after a full stop" in Cyrillic rests on the English row.
- [x] 1.4 Decide from 1.3: word-initial capitals as designed, the narrower "sentence start only", or stop because Word changes the replacement in a way a capital rule does not cover. Record the decision in `design.md`.
  **27 December 2026:** word-initial capitals as designed (`monday` shows a capital mid-sentence, so "sentence start only" would miss it), **and a second fold for the apostrophe**, which the capital rule does not cover. Not a stop: the apostrophe is one character for one character, like the capital, so the caret arithmetic and the erase count are untouched. Design decisions 1 and 5; the proposal and the spec delta say both.
- [x] 1.5 Outlook's new-message body, 5 sentence-initial and 5 mid-sentence words in a draft that is never sent, in a message addressed to nobody. Record whether it behaves as Word does. If Outlook is not installed or cannot be run without the user's mail, record that and leave it to 3.6.
  **27 December 2026: not run.** Classic Outlook and the new Outlook are both installed here and both open the user's mail; scripted typing stays out of it. Left to the hand check in 3.6.

## 2. The comparison

- [x] 2.1 `ReadBackJudge` in `Switcher3way.Core`: the comparison from design decision 1.
  `TailAsTyped` (the end of the screen that stands for what was typed, or nothing) and `AsTyped` (the screen with that end written as typed).
- [x] 2.2 Unit tests: a typed apostrophe read as U+2019 and as U+2018 (accepted); a typed letter read as an apostrophe, and U+2019 typed and read as U+0027 (not accepted); the letter after an apostrophe capitalised (`don'T`, not accepted); equal text; a capital on the first letter of the only word; on the first letter of a later word; after sentence punctuation; a lone letter (`i` read as `I`); an interior capital (not accepted); typed capital read as lowercase (not accepted); a different letter (not accepted); `ВІтаю` against `Вітаю` in both directions (not accepted); screen shorter than typed; a prefix before the typed text; Cyrillic and Latin.
  27 cases in `ReadBackJudgeTests`: 12 accepted, 14 not accepted, 1 for nothing typed.
- [x] 2.3 `TextRewriter.Verify`: use it for the photograph (`before` against `original`) and for the reading (`landed` against `wanted` or `replacement`). `wanted` is built from the photograph's own prefix. Nothing else in `Verify` changes.
  The photograph gives `shown`, the typed word as the screen has it. The reading is kept twice: `seen` (the screen, for the log) and `landed` (`AsTyped(seen, replacement)`, for the comparisons). A debug line says when the two differ.
- [x] 2.4 Check every other ordinal comparison in `Verify` and `ReadBackJudge` that takes `original` or `replacement` (`SameTail`, `IsPassing`, `oldTextSurvived`, the repair): for each, record whether it can see a capitalised word and what it then does. Change only what a test or a measurement shows is wrong.
  - `SameTail(before, landed)` ("the reader shows what it showed before"): both sides are the screen. Unchanged.
  - `IsPassing(landed, prefix, original, replacement)`: its states are compared with the screen, so it now takes `shown` in place of `original`. With the buffer's lowercase word, a half-erased `Ghbds` was not recognised as a moment of the rewrite.
  - `oldTextSurvived`, the text branch (`landed.EndsWith(original + replacement)`): now `shown + replacement`. Measured in 3.3: on the unchanged build, a replacement beside a capitalised original in a long field was reported `Ok`.
  - The repair types `original`, what the user typed. Unchanged: the application capitalises it again, as it did the first time.
  - No comparison of screen text with typed text exists outside `Verify` (searched `Switcher3way.App`).
- [x] 2.5 `dotnet test`: the full suite, the total in the output. Both flavours build with 0 warnings.
  27 December 2026: `Passed!  - Failed: 0, Passed: 413, Skipped: 0, Total: 413` (386 before, 27 new). Unpackaged and packaged Release builds: 0 warnings, 0 errors each.

## 3. Measure after

- [x] 3.1 Rerun 1.1 on a test package with the change, and the (b) table of 1.3. Every sentence-initial word `Ok`, converted and left with Word's capital, at both document lengths; `monday`, `don't` and `комп'ютер` converted and left as Word shows them.
  **27 December 2026, test package 0.10.1.4** (this branch with the change), same rig, same document lengths.

  | Group | Caret | Before | After | Left on screen |
  |---|---|---|---|---|
  | first word, start of a paragraph | under 78 | `Mismatch` 10 of 10 | `Ok` 10 of 10 | `Привіт ` |
  | first word, after a full stop | under 78 | `Mismatch` 10 of 10 | `Ok` 10 of 10 | `… Привіт ` |
  | first word, start of a paragraph | past 200 | `Unverified` 10 of 10 | `Ok` 10 of 10 | `Привіт ` |
  | first word, after a full stop | past 200 | `Unverified` 10 of 10 | `Ok` 10 of 10 | `… Привіт ` |
  | `hello`, first word, on the Russian layout | both | `Mismatch` 3, `Unverified` 3 | `Ok` 6 of 6 | `Hello ` |
  | `monday` mid-sentence | both | `Mismatch` 6 of 6 | `Ok` 6 of 6 | `тест Monday ` |
  | `don't` mid-sentence | both | `Mismatch` 6 of 6 | `Ok` 6 of 6 | `тест don’t ` |
  | `don't`, first word | both | `Mismatch` 3, `Unverified` 3 | `Ok` 6 of 6 | `Don’t ` |
  | `комп'ютер` mid-sentence | both | `Mismatch` 6 of 6 | `Ok` 6 of 6 | `test комп’ютер ` |
  | `комп'ютер`, first word | both | `Mismatch` 3, `Unverified` 3 | `Ok` 6 of 6 | `Комп’ютер ` |
  | lone `i` before `hello` | both | `Ok` 6 of 6 | `Ok` 6 of 6 | `i hello ` |
- [x] 3.2 The hold for those words: median and 90th percentile beside the baseline. **Abandon condition:** if the 90th percentile is above 400 ms at either length, stop and reopen the design.
  **Not met.** Sentence-initial `ghbdsn `, 10 per group:

  | Group | Caret | Before, median / p90 | After, median / p90 |
  |---|---|---|---|
  | start of a paragraph | under 78 | 620 / 746 ms | 292 / 304 ms |
  | after a full stop | under 78 | 634 / 763 ms | 288 / 291 ms |
  | start of a paragraph | past 200 | 1,568 / 1,635 ms | 290 / 291 ms |
  | after a full stop | past 200 | 1,567 / 1,589 ms | 289 / 290 ms |

  The other single words held 251 to 395 ms after the change (`комп'ютер`, nine letters, 379 to 395). A layout hotkey pressed during the hold was not timed again; it waits for the hold, which is now this long.
- [x] 3.3 What must still fail: the two constructed failures from 0.8.1 (the replacement beside the original; the replacement never arriving) are still `Mismatch`, in a plain test window and on the heavy test page. A two-capitals correction in Word (`FixTwoCapitals` on) is verified as before.
  **27 December 2026.** The 0.8.1 pages were not kept; rebuilt as one local page in a throwaway Edge profile whose textarea can ignore the 7 Backspaces (the new text lands beside the old), ignore the 7 insertions (it never arrives), and capitalise a sentence's first word when it ends, as Word does. Field preset to `Другий. `, with 250 characters before it for "past 200"; `ghbdsn ` typed; 2 runs per row; the same page on 0.10.1.3 (before) and 0.10.1.4 (after). **Not run: a plain test window, and the heavy page**, which no longer exists.

  | Fault | Page capitalises | Caret | Before | After |
  |---|---|---|---|---|
  | none | no | both | `Ok` 4 of 4 | `Ok` 4 of 4 |
  | beside | no | both | `Mismatch` 4 of 4, removed what it inserted | the same |
  | never arrives | no | under 78 | `Mismatch` 2 of 2, repaired back | the same |
  | never arrives | no | past 200 | `Mismatch` 2 of 2, half done, not repaired | the same |
  | none | yes | under 78 | `Mismatch` 2 of 2, put back | `Ok` 2 of 2, `Привіт ` |
  | none | yes | past 200 | `Unverified` 2 of 2 | `Ok` 2 of 2 |
  | beside | yes | under 78 | `Mismatch` 2 of 2 | `Mismatch` 2 of 2 |
  | beside | yes | past 200 | **`Ok` 2 of 2, field `Ghbdsn привіт `** | `Mismatch` 2 of 2, removed what it inserted |
  | never arrives | yes | under 78 | `Mismatch` 2 of 2 | `Mismatch` 2 of 2 |
  | never arrives | yes | past 200 | **`Unverified` 2 of 2, the word gone** | `Mismatch` 2 of 2, half done, not repaired |

  So on a target that capitalises, where the caret cannot be counted, the unchanged build passed the replacement beside the original as a success and counted a replacement that never arrived as applied. Both are caught now, because the photograph is recognised.

  Two capitals in Word (`FixTwoCapitals` on in this machine's settings), 3 runs per row, both caret lengths, after the change only: `DSnf. ` on the English layout, first word and mid-sentence, `Ok` 12 of 12, `Вітаю `; the same keys on the Ukrainian layout, `Ok` 12 of 12, `Вітаю `. Word lowers the second capital itself when the word ends, so in Word this correction cannot be seen to fail; what keeps it verified elsewhere is the unit tests (`ВІтаю` against `Вітаю`, both ways).
- [x] 3.4 Rerun 1.2 with the change: nothing that was `Ok` has changed, the trigger's undo of a sentence-initial conversion returns the typed text and the layout, and the phrase correction lands whole.
  **27 December 2026, 0.10.1.4.** Mid-sentence `Ok` 20 of 20 (289 and 292 ms median); first word ended with Enter `Ok` 10 of 10; the trigger three times with no space `Ok`, `Ok`, `Ok` 20 of 20, ending on `ghbdsn`; the phrase correction that begins a sentence `Ok` 10 of 10, `Я з тобою `, hold 450 and 447 ms median (was `Mismatch` at 950 and `Unverified` at 1,764); the trigger undoing an automatic first-word conversion `Ok`, `Ok` 6 of 6, `Привіт ` then `Ghbdsn ` (Word capitalises the restored word; was `Mismatch` or 1,533 ms); undoing a mid-sentence one `Ok`, `Ok` 6 of 6. **The layout after an undo was not read**, only the text.
- [x] 3.5 Notepad 27 of 27 (Enter) and the browser pages (plain, rich-text, the heavy page) as for 0.10.0: no result changes.
  **27 December 2026, 0.10.1.4:** Notepad Enter 27 of 27; the plain Edge page (Enter) 16 of 16; lone letters across a lock 3 of 3; sibling pairs 5 of 5. A rich-text (`contenteditable`) box in Edge: 9 of 10 `Ok` over five cases twice. **Not run:** the heavy page (not kept), and Tab, whose switch is off in this machine's settings (the two Tab suites left the words as typed, which is what "off" does).
  **The one rich-text `Mismatch` is not this change, and is open.** `test lhe;t `: both readings showed `друже ` exactly, and the caret count was one more than expected, because the photograph had been taken before the reader showed the space the user typed (it read `…test lhe;t`, caret 37). The conversion was put back. The text comparison passed, so the code changed here did not decide it; the same path exists in 0.10.0. Seen once in 10; its rate on the unchanged build was not measured.
- [x] 3.6 By hand, by the user, in a real Word document of several paragraphs: wrong-layout words at the start of sentences and mid-sentence, the trigger, and Ctrl+Shift straight after a conversion. Outlook if 1.5 could not be run.
  **27 December 2026, by hand, on the user's word:** test package 0.10.1.4 (debug logging off, the Store build stopped), in Word. Asked for: wrong-layout words at the start of sentences and mid-sentence, a word with an apostrophe, the trigger, and Ctrl+Shift straight after a conversion, in a document of several paragraphs. Reported: all worked. No log was kept, so nothing on disk backs it, and which of the listed cases were typed is not recorded. **Outlook was not reported and stays not run.**

## 4. Records and release

- [x] 4.1 `CLAUDE.md`: a Current state entry with the review, what was measured before and after, what was not run; and the rewrite bullet in the Windows section gains "an application can change what was typed".
- [x] 4.2 `windows/whats-new.md` in four languages and the listing file, for the version that carries it.
  27 December 2026: folded into 0.10.1, which was built on 26 December and never submitted. One bullet added first in each language; 831, 903, 948 and 889 characters (limit 1,500). `listing-data.csv` regenerated; localization complete for en, uk, ru, bg. Store package rebuilt from this tree and read back as 0.10.1.0. The uk, ru and bg wording is unread by anyone else.
- [x] 4.3 `openspec validate accept-word-capitalising-the-rewrite --strict` passes.
- [x] 4.4 A reply to the Store review, drafted for the user to post once the build is live.
  Drafted in Russian on 27 December 2026 and handed to the user in the session; not kept in the repository. It names no version. Not posted.
