# Automatic Conversion on Word Boundaries

## Purpose

The system SHALL automatically detect likely incorrect-layout words at word boundaries and SHALL perform a conversion only when the input passes the configured safety gates.

## Requirements

### Requirement: Evaluate words at word boundaries
The system SHALL inspect the current word when a word boundary is detected and evaluate it for possible automatic conversion.

#### Scenario: Trigger evaluation after a space or boundary event
- **WHEN** the user finishes a word and a boundary event occurs
- **THEN** the system SHALL evaluate the preceding word for automatic conversion

#### Scenario: Skip evaluation when auto-conversion is disabled
- **WHEN** automatic conversion is turned off in settings
- **THEN** the system SHALL not initiate an automatic conversion on a word boundary

### Requirement: Apply safety gates before converting
The system SHALL reject automatic conversion for words whose letter core is a single letter, looks like an acronym or code identifier, or is otherwise excluded by policy. The safety gates SHALL be evaluated against the word's letter core — the input with leading and trailing non-letter characters removed — so that attached punctuation does not by itself prevent conversion.

An apostrophe or hyphen *inside* the letter core SHALL NOT by itself fail the gates: contractions and hyphenated words (`you're`, `it's`, `кто-то`, `будь-ласка`) are ordinary words of the languages the app serves, and the same words already pass when typed in their own layout. Any other non-letter inside the core — a digit, a slash, an underscore — SHALL still be treated as code and rejected.

The case-dependent vetoes SHALL be distinguished from the case-independent one. The all-caps veto and the internal-capital (camelCase) veto SHALL be skipped while Caps Lock is active, because under Caps Lock every letter is uppercase and neither signal carries information. The mixed-script veto — Latin and Cyrillic letters in the same token — SHALL be applied regardless of Caps Lock, because a token drawn from two alphabets is a code identifier whatever the shift state was.

#### Scenario: Reject single-letter or code-like input
- **WHEN** the typed input's letter core is a single letter, all caps, mixed-script, or otherwise matches the soft-gate exclusions
- **THEN** the system SHALL leave the text unchanged

#### Scenario: A contraction or hyphenated word passes the gates
- **WHEN** the typed input renders in an alternative language as a word whose letter core contains an internal apostrophe or hyphen and is valid there (for example `You're` typed on a Cyrillic layout, or `Кто-то` typed on the Latin one)
- **THEN** the system SHALL evaluate it for conversion exactly as it would a plain word, and SHALL convert it when it is valid in exactly one alternative language

#### Scenario: Other internal punctuation is still code
- **WHEN** the typed input's letter core contains an internal digit, slash, dot, or underscore
- **THEN** the system SHALL reject it as a code identifier and leave the text unchanged

#### Scenario: Mixed-script token with Caps Lock active
- **WHEN** the input's letter core contains both Latin and Cyrillic letters and Caps Lock is active
- **THEN** the system SHALL reject it, exactly as it does when Caps Lock is off

#### Scenario: All-caps and camelCase remain exempt under Caps Lock
- **WHEN** the input's letter core is entirely uppercase, or carries an internal capital, and Caps Lock is active
- **THEN** the system SHALL NOT reject it on either of those grounds, since Caps Lock makes both signals meaningless

#### Scenario: Convert a word that has attached punctuation
- **WHEN** the typed word carries leading or trailing punctuation (for example a trailing "!" or a wrapping parenthesis) and its letter core is a valid word in exactly one alternative language
- **THEN** the system SHALL convert the word, validating only the letter core while re-rendering the whole token — punctuation included — in the target layout

#### Scenario: Accept short words of at least two letters
- **WHEN** the typed input's letter core is two or more letters and it otherwise passes the gates
- **THEN** the system SHALL allow the word to be evaluated for conversion

#### Scenario: Respect user exception lists
- **WHEN** the application, the typed word, or the converted word matches a configured exception rule
- **THEN** the system SHALL prevent automatic conversion for that input

### Requirement: Abort conversion when the user keeps typing
The system SHALL abort an in-flight automatic conversion as soon as a real (user-originated, non-synthetic) keystroke is detected after the conversion was scheduled. Synthetic events emitted by the retype engine itself SHALL NOT count as user input. An aborted conversion SHALL restore any characters it already erased, so the on-screen text is never left partially deleted, and SHALL be treated as not having happened: no exception-list, undo-cycle, or conversion bookkeeping may record it.

