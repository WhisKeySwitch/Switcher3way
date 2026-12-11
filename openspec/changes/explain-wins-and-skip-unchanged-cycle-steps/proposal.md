# Proposal

## Why

Three days of the 1.7.9 candidate's own log (7 to 10 December 2026: 1,212 automatic decisions, 31
rewrites, 17 manual triggers) showed two things the app does badly on the Mac.

**A conversion that wins outright leaves no reason in the log.** Every refusal, hold, ambiguity and
rescue writes an `nway:` line with the word as each layout renders it. The ordinary case, one
language validating the word, writes nothing: the log goes from `auto: fired` straight to
`auto: convert 4 keys → RussianWin`. One conversion in that log was undone by the user with two taps
(10 December, 10:31, Teams, a four-letter word taken from the Ukrainian layout to the Russian one),
and a second looks wrong and was not undone (8 December, 14:17, a seven-letter word taken to Russian
after `Або ось`). Neither can be explained, because the word is not there. The four- and five-letter
rule against the phrase and the sibling-letter rule are both new in 1.7.9, and a false conversion is
exactly what their field evidence would look like.

**The manual trigger spends a tap on a step that changes nothing.** In 6 of the 17 triggers the
candidates were Russian then English with the Ukrainian layout active (`п1`, `ч7`, `К`, `15К`,
`шрщ`, and one name). For five of the six the Russian rendering is the text already on screen,
letter for letter, so the first tap moved the layout and no character, and the second tap followed
within a second every time. The step exists on purpose: Ukrainian and Russian must both stay
reachable. Its place at the front of the cycle is an accident of the input-source order.

## What Changes

- The resolver writes a decision line for a conversion with a single dictionary winner, carrying the
  same rendering dump every other outcome carries (`nway: win → ru [en:'…' ru:'…' VALID uk:'…']`).
  After this, every automatic outcome has a line that names the word and the reason.
- In the manual cycle, a candidate whose text is identical to the text on screen is moved behind the
  candidates that change it, unless the evidence put it first. `п1` on the Ukrainian layout becomes
  English then Russian: one tap gives `g1`, a second still reaches the Russian layout.
- Nothing is removed from the cycle. No automatic decision changes.

macOS only. The Windows manual cycle already drops a rendering equal to the text on screen (it
de-duplicates by text alone), so it never had the wasted step. Whether Windows logs a winning word
is to be checked as a task, not assumed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `manual-conversion-and-undo`: "Order candidates by the evidence" gains a rule for candidates that
  leave the visible text unchanged.
- `diagnostics-and-debug-logging`: a new requirement that every automatic conversion is preceded by
  a decision line naming the renderings.

## Impact

- `Sources/Switcher3wCore/NWayResolver.swift`: one log line in `evaluate`; a stable partition of the
  candidates in `manualPlan`.
- `Sources/Switcher3w/TextConverter.swift`: the selection path builds its own steps and takes the
  same ordering.
- `Tests/Switcher3wCoreTests/ManualPlanTests.swift`: new cases; existing cases that assert a
  rotation order for same-text candidates will change and each one is to be read, not bulk-edited.
- `docs/user-guide*.md`: only if the trigger section describes the order of the cycle.
- The log gains typed words on the winning path. It already holds them on every other path, behind
  the debug flag and after the password guard; `CLAUDE.md` still says the log never records what was
  typed, and that sentence is corrected here.
