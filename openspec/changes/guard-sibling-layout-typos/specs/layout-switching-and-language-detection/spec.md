## ADDED Requirements

### Requirement: Do not read a sibling layout's own letter as a typo

When the only language in which the typed keys form a dictionary word uses the same script as the language being typed, the one-edit typo test SHALL NOT count a substitution at a position where the two layouts produce different letters from the same key. Every other single edit SHALL count as it does today.

#### Scenario: The distinguishing letter is the only difference from a cognate

- **WHEN** the Russian layout is active and the user types the keys of the Ukrainian word `версія`, which appear as `версыя`
- **THEN** the system SHALL convert the word to `версія` and switch to the Ukrainian layout, although Russian has `версия` one substitution away

#### Scenario: Several distinguishing letters

- **WHEN** the Russian layout is active and the user types the keys of `інтерфейсі`, which appear as `ынтерфейсы`
- **THEN** the system SHALL convert the word

#### Scenario: A real typo elsewhere in the word still stops the conversion

- **WHEN** the typed word is one dropped, doubled, swapped or inserted letter away from a word of the language being typed, or one substitution away at a position where both layouts type the same letter
- **THEN** the system SHALL leave the word alone as a typo, as before

#### Scenario: A fumbled Ukrainian word is not handed to Russian

- **WHEN** the Ukrainian layout is active and the user mistypes a Ukrainian word so that its Russian-layout rendering is a Russian word, and the mistyped word is one edit from a Ukrainian word other than by a substitution at a distinguishing letter
- **THEN** the system SHALL leave the word alone

#### Scenario: Another script is unaffected

- **WHEN** the winner is English and the language being typed is Ukrainian or Russian, or the reverse
- **THEN** the one-edit typo test SHALL apply in full, as before

#### Scenario: Short words are unaffected

- **WHEN** the typed word is shorter than six letters
- **THEN** the one-edit typo test SHALL NOT be consulted, as before