#### Scenario: User types during the injection window
- **WHEN** an automatic conversion has been scheduled and the user presses a key before the replacement text has been fully injected
- **THEN** the system SHALL stop injecting further backspaces or text, restore any already-erased characters, and leave the user's new keystrokes untouched

#### Scenario: No concurrent typing
- **WHEN** an automatic conversion runs to completion without any real keystroke arriving during injection
- **THEN** the system SHALL replace the word exactly as before this change

### Requirement: Switch layout only after successful replacement
The system SHALL change the active keyboard layout as a consequence of an automatic conversion only after the text replacement has completed successfully. If the conversion is aborted or fails, the layout SHALL remain the one the user was typing in.

#### Scenario: Layout unchanged on aborted conversion
- **WHEN** an automatic conversion is aborted because the user kept typing
- **THEN** the active keyboard layout SHALL remain unchanged, so subsequent keystrokes keep rendering in the layout the user is typing in

#### Scenario: Layout switches after completed conversion
- **WHEN** an automatic conversion completes its text replacement
- **THEN** the system SHALL switch to the target layout and update the status icon

### Requirement: Resolve ambiguous words by preferred language
The system SHALL convert a word that is not valid in the current (typed) language but valid in more than one other installed language to the *preferred ambiguity language* configured in settings, instead of leaving it unchanged. When the setting is "do not convert", the system SHALL keep today's behavior and leave ambiguous words untouched. When the current phrase is already locked to a language (see phrase correction below) **and that language is one of the word's candidates**, the locked language SHALL take precedence over the setting (unless the setting is "do not convert"). When the phrase is locked to a language that is *not* among the candidates — the phrase reads as English and the word is valid in Ukrainian and Russian — the lock says nothing about which candidate is right, and the system SHALL fall back to the configured preference.

#### Scenario: Ambiguous word converts to the preferred language
- **WHEN** the user types a word in the wrong layout whose letter core is valid in both Ukrainian and Russian (e.g. «добре») and the preferred ambiguity language is Ukrainian
- **THEN** the system SHALL convert the word using the Ukrainian layout and switch to it, marking the word internally as a defaulted conversion

#### Scenario: Preference set to "do not convert"
- **WHEN** the preferred ambiguity language setting is "do not convert" and an ambiguous word is typed in the wrong layout
- **THEN** the system SHALL leave the word unchanged (previous behavior)

#### Scenario: Phrase lock overrides the preference
- **WHEN** the current phrase already contains a word valid in exactly one language (e.g. a ru-only word) and a new ambiguous word is typed in the wrong layout
- **THEN** the system SHALL convert the ambiguous word to the phrase's locked language, even if the preference names another language

#### Scenario: A lock outside the candidates yields to the preference
- **WHEN** the current phrase is locked to a language that is not one of the ambiguous word's candidate languages (e.g. locked to English, word valid in Ukrainian and Russian) and the preference is a language
- **THEN** the system SHALL convert the word to the preferred language, mark it as a defaulted conversion, and record in the log that the preference was used because the lock was not a candidate

### Requirement: Correct defaulted words when the phrase language is disambiguated
The system SHALL track the words typed since the last hard reset (Enter, Tab, arrows, mouse click, app or focus switch — the same events that reset the word buffer) as the current phrase. When a word valid in exactly one language arrives and the phrase contains words previously converted by the ambiguity default to a *different* language, the system SHALL re-convert those defaulted words to the newly established language in a single text replacement together with the current word, and switch the layout to it. If the phrase also contains a word locked to a conflicting language, the system SHALL NOT re-convert anything (contradictory phrase — precision-first). Words valid in the language they were typed in, and words already locked, SHALL keep their on-screen text during the correction. A word that was left alone because it is not a word in the language it was typed in — including a single letter, which is never judged alone — SHALL be converted with the segment when the correction already spans it, and SHALL NOT by itself start a correction.

