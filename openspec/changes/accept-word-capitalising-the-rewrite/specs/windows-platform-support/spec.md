## ADDED Requirements

### Requirement: Accept a capital or a typographic apostrophe the target application put on a retyped word
Some applications change text as it is typed. Word, with its default settings, capitalises the first
letter of a sentence when the word ends, so a word the Windows build retyped in lowercase reads back
with a capital, and so does the word the user typed before it. That is the application doing what its
user asked, not a rewrite that failed.

When the Windows build compares the text on screen with text that was typed, by the user before a
rewrite or by itself during one, it SHALL treat the two as the same where they differ only in that a
lowercase letter at the start of a word reads as its capital, or that a straight apostrophe reads as
a typographic one. It SHALL apply this to the reading taken before the rewrite and to the reading
taken after it.

It SHALL NOT extend this to any other difference. A letter that is not the first of a word, a capital
that was typed and reads as lowercase, and a different character SHALL each remain a difference, so
that a rewrite whose purpose is the case of a letter is still verified.

The Windows build SHALL leave such a capital or apostrophe on screen.

#### Scenario: The first word of a sentence in an application that capitalises it
- **WHEN** a wrong-layout word that begins a sentence is converted in an application that capitalises the first letter of a sentence, and the converted word reads back with that capital
- **THEN** the system SHALL report the replacement as applied, SHALL NOT restore the original text, SHALL NOT show a failure, and SHALL leave the capital in place

#### Scenario: The same word in a long document
- **WHEN** that conversion happens where the caret's position cannot be counted
- **THEN** the system SHALL verify it from the text alone on the first readings, and SHALL NOT wait for a reader it takes to be behind

#### Scenario: A capital on the word the user typed
- **WHEN** the application had already capitalised the first letter of the word the user typed before the rewrite began
- **THEN** the system SHALL recognise that word in the reading taken before the rewrite, and SHALL verify that it is gone afterwards

#### Scenario: A word with an apostrophe in an application that replaces straight quotes
- **WHEN** a converted word holds an apostrophe and reads back with a typographic apostrophe in its place
- **THEN** the system SHALL report the replacement as applied and SHALL leave the typographic apostrophe in place

#### Scenario: A correction of case is still verified
- **WHEN** a rewrite changes only the case of a letter that is not the first of a word, and the text reads back unchanged
- **THEN** the system SHALL report the replacement as failed

#### Scenario: Any other difference is still a failure
- **WHEN** the text that lands differs from the text intended in a letter, in case anywhere but a lowercase word-initial letter read as its capital, or in any character but a straight apostrophe read as a typographic one
- **THEN** the system SHALL report the replacement as failed, as it does today

#### Scenario: Undoing with the trigger
- **WHEN** the user undoes such a conversion with the trigger and the application capitalises the restored word again
- **THEN** the system SHALL report the step as applied and SHALL allow the cycle to continue
