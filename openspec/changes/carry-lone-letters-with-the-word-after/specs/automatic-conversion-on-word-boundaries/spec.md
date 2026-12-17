# Spec Delta

## ADDED Requirements

### Requirement: Lone letters follow the word converted after them
When a word is converted automatically, alone or with a phrase correction, the system SHALL also
convert the single-letter words typed immediately before the converted text, in the same rewrite,
when each of them is a one-letter word of the target language once re-rendered and is not a
one-letter word of the language of the layout it was typed on.

The walk SHALL stop at the first word that is not such a letter. A single-letter word SHALL NOT be
converted on its own, and SHALL NOT be converted when the phrase is locked to the language it was
typed in.

#### Scenario: A sentence that opens with one-letter words
- **WHEN** the user types `z p nj,j.` on the English layout, with Ukrainian installed and preferred
- **THEN** the text SHALL read `я з тобою`

#### Scenario: A letter that is a word where it was typed
- **WHEN** the user types `a` and then a Ukrainian word on the English layout
- **THEN** the word SHALL be converted and `a` SHALL stay

#### Scenario: A letter that becomes no word
- **WHEN** the user types `x` and then a Ukrainian word on the English layout
- **THEN** the word SHALL be converted and `x` SHALL stay

#### Scenario: A longer word between the letter and the conversion
- **WHEN** the user types `z plan` and then a Ukrainian word on the English layout
- **THEN** `z` SHALL stay