#### Scenario: Russian-only word re-converts earlier defaulted words
- **WHEN** the phrase contains words defaulted to Ukrainian (e.g. «добре») and the user then types a word valid only in Russian in the wrong layout
- **THEN** the system SHALL replace the segment from the first defaulted word through the current word so the defaulted words and the current word are rendered in the Russian layout, and SHALL switch to that layout

#### Scenario: Contradictory phrase is left untouched
- **WHEN** the phrase contains a word valid only in Ukrainian and the user then types a word valid only in Russian
- **THEN** the system SHALL convert only the current word per the standard single-word rule and SHALL NOT re-convert any earlier words

#### Scenario: Phrase memory resets on hard boundaries
- **WHEN** the user presses Enter/Tab/an arrow key, clicks the mouse, or switches apps or focus
- **THEN** the system SHALL start a new empty phrase, and words typed before the reset SHALL never be re-converted

#### Scenario: Phrase correction is undoable
- **WHEN** a phrase correction has replaced a segment and the user activates the manual trigger with no input in between
- **THEN** the system SHALL restore the segment's previous on-screen text and the pre-correction layout, following the standard conversion-undo cycle

#### Scenario: A word nobody recognised is not left behind inside a correction
- **WHEN** the user, on the English layout, types the keys of `Це все, чим я допомогти`, the words before `чим` are held, `чим` was left alone as not a word anywhere, `я` was left alone as a single letter, and `допомогти` then converts to Ukrainian with a phrase correction
- **THEN** the corrected segment SHALL read `Це все, чим я допомогти` in the Ukrainian layout, with no Latin word left between the converted ones

#### Scenario: A word nobody recognised does not start a correction
- **WHEN** the phrase's only earlier word is one left alone as not a word anywhere (an English typo such as `Exchanfe`), with no held or defaulted word before it, and the next word converts to Ukrainian
- **THEN** the system SHALL convert only the current word and SHALL leave the earlier unrecognised word as typed

#### Scenario: A word valid where it was typed stays as typed
- **WHEN** a correction spans a word that was left alone because it is valid in the language it was typed in
- **THEN** the system SHALL reproduce that word's on-screen text unchanged

### Requirement: Defer in remote or secure contexts
The system SHALL avoid automatic conversion when the active context is a secure input field, a control
detected as a password field by the focused-element password check, a protected password manager, or a
remote-desktop client that should defer to the remote host. The secure-context gate SHALL consult both
the process-global secure-input flag and the focused-element password check, because a field can be a
password field without the flag being set — an unmasked "show password" input, a web form that masks in
its own code, or a host that never requests secure event input. When conversion is suppressed for a
secure context, the phrase memory SHALL be reset, so that nothing typed into that field can influence a
later phrase correction.

#### Scenario: Avoid conversion in secure input
- **WHEN** the active input context is secure or protected
- **THEN** the system SHALL not perform automatic conversion

#### Scenario: Avoid conversion in an unmasked password field
- **WHEN** the focused control is reported as a password field by the focused-element check while the process-global secure-input flag is clear
- **THEN** the system SHALL not perform automatic conversion, SHALL reset the phrase memory, and SHALL record the suppression in the log

#### Scenario: Defer in remote desktop mode
- **WHEN** the app is running in remote-desktop mode and the frontmost client is a remote-desktop application
- **THEN** the system SHALL not perform automatic conversion on the local instance

### Requirement: Do not attempt a replacement that cannot succeed
Where the boundary that ended a word has already reached the application and the replacement cannot reproduce it, the system SHALL decline the conversion rather than attempt it. A failed attempt leaves the text unchanged anyway and adds a rewrite, a verification failure, an undo and an interruption. An Enter or a Tab held before delivery is not in the text, so this requirement does not decline it.

#### Scenario: A word ended by a key whose character cannot be re-typed
- **WHEN** a word is completed by a boundary that has already reached the application and that the injection method used for text cannot reproduce — an Enter or a Tab that could not be held because the hold is switched off or unavailable
- **THEN** the system SHALL leave the text and layout unchanged, SHALL record why in the diagnostic log, and SHALL NOT begin a replacement
- **AND** SHALL NOT raise a failure notification, because nothing failed — the app declined

