# Design

## The rule follows a conversion; it never makes one

The letters are taken only when a word after them is being converted anyway, or a correction is
being applied anyway. So the rule cannot add a false conversion. The most it can do is add letters
to one that is already wrong.

## Which letters

Walking backwards from where the correction starts (or from the word being converted when there is
no correction), a word is taken while it is all of:

- filed as unrecognised in a language other than the target;
- one letter long;
- not a word of the language it was typed in (`a` and `i` typed on the English layout stay);
- a word of the target language once re-rendered (the short-word lists decide: `z` becomes `я`,
  `x` would become `ч` and stays);
- not on the user's exception list (Windows).

The first word that fails any of these ends the walk. A letter that does not touch the conversion
is not evidence of anything.

That makes the set the rule can touch closed and small. With English, Ukrainian and Russian
installed it is printed by the measurement:

| typed on | converting to | keys |
|---|---|---|
| en | uk | q→й e→у p→з s→і d→в f→а j→о z→я |
| en | ru | e→у r→к d→в f→а j→о z→я c→с b→и |
| uk or ru | en | ш→i щ→o ф→a |
| ru | uk | ы→і э→є |
| uk | ru | none |

## What it does not do

A phrase locked to the typed language still refuses every correction of held and defaulted words,
as before. Since section 4 of the tasks it no longer stops lone letters: see "Across a lock" below.
Letters after the
converting word are typed on the new layout and need nothing. A lone letter with no word after it
still waits.

## Across a lock (added 17 December 2026)

`test z p nj,j.` came out as `test z p тобою` in the Mac app. Both correction builders return
nothing when the phrase is locked to another language, and the lone-letter step sat after that
return, so an English word anywhere earlier in the phrase switched the rule off. It did so for a
single-winner word as well as for one converted on the preference.

The lock is there because a later conversion is weaker evidence than a word that settled the
phrase, about the words between them. A lone letter is not one of those words: it is no word where
it was typed, it is a word of the target language, and it touches the word being converted. So the
two builders are left as they are, and a third, `BuildLoneLetterCorrection` /
`loneLetterCorrection`, returns only the letters, only when a conflicting lock is the reason the
others returned nothing. Switch: `LoneLettersCrossALock` / `loneLettersCrossALock`.

It is a separate call and not a change inside the builders because `BuildCorrection` is also what
the held-run settlement calls, and there a correction made of letters alone would move the layout
with no word converted. The two places that convert a word call it; the settlement does not.

The older simulation resolved an ambiguous word by "the lock, else the preference", under which a
uk/ru word after an English lock is never converted, so no measurement taken with it could reach
this path. The new measurement resolves it as `Engine` does (`ambiguityAsEngine`); the older ones
keep the rule their recorded numbers were taken with.
