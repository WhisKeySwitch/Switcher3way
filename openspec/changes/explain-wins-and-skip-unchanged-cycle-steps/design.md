# Design

## Context

`NWayResolver.evaluate` logs through `CoreLog.write` at each return, with one exception: the final
`return .convert` for a single trusted winner logs only when the winner has the same text as the
typed word (`nway: same text … layout only`). The short-word paths that convert (`short word, phrase
agrees`, `against the phrase, but not word-shaped`) do log.

`manualPlan` builds candidates in input-source rotation order starting after the current layout,
de-duplicated by text and language. A cross-language candidate whose text equals the text on screen
is kept deliberately (spec: "Keep layouts of different languages reachable"). The evaluation's
winner, or the ambiguity preference, is then moved to the front. With no winner the rotation stands,
which is how Russian leads English when the installed order is en, uk, ru and Ukrainian is active.

## Goals / Non-Goals

**Goals:**
- Any automatic conversion can be explained from the debug log alone.
- With no evidence for any candidate, the first tap changes what the user sees.

**Non-Goals:**
- Changing which words convert automatically.
- Removing the same-text step, or changing its meaning.
- Reordering candidates that differ visibly from the screen. The sixth trigger in the log, a Latin
  name whose Russian and Ukrainian renderings differ by a letter, still needs two taps. Ranking
  visible candidates by word shape would fix it and is a separate decision with its own measurement.
- The Windows port.

## Decisions

**One line at the final return, not a line per conversion in the app.** The dump (`[en:'…' ru:'…'
VALID uk:'…']`) is built inside `evaluate`, and the app's `auto: convert` line is written after the
password guard and settings gates have passed anyway. Wording `nway: win → <lang> [dump]`, so
`grep "nway: win"` counts ordinary conversions. The same-text line stays as it is and is not
doubled.

**Demote, do not drop.** Dropping the same-text candidate is the shorter change and is what Windows
does, but it would make the sibling layout unreachable from the trigger for words spelled alike in
both languages, which the spec names as a defect that was already fixed once. A stable partition
keeps every step and only moves it: candidates whose text differs from the screen first, in
rotation order, then the ones that match it, in rotation order.

**The promoted candidate is exempt.** When the evaluation names a winner or the ambiguity preference
applies, that candidate leads even if its text matches the screen. This is the Russian word typed on
the Ukrainian layout: the tap is a layout switch and that is the answer. The partition runs before
promotion, so promotion needs no change.

**Comparison is exact string equality with the original rendering**, case included. The existing
de-duplication key is exact as well, and a candidate that differs only in case is a visible change.

**The selection path follows.** `TextConverter` builds selection steps itself. The spec already says
the selection path orders as the keystroke path does, so the same partition applies there; if the
two builders cannot share the function without moving code between targets, the rule is repeated
and a test pins both.

## Risks / Trade-offs

- A user who taps once specifically to reach the sibling layout on a no-evidence token (digits, a
  single letter) now needs two taps. No such use was seen in the log; the opposite was seen five
  times in three days.
- An automatic conversion seeds the cycle from `manualPlan`, so the order after the applied step
  changes too. The applied step stays first; only the tail moves. Worth one explicit test.
- More typed text in the debug log. Same gate and same guard ordering as the existing dump lines.