#### Scenario: Reproducing the boundary as a keystroke is not a substitute
- **WHEN** a boundary character has already been delivered and cannot be injected as text
- **THEN** the system SHALL NOT re-issue it as a key press in order to proceed, because the same key means different things in different targets — inserting a line break in an editor, and submitting in a message box where it has already been pressed once — and the two cannot be told apart before acting

#### Scenario: Ordinary word boundaries are unaffected
- **WHEN** a word is completed by a space
- **THEN** conversion SHALL proceed exactly as before

### Requirement: Report a failed replacement in terms of what failed
Where a replacement is attempted and does not succeed, any message shown to the user SHALL describe what actually happened. A message that names a cause the system has not established — in particular attributing an ordinary failure to the target running with elevated privileges — SHALL NOT be used as a general-purpose failure notice.

#### Scenario: A replacement that did not land is reported as such
- **WHEN** a replacement is written, checked, found not to match, and the original restored
- **THEN** the user SHALL be told that the conversion did not take effect and that their text was put back, rather than being told the window may be running as administrator

#### Scenario: A genuinely privileged target is still named as one
- **WHEN** the system's input is refused outright because the target runs at a higher integrity level
- **THEN** the message SHALL say so, since in that case it is both true and actionable

### Requirement: Rescue gibberish typed in the wrong layout even when no dictionary knows the word
When a completed word validates in no installed language, the system SHALL NOT automatically keep it unconditionally. It SHALL first test the asymmetry that distinguishes wrong-layout jargon and names from legitimate unknown tokens, in either direction between scripts: the typed rendering must be gibberish in the typed language — no dictionary hit, no word within one edit (it is not a typo), and implausible as a word shape in that language — while a candidate rendering in another installed language is a plausible word shape there.

When the asymmetry holds, the system SHALL select the target as it does for dictionary words: a single plausible candidate language wins outright; when the plausible candidates are the Ukrainian/Russian pair, the configured ambiguity-preference language wins (and when that preference is off, the word SHALL be kept); when plausible candidates span scripts with no unique winner, the word SHALL be kept. The system SHALL convert the word and switch the layout to the selected language.

The plausibility test SHALL be derived from measurement over a fixture of real tokens — must-keep tokens of both scripts (proper nouns and acronyms typed in their own layout, identifiers, vowel-less abbreviations) against must-rescue wrong-layout jargon and names — and the measured false-conversion rate on the keep-side fixture SHALL gate the feature at zero: precision comes first, a missed rescue costs one manual trigger, a false rescue costs the user their sentence and their layout.

#### Scenario: Wrong-layout Cyrillic jargon converts to the ambiguity default
- **WHEN** the user types a word in the Latin layout whose typed rendering is gibberish in English (for example `fgrf`), the word validates in no installed language, and its Ukrainian and Russian renderings (`апка`) are plausible word shapes
- **THEN** the system SHALL convert the word and switch the layout to the ambiguity-preference language, and SHALL record the decision and its reason in the diagnostic log

#### Scenario: Wrong-layout English name converts to English
- **WHEN** the user types a word in a Cyrillic layout whose typed rendering is gibberish in that language (for example `Лншм`), the word validates in no installed language, and only its English rendering (`Kyiv`) is a plausible word shape
- **THEN** the system SHALL convert the word and switch the layout to English, regardless of the ambiguity-preference setting, and SHALL record the decision

#### Scenario: Plausible tokens in the typed language are kept
- **WHEN** the user types a token that no dictionary validates but whose typed rendering is a plausible word shape in the typed language or is within one edit of a word of that language (for example `Kyiv` typed in the English layout, or a typo like `emergancy`)
- **THEN** the system SHALL leave the text and layout unchanged, exactly as before this change, and SHALL record why

#### Scenario: Gibberish on both sides is kept
- **WHEN** the typed rendering is implausible in the typed language and no candidate rendering is plausible in its language either (for example `npm` or `zsh` typed in the English layout, or the Cyrillic abbreviation `кст` typed in a Cyrillic layout)
- **THEN** the system SHALL leave the text and layout unchanged

#### Scenario: Existing soft gates still veto first
- **WHEN** the typed token is all-caps, camelCase, mixed-script, or otherwise excluded by the soft gates (for example `SSO`, `PeopleOps`)
- **THEN** the system SHALL leave it unchanged without evaluating the rescue path

