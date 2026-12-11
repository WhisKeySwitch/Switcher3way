# Spec Delta

## ADDED Requirements

### Requirement: An ambiguous conversion takes the held words that read as the same language
When a word valid in more than one language is converted, by the phrase lock or by the ambiguity
preference, the system SHALL also convert the held words immediately before it whose recorded
readings include the chosen language, in the same rewrite. Words inside that span that are no word
in the layout they were typed on SHALL be converted with it.

A held word whose readings do not include the chosen language SHALL NOT be converted, and no word
before it SHALL be converted on this occasion. The conversion SHALL NOT lock the phrase: every word
it converts SHALL remain correctable by a later word that settles the phrase.

#### Scenario: A sentence of shared words typed on the English layout
- **WHEN** the user types `,enb p nj,j.` on the English layout, with Ukrainian and Russian installed and Ukrainian as the preferred language
- **THEN** the text SHALL read `бути з тобою` and the layout SHALL be Ukrainian

#### Scenario: A held word that reads as something else
- **WHEN** a held word that reads only as Russian is followed by an ambiguous word converted to Ukrainian by the preference
- **THEN** the held word SHALL stay as typed

#### Scenario: A later word settles the phrase the other way
- **WHEN** held words were converted to Ukrainian along with an ambiguous word, and the next word is valid only in Russian
- **THEN** the phrase correction toward Russian SHALL re-render all of them

#### Scenario: The phrase is locked to the typed language
- **WHEN** the phrase is locked to English and an ambiguous Ukrainian or Russian word is converted
- **THEN** no earlier word SHALL be converted
