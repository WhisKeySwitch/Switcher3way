## Context

`TextRewriter.Verify` decides whether a rewrite landed. It takes a photograph of the text before the
caret (`before`), builds what the screen should read afterwards (`wanted` = the photograph without
the typed text, plus the replacement), and reads the screen back. Two comparisons are ordinal:

1. `before.EndsWith(original)`: did the photograph show what the user typed? If not, `wanted` is
   null, the log says "no photograph of the old text", and only a loose check is left.
2. `landed.EndsWith(wanted ?? replacement)`: did the replacement arrive?

Word's AutoCorrect ("Capitalize first letter of sentences", on by default) changes the first letter
of a sentence to its capital when the word ends. So by the time the photograph is taken, after the
space, the screen reads `Ghbdsn ` where the buffer holds `ghbdsn `, and after the retype it reads
`Привіт ` where the app typed `привіт `. Both comparisons fail.

What happens next was read from the log of the Store 0.10.0.0 build (27 December 2026):

- Caret countable (fewer than `original + replacement + 64` characters before it, 78 for a six-letter
  word): text not ok on two readings, the count vouches for the reader, so `Mismatch` and repair.
- Caret not countable: `wanted` is null and the user had typed, so `behind` is true and every reading
  is waited on until `VerifyBudgetMs`. Twelve readings, 1,260 to 1,302 ms, then `Unverified`.

The second branch is the 0.8.1 rule working as designed on a false premise: the reader was not
behind, the application had changed the text.

## Goals / Non-Goals

**Goals:**

- A sentence-initial word in Word verifies `Ok` on the first or second reading, at any document
  length, with a hold in the range of an ordinary conversion (263 to 289 ms measured).
- The trigger's cycle and its undo verify the same way, since they share `Verify`.
- Every rewrite failure the read-back catches today is still caught: the replacement beside the
  original, the replacement never arriving, a mangled replacement, a case-only correction that did
  not land.

**Non-Goals:**

- Changing the hold, the wait, or `VerifyBudgetMs`.
- Undoing Word's capital, or switching Word's AutoCorrect off.
- Other as-you-type changes (quotes, dashes, lists), unless the enumeration in the gate shows one
  that breaks a rewrite. They change the photograph, not the replacement, and the loose check
  already passes those; that is to be confirmed, not assumed.
- Releasing keys before the read-back. That was measured and closed
  (`archive/2026-12-19-release-held-keys-before-the-read-back`).

## Decisions

### 1. One comparison, in Core, used at both places

`ReadBackJudge.TailAsTyped(screen, typed)`: the end of `screen` that stands for `typed`, when
`screen` ends with `typed` ordinally or differs from that only at positions that are the first letter
of a word in `typed`, where `typed` holds a lowercase letter and `screen` holds its uppercase form
(and at an apostrophe, decision 5); otherwise nothing.

`Verify` keeps both readings as the screen shows them. The photograph gives the typed word as shown
(`Ghbdsn `), and that, not the buffer's text, is what the later screen comparisons use: the passing
states, and "the old text is still beside the new". The reading after the rewrite has its end set
to the replacement when it stands for it, so the existing ordinal logic runs unchanged. The repair
still types what the user typed.

"First letter of a word" is a letter whose predecessor in `typed` is not a letter, a digit or an
apostrophe, or which is the first character of `typed`. Only the part of `screen` aligned with `typed` is compared.

It goes in Core because it is a pure function of two strings and the suite can pin it; `Verify`
itself cannot be unit-tested.

*Alternative: compare case-insensitively.* Rejected. The two-capitals correction rewrites `ВІтаю`
as `Вітаю`; under a case-insensitive comparison a correction that never landed reads as landed.
More generally, a rewrite whose text arrived in the wrong case would pass.

*Alternative: only the first letter of the whole segment.* Narrower, and enough for a single word.
A phrase correction can span a sentence boundary (`… one. привіт це`), and a lone `i` that Word
turns into `I` sits mid-segment. Word-initial covers both and still excludes every interior letter.
If the enumeration (task 1.3) shows Word never capitalises anything but a sentence's first letter in
what the app retypes, narrow it to "first letter of the segment or after sentence punctuation".

*Alternative: allow uppercase to lowercase as well.* Rejected: nothing observed does it, and it would
let a Shift-slip conversion that failed to lower its second capital pass.

### 5. The apostrophe, added at the gate

Task 1.3 showed a second change Word makes to the replacement: with "straight quotes with smart
quotes" on, the U+0027 the app types becomes U+2019. `комп'ютер` typed on the English layout and
`don't` typed on the Russian one were `Mismatch` and put back mid-sentence at both caret lengths
(12 of 12); as a sentence's first word they took the 1.2 s wait.

So the comparison also accepts, at any position, a typed U+0027 that reads as U+2019 or U+2018. It
is one character for one character, like the capital. The letter after an apostrophe is not a
word start: `don'T` is not accepted.

*Not covered:* double quotes. They are not part of a word, no conversion here produced one in a
replacement, and nothing measured shows them failing. The other direction (a typographic apostrophe
typed, a straight one read) is not accepted: the app never types one.

### 2. The photograph is matched with the same comparison

If only the reading were loosened, `wanted` would still be null in Word, and a long document would
still take the `behind` branch whenever the first reading was not ok. With the photograph matched,
`wanted` is built from the photograph's own prefix plus the replacement, and the caret arithmetic is
unchanged: a capital is one character, like the letter it replaced.

### 3. The capital stays

After an accepted rewrite the screen holds `Привіт`. The app does not correct it. The user's buffer
still holds the lowercase keys, so a later phrase correction or a trigger tap will retype lowercase
and Word will capitalise again; both sides of that are covered by decisions 1 and 2. The chip shows
the text the app typed.

### 4. The wait is left alone, with an abandon condition

After decisions 1 and 2 the Word case never reaches the wait. Whether some other application's
as-you-type change still sends rewrites into the 1.2 s wait is not known and is not this change. If
the after-measurement (task 3.2) shows sentence-initial holds in Word still above 400 ms at the 90th
percentile, stop and reopen the design before releasing.

## Risks / Trade-offs

- **A real failure that looks like a capital.** A rewrite that drops the first letter and lands the
  rest shifted would not align and is still a mismatch. A rewrite that lands entirely but with a
  wrong capital at a word start, which the app did not type and the target did not intend, would
  pass. No such failure has been observed; the caret count and the trailing-text check still apply
  where they are usable. → Unit tests pin what passes and what does not; task 3.3 reruns the two
  constructed failures from 0.8.1.
- **The rule is sized on one application.** → The enumeration in task 1.3, and a run in Outlook.
- **Scripted keys are not a typist.** Word's AutoCorrect acts on the word boundary, and a person
  types on while it does. → Task 3.5 is by hand, in a real document.
- **The first test already misled once.** The 1.5 s hold was first attributed to a held Ctrl; it is
  the document's length. Any Word test of this change needs both a caret under 78 characters and one
  well past it, or it measures half the defect.
