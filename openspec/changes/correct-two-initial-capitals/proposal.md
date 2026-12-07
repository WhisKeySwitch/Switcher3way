## Why

Some people hold Shift one letter too long and start a word with two capitals: `ВІтаю`, `THanks`. In a three-day field log from a Windows user (December 2026), every greeting was typed this way, 16 of 16. The wrong-layout half of that is already fixed: a word that is being converted now has its second capital lowered on the way. The other 10 of the 16 were typed in the right layout, and the app left them as `ВІтаю!`, because it only ever touches words it believes are in the wrong layout.

The app is already watching the word, already knows it is a dictionary word, and already has a safe way to rewrite it and to undo that. Correcting the capital is a small step from there. It is also the first time the app would change text that is in the right layout, so it gets its own decision, its own switch and its own measurement.

## What Changes

- At a word boundary, a word typed in the right layout that starts with two capitals followed by lowercase letters is rewritten with the second capital lowered: `ВІтаю!` becomes `Вітаю!`. The layout does not move.
- The correction is made only when the word, in lowercase, is a dictionary word of the language being typed, and it is five letters or longer. `IDs`, `МВт`, `PCs` are left alone, and so are the few real words written this way (`ВКонтакте`, `XEmacs`): the four bundled dictionaries hold six of them in 625,000 entries.
- A word in the wrong layout whose keys give the same letters on both layouts (`ЗНову`, Ukrainian typed on the Russian layout) now gets the capital repaired together with the layout switch. Today it only switches the layout.
- A phrase correction that re-renders an earlier word keeps the repair that word already received.
- The conversion chip shows the correction, and the trigger undoes it, like any automatic conversion.
- A new switch, "Fix two capitals at the start of a word", in Settings → Auto-fix on macOS and in the Windows settings. Optional: off by default, and the user turns it on.
- Both ports, through the shared decision cores.

Not in this change: sentence capitalisation, the inverted case that Caps Lock produces (`вІТАЮ`), and any other spelling correction.

## Capabilities

### New Capabilities

- `initial-capital-correction`: when a word typed in the right layout begins with two capitals by mistake, what the app corrects, what it leaves alone, how the user sees and undoes it, and the switch that controls it.

### Modified Capabilities

None. Automatic layout conversion keeps its requirements; this is a second, separate decision made at the same word boundary.

## Impact

- **Cores** (`Sources/Switcher3wCore`, `windows/src/Switcher3way.Core`): a new decision beside `NWayResolver.evaluate`, reusing `SoftGates.isShiftSlip`. A short built-in list of words correctly written with two capitals, generated from the dictionaries. No new question for the dictionary adapters: the macOS spelling service accepts `ВІтаю` as typed, so case cannot be asked of it.
- **macOS app**: `AppDelegate.handleAutoConvert` (a second outcome after "kept"), `SettingsManager` and the Auto-fix tab, `Localization.swift` (16 languages), the chip.
- **Windows app**: `Engine` (same second outcome), settings UI and resources, `TextRewriter` unchanged but exercised on a new kind of rewrite.
- **Risk**: every correction is a rewrite of text that was not wrong in layout. Rewrites are the dangerous code in both apps. Because the setting is off by default, only users who turn it on get these extra rewrites.
- **Docs**: user guides (en/uk/ru), `whats-new.md`, `CLAUDE.md`.
- **Store review counters** (Windows): a capital correction is not counted as a conversion.
