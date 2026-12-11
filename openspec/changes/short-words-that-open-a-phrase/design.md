# Design

## Context

`NWayResolver.Evaluate` computes `coreLength = min(letters of the typed text, fewest letters among
the winners)` and uses it for the short-word band: under four, hold; four and five with no settled
phrase, convert; from six, ask the typo guard. The comment gives the reason for the minimum: `рухх`
renders `he[[`, whose letter core is `he`, and judging by the four typed letters converted a typo
into `he[[`.

That case is a short **winner**. The minimum also penalises a short **typed** side, which is every
Cyrillic word whose keys include `[ ] ; ' , .` on the English layout.

## Goals / Non-Goals

**Goals:**
- A real word of four letters or more is not held as "too short" because of how its keys look on
  the layout it was typed on.
- A measurement that fails when lone short words start to wait.

**Non-Goals:**
- Defect 2. It is described, its rejected fix is recorded, and its candidate fix is a list of
  questions, not a design.
- Words under four letters: still held, by design.

## Decisions

**Four symbols typed, counted as the letters they become.** The user's wording for the rule is
"four symbols, not four letters": `[jxe` is four keys and must not be called a three-letter word.
The band is therefore entered on the letters of the **winner**: four keys that become the four
letters of `хочу` count as four. The evidence for converting is the winner's dictionary hit, so the
winner's length is also what says how much that hit is worth.

Counting symbols on both sides, punctuation included, was spiked as well (11 December 2026) and
fails: it gives the same gain for lone words and converts typos the suite guards against.

| | today | winner's letters | every typed symbol |
|---|---|---|---|
| uk typos converted, of 1399 | 1 | 1 | 4 |
| short typos converted, of 403 | 0 | 0 | 1 |
| own-language phrases changed, uk, of 30,309 | 8 | 8 | 17 |
| tests failing | 0 | 0 | 2 |

The two that fail are `ShortWordBand_isJudgedOnTheWinnersCoreToo` and
`ShortTypos_areNotMistakenForWrongLayout`: `рухх` is four symbols, its English reading `he[[` is
four symbols, and counted that way the typo converts into `he[[`. A symbol that becomes a letter
counts; a symbol that stays punctuation in the result does not.

**The typo guard's band uses the same number.** A word that now counts as six letters where it
counted five meets the near-miss guard. The suite's precision rows did not move in the spike, and
the lone-word measurement covers the recall side at four and five letters; the six-and-up side is
task 1.3.

**Lone words get a gate.** For every distinct corpus word of four and five letters, typed alone on
each wrong layout: how many act at once. Asserted per pair at the numbers after this change, with
the words that do not act listed in the failure message. This is the measurement the rejected rule
failed and the reason it was caught in an afternoon and not in the field.

**Defect 2 is left as evidence.** The damage run prints; it does not assert 30, because asserting a
defect makes fixing it a test failure. The three columns of the rejected rule are recorded in the
proposal and in the test's comment so the next attempt starts from them.

## Risks / Trade-offs

- **The lost Russian phrase.** One of 387. Until it is read, "no gate moved" is not true of this
  change.
- **More four- and five-letter conversions at once means more exposure to defect 2** in the other
  direction: a fumble on the English layout whose Cyrillic reading contains х, б, ю, ж, э and now
  counts as four letters. The damage rows did not move in the spike (8, 14, 8), so none exists in
  this corpus.
- **Common-winner list (defect 2's candidate)**: curated data in three or more languages, a licence
  trail, and a new way to be wrong (a common word missing from the list waits). Not started.
