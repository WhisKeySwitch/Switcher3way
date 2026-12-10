## Context

The evidence is one user's mail thread of 8 and 9 December 2026: logs from a work machine (0.7.3 until 9 December about 10:40, then 0.8.0) and a home machine (version not recorded), his `settings.json`, and screen recordings. The attachments are not in the repository, because the logs contain what he typed. The lines that matter are quoted here.

His settings: trigger Pause/Break, `FixTwoCapitals` on, ambiguous language uk, **`NeverConvertWords` empty**, layouts en + uk + ru.

Rewrites on the work machine on 8 and 9 December: 51 `Ok`, 2 `Unverified`, 0 `Mismatch`. The 0.7.3 fixes hold there. The home machine is where the mismatches are.

### The six findings

**1. `шт` → `in`.** On 0.8.0:

```
auto: "шт" reads as in [en] — too short to act on, waiting for the phrase
auto: "шт" has no vowel in uk, settling -> [en]
auto: 1 short words agree -> [en] "in" via Primary : Ok
```

`NWayResolver.HeldWordSettlesAlone` lets a lone held word convert when it has no vowel of the typed language. Across the two work-machine logs it fired 27 times: `шт` 22 times, every one wrong, and `fkt`, `'nj` (twice each) and `,slf?`, all right. The rule was admitted on a fixture of 76 legitimate vowel-less abbreviations reading 0; `шт` was not in the fixture. It is also deliberately excluded from the short-word allow-lists (`ShortWordReview.mirrors`: `"шт": "in"`), so that `in` typed on a Cyrillic layout is not kept as a word. Both facts together are the defect.

Enumerated on the Mac: the rule can convert exactly 117 strings per language (every listed English short word whose uk/ru rendering has no vowel). The real abbreviations among them are `шт` (штук), `гл` (глава, главный) and `фт` (фут). `см` is already protected as a listed word.

**2. The exception list.** `Engine`'s held-run settlement (`SettleHeldRun`) never calls `_settings.IsNeverConvert`. The user asked "how do I prevent this?"; today he cannot.

**3. `Microsoft` un-rescued.** On 0.7.3, and the code is the same in 0.8.0:

```
auto: rescue -> [en] — no dictionary knows "Ьшскщіщае", but only en fits its shape
auto: "Ьшскщіщае" -> "Microsoft" [en] via Primary : Ok
auto: phrase -> [uk] "Ьшскщіщае Store була" via Primary : Ok
```

A rescued word is recorded as `WordKind.Defaulted(lang)` so that the phrase can overrule weak evidence. `PhraseTracker.BuildCorrection` re-renders every defaulted word of another language, without asking whether the result is a word. macOS shares this.

**4. Mismatch after a line break.** Home machine, Chrome, a multi-line description field with text on the line above:

```
rewrite: MISMATCH — wanted "Стан ", landed " ⏎Cnf"
rewrite: repaired back to "Cnfy "
rewrite: MISMATCH — wanted "Стан, ", landed " ⏎Cnfy"
rewrite: repaired back to "Cnfy? "
rewrite: unverified — the read-back shows " ajnj" before and after, not what was typed
rewrite: MISMATCH — wanted "фото. ", landed "f ajnj"
rewrite: repaired back to "ajnj/ "
```

(`⏎` stands for the line break in the log.) In each mismatch the text read back is the old text shifted by two characters: `" ⏎Cnf"` where the box held `…⏎Cnfy `, `"f ajnj"` where it held `…yf ajnj/ `. **Hypothesis, not confirmed:** the reader's caret offset and the text it slices disagree by the line break (one counts it as two characters, or the caret is reported before the boundary), so the window lands two characters early, shows old text, and `Verify` calls a conversion that landed a mismatch and "repairs" it. It is the same family as the no-break space fixed in 0.7.3. Whether the conversion had landed before the repair is visible in his recording and must be reproduced before anything is changed.

**5. Selection in Roundcube.** Twelve times in a minute, after he selected a word with the mouse in Roundcube's HTML editor (TinyMCE, in an iframe):

```
buf: cleared (mouse click)
(nothing selected — type a word or select text, then press Pause/Break)
```

`Engine` asks `Selection.HasSelection()` first and skips the copy probe on a flat `false`. `HasSelection` takes the UIA focused element's `TextPattern` and returns `false` when its selection ranges are empty. In 0.7.3 the same editor was found to report the whole document as the focused element. **Hypothesis:** the document's text pattern answers "no selection" for a selection that lives in the iframe.

**6. Updates and the log folder.** The packaged build's update path is `if (PackageInfo.IsPackaged) { log "the Store handles updates"; return; }`, for the manual check too, so the user is told nothing useful while the Store has a newer version. And `Diagnostics.Dir` is `%APPDATA%\Switcher3way\Logs` by `Environment.GetFolderPath`; on his clean Store install the files are under `…\AppData\Local\Packages\<package>\LocalCache\Roaming\Switcher3way\Logs`. Writing works, because the system redirects the write. Handing the unredirected path to Explorer does not: he got an error dialog, and then the button went inactive.

## Goals / Non-Goals

**Goals:**