#### Scenario: Ambiguity preference off disables only the ambiguous rescue
- **WHEN** the ambiguity-preference setting is off and the user types wrong-layout gibberish whose plausible candidates are the Ukrainian/Russian pair
- **THEN** the system SHALL leave the word unchanged, matching the setting's existing contract for ambiguous words, while a rescue with a single plausible candidate language SHALL still convert

#### Scenario: A rescued word remains manually reversible
- **WHEN** a word was converted by the rescue path and the user taps the manual trigger
- **THEN** the system SHALL cycle the word back through the candidate layouts to its original form, exactly as for any other automatic conversion

### Requirement: Hold the Enter that ends a word
When the user presses Enter while a word is buffered, the system SHALL hold the Enter back until the word has been decided, convert the word exactly when it would be converted after a space, replacing only the word, and then deliver the Enter exactly once, on every path. An Enter with no word buffered SHALL pass through at once.

#### Scenario: A single wrong-layout word sent with Enter
- **WHEN** the user types a word on the wrong layout that the system would convert after a space, and presses Enter
- **THEN** the system SHALL replace the word with its conversion, switch the layout, and then deliver the Enter once

#### Scenario: A short word sent alone
- **WHEN** the user types a word that the system would hold for the next word after a space, and presses Enter
- **THEN** the system SHALL leave it as typed and deliver the Enter at once, as it does today

#### Scenario: Numeric keypad Enter
- **WHEN** the user ends a wrong-layout word with the numeric keypad's Enter
- **THEN** the system SHALL treat it exactly as the main Enter key

### Requirement: Deliver a held Enter as it was pressed, without needless delay
A held Enter SHALL be delivered with the modifier state it was pressed with. When the decision leaves the text unchanged the Enter SHALL wait for nothing but the decision itself. When the decision fails, times out or is overtaken by a focus change, the Enter SHALL be delivered and the word left as typed.

#### Scenario: A correct word sent with Enter
- **WHEN** the user types a word that the system leaves alone and presses Enter
- **THEN** the Enter SHALL be delivered once, as soon as the decision is made

#### Scenario: Shift released before delivery
- **WHEN** the user presses Shift+Enter after a word and releases Shift before the held Enter is delivered
- **THEN** the system SHALL deliver Shift+Enter, not Enter

#### Scenario: The decision does not arrive
- **WHEN** a held Enter has waited longer than its cap without a decision
- **THEN** the system SHALL deliver the Enter, leave the word as typed, and record why in the diagnostic log regardless of the debug setting

### Requirement: No undo after an Enter-held conversion
A conversion followed by its held Enter SHALL NOT be undoable by the trigger, because the Enter may have submitted the text. The system SHALL clear its buffers, seed no candidate cycle, and its conversion feedback SHALL NOT offer an undo.

#### Scenario: The trigger after an Enter-held conversion
- **WHEN** the user presses the trigger after a conversion that was followed by its held Enter
- **THEN** the system SHALL NOT erase or retype anything

### Requirement: Hold the Tab that ends a word
When the user presses Tab while a word is buffered, the system SHALL treat it as it treats an Enter that ends a word: hold it back until the word has been decided, convert the word exactly when it would be converted after a space, replacing only the word, deliver the Tab exactly once with the Shift state it was pressed with, on every path and within the same limit, and offer no undo afterwards.

#### Scenario: A wrong-layout word followed by Tab
- **WHEN** the user types a word on the wrong layout that the system would convert after a space, and presses Tab
- **THEN** the system SHALL replace the word with its conversion, switch the layout, and then deliver the Tab once

#### Scenario: Shift+Tab after a word
- **WHEN** the user presses Shift+Tab after a word and releases Shift before the held Tab is delivered
- **THEN** the system SHALL deliver Shift+Tab, not Tab

#### Scenario: Tab with no word buffered
- **WHEN** the user presses Tab after a space, on an empty line, or after the focus has moved
- **THEN** the system SHALL deliver the Tab at once and SHALL NOT hold it

#### Scenario: Switching windows
- **WHEN** the user presses Alt+Tab or Ctrl+Tab after a word (Cmd+Tab, Ctrl+Tab or Option+Tab on macOS)
- **THEN** the system SHALL NOT hold the key and SHALL NOT convert the word
