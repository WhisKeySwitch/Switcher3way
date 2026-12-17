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

A phrase locked to the typed language still refuses every correction, as before. Letters after the
converting word are typed on the new layout and need nothing. A lone letter with no word after it
still waits.