- `шт` is never converted on its own, and a user can stop any held word with the exception list.
- A correct conversion is not undone by a later phrase correction or by the verification.
- The trigger works on a selection in Roundcube's editor.
- The two Settings buttons do what they say.
- Every corpus number stays where it is, and the vowel-less rule keeps its real fixes.

**Non-Goals:**

- Switching the vowel-less rule off. Its five non-`шт` firings were all right.
- Listing `шт` as a short word. That would keep `in` typed on a Cyrillic layout as `шт` inside English phrases; the mirror entry stays.
- Words of three letters converting alone (`выд` for `від` in this thread). Working as designed.
- Two words in different languages side by side ("luna полка" in this thread). Already answered to the user as out of reach.
- A self-updater for the Store build.

## Decisions

### 1. A production table of vowel-less abbreviations

`VowelLessAbbreviations` in each core, keyed by language: the current fixture's tokens plus `шт`, `гл`, `фт` for uk and ru. `HeldWordSettlesAlone` returns false when the typed core is in the table for the typed language. The Swift table is the source and the C# one mirrors it, checked by a script as `two-capital-sweep.py` does for its table.

The existing measurement then changes meaning and must say so. "0 of 76 converted" becomes true by construction. What replaces it as evidence is the enumeration: a test lists every string the rule can convert (the 117 per language), and fails on any that is neither in the abbreviation table nor in a reviewed "noise" list. That is the same closed-world check `ShortWordReview` makes, and it is what would have caught `шт`.

Alternative considered: require a number before the word to treat it as a unit. Rejected: of his 22 `шт`, about half followed a number and the rest followed a word.

### 2. The exception list on the held run

`SettleHeldRun` skips a word for which `IsNeverConvert(typed, converted)` holds and converts the others. If skipping leaves nothing to convert, nothing is rewritten and the layout does not move.

### 3. A kind for rescued words

`WordKind.Rescued(lang)` in both phrase trackers. It behaves as `Defaulted` everywhere except in a correction: the word is re-rendered only if the injected `isWord(text, lang)` says the re-rendering is a word of the target language; otherwise it is reproduced as shown. `PhraseTracker` gets that predicate the way it gets its renderer, so it stays free of dictionaries. `Engine` and `AppDelegate` record a rescued word with the new kind.

Alternative considered: record a rescued word as locked. Rejected for the reason the code already gives: shape is too weak to settle what language the phrase is in.

### 4. The read-back: reproduce, then decide

No fix is designed here, on purpose. First reproduce in Chrome and Edge with a local page holding a `<textarea>`: one line, two lines, a blank line above, the word at the very start of a line. Log, with `diagrewrite`, the reader's raw text, the caret offset it reports and the slice it takes. The fix is whatever makes the slice agree with the caret. If the reader cannot be made reliable after a line break, the fallback is the 0.7.3 one: answer `Unverified` when the photograph taken before the rewrite did not end in the typed word.

### 5. The selection probe

In `HasSelection`, answer `null` ("unknown") instead of `false` when the focused element is a document or pane and not an edit control. The copy probe then runs, as it does when UI Automation is unavailable. The backstop this function exists for (a rewrite erasing a selection) only ever acted on `true`, so it is unaffected.

### 6. Ask the Store, do not update

`StoreContext.GetAppAndOptionalStorePackageUpdatesAsync` for the manual check, on a pool thread with a timeout, never the UI thread (the 0.7.2 rule). Three answers: update available, up to date, could not check; the first and third offer to open the Store page. The background check stays off for the packaged build. This must be verified by the App Certification Kit: the Store build's binary must still contain no installer references.

### 7. One log path

Resolve the directory once: on a packaged build prefer the package's redirected location when that is where the files are (`ApplicationData.Current` or the existence of the `LocalCache\Roaming` folder), else `%APPDATA%`. `Diagnostics.Dir`, the path shown in Settings and "Open log folder" all read that one value. An installation that upgraded from the MSI, where `%APPDATA%\Switcher3way` already existed and is not redirected, must keep working: test both.

## Risks / Trade-offs

- **The abbreviation table is a list, so it is never finished** → the enumeration test makes every convertible string a deliberate entry; a new English short word that renders as a vowel-less Cyrillic string fails the suite until classified.
- **`шт` held means `in` in wrong-layout English waits for the phrase** → that is what short words already do; measured by the existing paragraph simulation.
- **Changing the verification can hide real failures** → item 4 is reproduce-first, with the "replacement landed beside the original" case re-run before and after.
- **The Store query adds an outgoing call from a build that had none** → manual check only; say so in the privacy text if it changes what the app contacts.
- **Hypotheses 4 and 5 may be wrong** → each task starts with a reproduction and says what to do if it does not reproduce.

## Migration Plan

Ships as Windows 0.8.1. Items 1 to 3 reach macOS with its next release; only item 3 changes behaviour there. No stored data changes. Each item is independent and can be dropped from the release without the others.

## Open Questions

- Which version was the home machine on? Ask the user; item 4's reproduction should be on that version first.
- Does the redirected data folder also explain anything about settings not following a user from the MSI to the Store build? Not reported; note it if seen.
