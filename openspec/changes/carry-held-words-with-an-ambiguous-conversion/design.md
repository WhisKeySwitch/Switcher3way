# Design

## Context

`PhraseTracker` records each word with a kind. A held word is recorded as
`.defaulted(lang: <typed language>)`: shown as typed, retro-correctable. `correction(toLang:)`
starts at the first defaulted or rescued word whose language differs from the target and re-renders
from there; unrecognised words inside the span join; neutral and locked words are reproduced as
shown. It refuses when the phrase is locked to another language.

The app calls it from two places: a single-winner conversion, and the held-run settlement (two held
words with the same single reading). The ambiguous path does not call it. The comment on the
rescue path gives the reason the weak paths were kept apart: evidence that weak must not settle what
language the phrase is in.

A held word's readings are known when it is held (`winners`) and are thrown away: the record keeps
only the typed language.

## Goals / Non-Goals

**Goals:**
- A sentence that opens with short shared words and continues with a shared word is converted
  whole, once.
- No new false conversion: nothing is converted by this that does not read as a word of the chosen
  language, except unrecognised words inside the span, which already follow any correction.

**Non-Goals:**
- Letting ambiguous held words count toward the held run. `бути з` alone still waits; that is the
  "lone short messages" issue and has its own measurement history.
- Locking the phrase on an ambiguous word.
- Changing which ambiguous words convert. A five-letter ambiguous word converts on its own today,
  where a five-letter single winner would be held; that asymmetry is noticed here and left alone.
- Kept-as-typo words (Windows 0.8.0 revisits them on a settling word). Whether they should also
  follow an ambiguous conversion is a separate question.

## Decisions

**Remember what a held word reads as.** The record gains the set of languages the word was valid in
when held (`.held(typedLang:, reads: Set<String>)`, or the same on `.defaulted`). Without it the
tracker cannot tell `,enb` (reads uk/ru) from a held word that reads only as English, and the
narrow rule below cannot be written. Alternative considered: re-ask the dictionary at correction
time. Rejected: the dictionary on macOS can be quarantined between the two moments, and the answer
at hold time is the one the decision was made on.

**A correction that requires agreement.** `correction(toLang:layoutID:requiring: .agreement)`: a
held word starts or joins only if `reads` contains the target. A held word that does not agree is a
barrier: the span starts after it. Words defaulted by an earlier ambiguity (already converted to
the sibling language) are not touched in this mode, because preference against preference is no
evidence. The single-winner and held-run callers keep today's behaviour.

Why a barrier and not a skip: a segment is erased and retyped as one string, and a word reproduced
verbatim in the middle is fine mechanically, but a held word that reads only as another language is
evidence against the span before it belonging to this run.

**The chosen language stays as `resolveAmbiguity` gives it.** The held words do not vote. One could
let a held word that reads only as Russian pull an ambiguous word to Russian against a Ukrainian
preference; that is new decision logic and is not needed for the reported case.

**One rewrite.** As on the single-winner path: the correction's segment plus the current word,
erased and retyped together, layout switched after. The key hold covers it as it covers any
rewrite.

**Measured on the Windows corpus, on this Mac.** `TypingSimulationTests` is where paragraph damage
is visible. The suite runs here with `DOTNET_ROLL_FORWARD=LatestMajor`. A switch on the tracker
(`CarriesHeldWordsWithAmbiguous`) lets one run print before and after.

## Risks / Trade-offs

- **A false ambiguous conversion becomes a larger one.** If an English fumble reads as a shared
  uk/ru word and is converted today, the held words before it now go too. They were themselves not
  English words, so the text was already wrong, but the damage is wider and the undo is the whole
  segment. This is what the fumble-first measurement is for; the bar is 0 changed, as before.
- **The trigger after the rewrite no longer reaches the sibling language for the last word.** A
  correction's cycle is one step. Someone who relied on tap-again to turn `тобою` from the
  Ukrainian layout to the Russian one after an auto-fix loses that when held words came along.
- **Records grow by one small set per held word.** Negligible.
- **Three places to keep in step**: two cores and the test `Session`. The last is the one that
  silently invalidates a measurement if forgotten.
