## Why

One Windows user sent seven messages on 8 and 9 December 2026 with logs, his `settings.json` and screen recordings, from two machines, the second day on 0.8.0. They contain six separate defects. None is fixed by 0.8.0. Two of them make the app undo or spoil text it had handled correctly, which is the kind of failure that loses users:

- `шт` (the everyday abbreviation of "штук") is converted to `in`, and the layout goes to English with it, every time he writes "3 кг 2 шт". In his two logs the rule responsible fired 27 times and 22 of those were `шт`.
- In a multi-line text box in Chrome, a correct conversion is reported as a mismatch and put back, so "Стан, як на фото." stays `Cnfy? zr yf ajnj/`.
- `Microsoft`, rescued correctly from `Ьшскщіщае`, was turned back into `Ьшскщіщае` two words later by a phrase correction.

The other three are smaller and equally real: the trigger ignores a selection in Roundcube's editor, "Check for updates" in the Store build never asks the Store, and "Open log folder" opens a folder that does not exist on a clean Store install.

This change is written to be applied on the Windows machine. Four of the six can only be reproduced there.

## What Changes

1. **Abbreviations do not settle alone.** The vowel-less held-word rule (Windows only, on since 0.7.0) no longer converts a known vowel-less abbreviation on its own. `шт` waits for the phrase like any short word. The rule's abbreviation list becomes a production table instead of a test fixture, and gains `шт`, `гл` and `фт`.
2. **The exception list is honoured when held words settle.** A word on the never-convert list is not converted by a held-run settlement, with or without the vowel-less rule.
3. **A phrase correction does not turn a rescued word into a non-word.** A word converted by the gibberish rescue is re-rendered by a later correction only if the result is a word of the target language; otherwise it stays as it is.
4. **A read-back that is behind the screen is waited for, not believed.** Reproduced, and it is not the line break: on a page that does work per keystroke the browser's accessibility tree runs behind the field, and the verification took a moment of the past for a mismatch. It now waits for the reader and never undoes a conversion on a reading that does not reflect the rewrite.
5. **The Roundcube selection: not changed.** The selection is found on a current Roundcube in Edge, so the failure is not reproduced. The app now logs which element said nothing was selected.
6. **"Check for updates" points to the Store** in the packaged build: it says where updates come from and offers the Store page. It does not query the Store, so the listing's "no network connections" stays true.
7. **"Open log folder" opens the folder the log is in,** which on a clean Store install is under the package's `LocalCache\Roaming`, not `%APPDATA%`.

Items 1 to 3 are in the shared decision core. Item 3 is also a macOS defect and gets a macOS task; item 1 does not occur on macOS, where the rule is off, but the tables stay in step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `layout-switching-and-language-detection`: held words and known abbreviations; the exception list on the held-run path.
- `automatic-conversion-on-word-boundaries`: what a phrase correction may do to a rescued word.
- `windows-platform-support`: a read-back that is behind the screen, the Store update check, the log folder.

## Impact

- **Core (C# and Swift):** `NWayResolver.HeldWordSettlesAlone`, a new `VowelLessAbbreviations` table, `PhraseTracker` (a kind for rescued words and a word check injected like the renderer).
- **Windows app:** `Engine` (how a rescued word is recorded, the tracker's two checks), `TextRewriter` (read-back), `Selection` (logging only), `UpdateChecker`, `Diagnostics`/`PackageInfo` (log path).
- **macOS app:** `AppDelegate` records a rescued word with the new kind. Nothing else.
- **Precision:** items 1 to 3 only ever make the app convert less. Item 4 changes verification, which is the dangerous code, and gets a measured before/after.
- **Docs:** `windows/whats-new.md`, the user guides where they mention abbreviations and the exception list, `CLAUDE.md` (its claim that `%APPDATA%\Switcher3way` is never redirected is wrong for a clean Store install).
- **The reporter** should be told what was fixed and asked to retest the web form on his home machine and to send a log of the Roundcube selection.
