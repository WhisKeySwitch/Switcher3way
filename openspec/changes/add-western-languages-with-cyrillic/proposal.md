# Proposal

## Why

People who write a Cyrillic language also write German, French, Spanish or Italian, often instead of
English: a Ukrainian living in Berlin types Ukrainian and German, not Ukrainian and English. The macOS
app consults those languages today only through the dictionary, with no short-word list, no vowels,
no canary and no measurement. Two of the four cannot even be read correctly: Spanish and French type
some accents with **dead keys** (´ then a → á, ^ then e → ê), and the app renders each key on its own,
so `está` typed on the Spanish layout never reaches the dictionary as a word.

Bulgarian (PR #116) proved the method: give a language its per-language knowledge, measure every
combination it can be part of against the real spell checker and layouts, and fix what the
measurement finds before admitting it. This change applies that method to the four Western languages,
**in combination with the Cyrillic languages** — the pairs where wrong-layout typing actually happens.

### What the existing measurement already says (2026-10-14, macOS 27, dictionary alone)

German and French are in the combination harness already; Spanish and Italian are not:

- **Keep is nearly clean, wrong is clean.** Correctly typed text moved once (`Dorf`→`Адио` in
  bg+de); no word converted into the wrong text in any de/fr + Cyrillic combination.
- **Typos sit at the bar.** Against the en+uk+ru bar of 0.28%: en+ru+de German typos 0.31%, en+bg+fr
  French 0.35%. Most of the French excess is one mechanism — AZERTY types é è à ç on the digit row,
  so `érites` rendered on US is `2rites`, whose letter core `rites` is English.
- **A language without vowels cannot contest a rescue.** German typed while Ukrainian was active
  became Bulgarian (`programm`→`зиджиьпп`, 7/204 in uk+bg+de): German had no shape knowledge, so the
  Bulgarian rendering was the only "plausible" one.
- **Latin languages tie with each other.** With English and German both enabled, English typed on a
  Cyrillic layout renders the same on US and German for most words and is valid in both: 43 of 220
  ties in en+ru+de, all kept, because the ambiguity preference only knows Cyrillic languages.

### Layouts, read from this Mac

| language | default layout | letters vs US | accents |
|---|---|---|---|
| German | German | y/z swapped; ä ö ü ß on punctuation keys | direct keys |
| French | French (AZERTY) | a/q, z/w, m moved | é è à ç ù direct (digit row); ê â î ô û by dead key |
| Spanish | Spanish – ISO | identical | ñ direct; á é í ó ú by dead key |
| Italian | Italian (Pro) | identical | à è ò ù ì direct |

All four macOS dictionaries are installed, accept a common word and reject mash.

## What Changes

- **Admit German, French, Spanish and Italian** to detection on macOS when combined with one or more
  of Ukrainian, Russian and Bulgarian, with or without English. Each gets a `LanguageProfile` (vowels,
  canary, script), a short-word list and prose for the measurement, and is admitted only if every
  measured combination clears the gate.
- **Compose dead keys when rendering keystrokes**, so a word with a dead-key accent renders as the
  word the user sees on screen, in the layout it was typed on and in every candidate layout.
- **A key that types a letter must not become a digit in the target.** A conversion whose target
  rendering turns a typed letter into a digit (`érites`→`2rites`) is not a conversion into a word.
- **Latin–Latin ties that render the same text are settled, not dropped.** The text is right either
  way; only the layout is in question. The phrase lock decides, else the user's first Latin layout in
  macOS input-source order. Ties between Latin languages with different texts keep, as today.
- **Elision is judged by grammar for French and Italian** (`l'eau`, `c'est`, `qu'il`, `dell'anno`,
  `un'altra`), extending the English contraction rule, so the dictionary's piecewise verdict on
  apostrophe strings is not believed for those languages either.
- **Latin-only combinations** (German with French, no Cyrillic language) are measured and reported,
  not gated and not tuned: they are outside what this change sets out to support.
- **Declined, with reasons kept:** Portuguese and Polish (their default layouts type like US letter
  for letter, and they were not requested); Swiss German and Swiss French layouts are measured as
  variants but not a target of tuning.

## Capabilities

### New Capabilities

None — these are behaviours of the existing detection and conversion capabilities.

### Modified Capabilities

- `layout-switching-and-language-detection`: adds requirements for admitting the four Western
  languages in Cyrillic combinations, composing dead keys when rendering, and settling same-text
  Latin ties. Added rather than modified, because `detect-chosen-language-combinations` already
  modifies the existing requirements this would otherwise touch.
- `automatic-conversion-on-word-boundaries`: adds the letter-to-digit veto and the elision rule to
  the gates a conversion must pass.

## Impact

- **Core** (`Sources/Switcher3wCore/`): `LanguageProfiles.swift` (four rows), `ShortWords.swift` (four
  lists), `Contractions.swift` (per-language elision), `NWayResolver.swift` (digit veto, Latin tie).
- **App** (`Sources/Switcher3w/`): `DynamicKeyMapping.swift` and `CoreAdapters.swift` render with
  dead-key state; `AppDelegate.swift` flag table (🇩🇪 🇫🇷 🇪🇸 🇮🇹 already present).
- **Tests**: Spanish and Italian prose in `CombinationCorpus.swift`; the harness gains es/it, the
  Spanish-ISO and Italian-Pro layouts, and "at least one Cyrillic language" as the gating rule; new
  unit tests per mechanism; `ShortWordPrecisionTests` covers the four new lists.
- **Windows**: the regenerated `ShortWords.cs` carries the lists; Windows detection of these
  languages needs bundled Hunspell dictionaries and is not part of this change.
- **Depends on** PR #116 (Bulgarian: `LanguageProfile`, `Contractions`, the measurement harness).
  **Overlaps** `detect-chosen-language-combinations`, which planned German and French: this change
  takes those two over and that change keeps the framework (unsupported-language skip, the
  preference popup, Belarusian and Kazakh).
- **Docs**: user guides list the supported combinations, the Latin-tie rule and the expected recall.
