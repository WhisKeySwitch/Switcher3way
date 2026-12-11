# Proposal

## Why

`бути з тобою - 100%` typed in Telegram with the English layout active came out as
`,enb p тобою - 100%` (field log, 11 December 2026, macOS 1.7.9 candidate). The third word was
converted and the two before it were left in Latin; the user selected each and converted it by hand.

Word by word: `,enb` reads as `бути` in Ukrainian and Russian and was held, being under six
letters. `p` is a single letter and is never judged alone. `nj,j.` reads as `тобою`, valid in both
languages, and was converted to Ukrainian by the ambiguity preference.

Two rules each did what they say and together left the sentence broken:

- A phrase correction, the thing that goes back for held words, is built only when a word with a
  **single** winner arrives. A word converted by preference is converted alone.
- The held run, the other way held words get converted, counts only held words with a single
  reading. `бути` has two, so the run stayed at zero.

So a sentence made of words that Ukrainian and Russian share never goes back for its opening. The
app is treating "Ukrainian or Russian?" as if it left "Cyrillic or Latin?" open as well. It does not:
`,enb` is no English word, and it reads as a word in the language just chosen for its neighbour.

Both ports have this. The Windows `Engine` converts an ambiguous word with `ConvertSingle`.

## What Changes

- When an ambiguous word is converted (by the phrase lock or by the preference), the app asks the
  phrase tracker for a correction toward the chosen language, as it already does for a single
  winner, and applies word and correction as one rewrite.
- The correction is narrower than a single winner's. A held word joins it only if the chosen
  language is one of the languages it reads as. A held word that reads only as something else
  (`еру`/the on a Cyrillic layout, or a Russian-only word when Ukrainian was chosen) stops the
  correction from reaching past it.
- Unrecognised words inside the span (`p`) follow, as in any phrase correction.
- The phrase is **not** locked by this. The converted words stay retro-correctable, so a later
  single-winner Russian word still takes the whole run to Russian.
- Shipped only if the paragraph measurements hold: no fumble-first phrase changed, no paragraph
  damaged, typo conversions unchanged. If they do not, the change is abandoned and the numbers kept.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `automatic-conversion-on-word-boundaries`: a new requirement that an ambiguous conversion takes
  the held words before it that read as the same language.

## Impact

- `Sources/Switcher3wCore/PhraseTracker.swift`, `windows/src/Switcher3way.Core/PhraseTracker.cs`:
  held words must remember what they read as (today they are recorded as "defaulted to the typed
  language" and nothing more), and the correction takes a mode that requires agreement.
- `Sources/Switcher3w/AppDelegate.swift`, `windows/src/Switcher3way.App/Engine.cs`: the ambiguous
  path asks for a correction.
- `windows/tests/…/TypingSimulationTests.cs`: its `Session` mirrors the engine and needs the same
  step, or the measurement measures nothing. New corpus of shared-word phrases.
- The cycle after such a rewrite is a single step (the existing rule for a conversion with a phrase
  correction), so the trigger undoes the whole segment and no longer offers the sibling language
  for the last word alone.
- User guides: the paragraph on words Ukrainian and Russian share, if it says such a word converts
  on its own.
