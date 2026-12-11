# Proposal

## Why

Two defects in how a word of four or five letters is treated when it is the first thing typed,
both measured on the Windows corpus on 11 December 2026. One has a fix that passed every gate in a
spike. The other had a fix proposed, measured, and **rejected**: it made lone words wait, which the
user ruled out.

**1. Some words typed alone on the English layout wait for no reason.** `хочу` typed on the English
layout is `[jxe`. The resolver measures a word by the shorter of the typed letters and the winner's
letters; `[` is not a letter, so `[jxe` counts as three and the word is held as "too short", though
the winner `хочу` has four. Every Cyrillic word with х, ъ, ж, э, б or ю in it loses a letter this
way. Of the corpus words of four and five letters typed alone on English, **7 of 81 Ukrainian and 8
of 99 Russian are held today**: `хочу`, `свою`, `буде`, `хоча`, `буває`, `була`, `було`; `этот`,
`хотя`, `этом`, `было`, `быть`, `хлеб`. A one-word message of any of them needs the trigger.

**2. A short fumble at the start of a phrase can take the layout.** With one fumble at any position
of a six-word phrase, in the writer's own language and layout, 30 of 87,843 phrases are changed
today. All 30 are a four- or five-letter fumble, typed before anything has settled the phrase, that
is a word on another layout: `пшиу` → `gibe`, `ifne` → `шату`, `міта` → `мыта`, and
`day my nmae is helen and` → `day my тьфу ші рудут фтв`. The older gate fumbles only the first word
at six letters and up and reads 0, which is why this was unseen; the combination measurement has
been printing the same words (`uk typos, layouts en+uk+ru 7/4711`) without a gate on them.

## What Changes

**Defect 1: fixed here.** The short-word band is entered on the **winner's** letter count, not the
shorter of the two. The reason the shorter was used stays covered: `рухх` typed on Ukrainian reads
`he[[`, the winner has two letters, and it is still held.

Spiked and removed; today's numbers beside the rule's:

| | today | winner's length |
|---|---|---|
| Ukrainian words of 4-5 letters typed alone on English, acting at once | 74 of 81 | 81 of 81 |
| Russian, same | 91 of 99 | 99 of 99 |
| uk typos converted / en typos / short typos | 1 of 1399 / 1 of 1049 / 0 of 403 | unchanged |
| Own-language phrases changed (defect 2's count) | 30 | 30 |
| Six-word phrases exact: uk on en, uk on ru, ru on uk, en on uk, en on ru | 340, 269, 276, 334, 334 | unchanged |
| Six-word phrases exact: ru on en, of 387 | 345 | 344 |
| Whole Windows core suite | passes | passes |

One Russian phrase is lost and is not yet explained; finding it is a task before anything ships.

**Defect 2: not fixed here. One approach rejected with its numbers, one put forward for
measurement.**

Rejected: hold the word when it looks like a fumble of the typed language (word-shaped there and one
edit from a real word). It cut the 30 to 14 (winner in another script) or to 1 (any winner). It also
held **29 of 89 English words typed alone on the Ukrainian layout, and 28 of 89 on the Russian**:
`that`, `this`, `when`, `have`, `like`, `name`, `very`, `never`. Today 1 and 2 of those 89 fail to
act at once. Cyrillic is permissive about shape and dense with near neighbours, so the test that
separates fumbles from words inside a settled phrase cannot do it for a word standing alone.
A third of English openers waiting is not acceptable, and the rule is dropped.

Put forward: decide by how common the **winner** is. What the rejected rule held correctly were
conversions into rare words (`gibe`, `snub`, `toot`, `шату`, `утче`, `туму`); what it held wrongly
were conversions into the commonest words of the language. A curated list of common four- and
five-letter words per language, in the manner of `ShortWords`, would let a common winner convert at
once and a rare one be held. It needs data this project does not have, and it would leave
`рукую` → `here` and `учше` → `exit` standing, since `here` and `exit` are common. Unmeasured.
**A lone word that is common must act at once: that is the acceptance condition for any future
attempt, and it is measured before anything else.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `automatic-conversion-on-word-boundaries`: a word's length is judged by the word it would become,
  and a lone common word acts at once.

## Impact

- `NWayResolver` in both cores: one expression. The comment above it explains why the shorter core
  was chosen and is rewritten with the `рухх` case kept.
- New asserting measurement of lone four- and five-letter words on each wrong layout, so a rule
  that makes them wait fails the suite.
- The wider damage run stays a printing measurement, with the 30 recorded as the known state.
- macOS: the letter count is layout arithmetic and not the dictionary, so this half carries over;
  it still gets its own run.
