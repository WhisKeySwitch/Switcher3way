## ADDED Requirements

### Requirement: A known abbreviation does not settle on its own

Where a held short word may be converted alone because it has no vowel of the language it was typed in, the system SHALL NOT do so when the word is a known vowel-less abbreviation of that language. Such a word SHALL be held for the phrase like any other short word.

#### Scenario: A unit after a number

- **WHEN** the user types `2 шт` and a space on the Ukrainian or Russian layout
- **THEN** the text stays `2 шт` and the layout does not change

#### Scenario: Keyboard noise still settles

- **WHEN** the user types `щт` (the keys of `on`) and a space on the Ukrainian layout, on a build where the vowel-less rule is on
- **THEN** the word converts to `on`, as before

#### Scenario: The abbreviation inside wrong-layout English

- **WHEN** the user types an English phrase on a Cyrillic layout and one of its words lands as `шт`
- **THEN** that word is held and converts to `in` together with the phrase once a later word settles it as English

### Requirement: The exception list applies to held words

The system SHALL NOT convert a word on the user's never-convert list when a run of held words is settled, whatever caused the settlement. The other words of the run SHALL convert as before.

#### Scenario: A listed word in a held run

- **WHEN** `шт` is on the never-convert list and the user types it between two short words that settle the phrase as English
- **THEN** `шт` stays as typed
