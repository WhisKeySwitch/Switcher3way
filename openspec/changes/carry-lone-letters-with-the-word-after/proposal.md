# Carry lone letters with the word after them

## Why

`я з тобою` typed on the English layout came out as `z p тобою` (installed Windows test build,
17 December 2026). A single letter is never judged alone. It is filed as unrecognised, and an
unrecognised word joins a phrase correction that already spans it but never starts one. Here
nothing before the two letters started one, so the third word converted and they stayed.

One-letter words are common at the start of a sentence in Ukrainian and Russian (`я`, `з`, `в`,
`і`, `у`, `а`, `с`, `и`, `к`), and in English (`a`, `I`).

## What Changes

- A phrase correction, and the conversion of a single word, also takes the lone letters typed
  straight before it, when each becomes a one-letter word of the target language and is not a
  one-letter word of the language it was typed in.
- Both cores, behind a switch (`CarriesLoneLetters` / `carriesLoneLetters`). No app code changes:
  the engines already apply whatever correction the tracker builds.
- A measurement that keeps one-letter words in the corpus, which the others drop.

## Impact

- `windows/src/Switcher3way.Core/PhraseTracker.cs`, `Sources/Switcher3wCore/PhraseTracker.swift`
- `TypingSimulationTests.cs`, new `LoneLetterTests.swift`
- Spec: `automatic-conversion-on-word-boundaries`
