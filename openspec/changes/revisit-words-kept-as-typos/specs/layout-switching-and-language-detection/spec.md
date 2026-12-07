## ADDED Requirements

### Requirement: Revisit a word kept as a typo when the phrase settles

A word left alone as a likely typo, although its keys form a dictionary word in exactly one other language, SHALL be converted when a later word of the same phrase settles the phrase in that language. The system SHALL NOT convert it on any other evidence.

#### Scenario: The next word settles the phrase

- **WHEN** the Russian layout is active, the user types the keys of `привіт` (shown as `привыт` and kept as a typo), and a later word of the phrase converts to Ukrainian
- **THEN** the system SHALL convert `привыт` to `привіт` in the same correction

#### Scenario: Two kept words agree

- **WHEN** a word has been kept as a typo while reading as Ukrainian, and a later word of the same phrase is about to be kept the same way and also reads as Ukrainian
- **THEN** the system SHALL convert both and switch to the Ukrainian layout

#### Scenario: A same-text word agrees with a kept word

- **WHEN** a word has been kept as a typo while reading as Ukrainian, and a later word is spelled the same on both layouts and is a word only in Ukrainian
- **THEN** the system SHALL switch to the Ukrainian layout and convert the kept word

#### Scenario: Two same-text words alone change nothing

- **WHEN** two words of a phrase are each spelled the same on both layouts and valid only in the other language, and no other word of the phrase reads as that language
- **THEN** the system SHALL leave the text and the layout alone, as before

#### Scenario: A real typo stays

- **WHEN** a word has been kept as a typo and the phrase carries on with words of the language being typed
- **THEN** the system SHALL leave the word as typed

#### Scenario: The phrase settles elsewhere

- **WHEN** a word has been kept as a typo while reading as one language, and the phrase settles in a different language
- **THEN** the system SHALL leave the word as typed

#### Scenario: A word alone

- **WHEN** a word kept as a typo is the only word of its phrase
- **THEN** the system SHALL leave it as typed

### Requirement: A line break ends the phrase

On Windows, Enter or Tab SHALL end the current phrase whether or not a word is in progress.

#### Scenario: Enter after a space

- **WHEN** the user types a word, a space, and then Enter
- **THEN** the system SHALL forget the phrase, and SHALL NOT use its language or its words to decide or correct anything on the next line
