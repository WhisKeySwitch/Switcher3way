# Spec Delta

## ADDED Requirements

### Requirement: Judge a word's length by the word it would become
When deciding whether a word is too short to act on alone, the system SHALL count the letters of
the candidate word it would be converted to, and SHALL NOT count the word as shorter because some
of its keys are punctuation on the layout it was typed on.

#### Scenario: A word whose keys include punctuation on the typed layout
- **WHEN** the user types `[jxe` and a space on the English layout as the first word of a message, with Ukrainian installed
- **THEN** the text SHALL be converted to `хочу` at that space

#### Scenario: A winner that is itself short
- **WHEN** the typed text has four letters and the only word it reads as elsewhere has two letters followed by punctuation
- **THEN** the word SHALL be held as too short

### Requirement: A word typed alone acts at once
A word of four or five letters that is valid in exactly one other language SHALL be converted at its
own boundary when it is the first word typed. No rule added to protect against fumbles SHALL make
such a word wait for a second word.

#### Scenario: An English word as the whole message
- **WHEN** the user types `ерфе` and a space on the Ukrainian layout, with nothing typed before it
- **THEN** the text SHALL be converted to `that` at that space
