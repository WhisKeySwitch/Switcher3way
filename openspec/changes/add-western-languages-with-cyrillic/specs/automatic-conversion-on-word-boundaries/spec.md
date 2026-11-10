## ADDED Requirements

### Requirement: A letter the user typed does not become a digit or a hyphen
The system SHALL NOT convert a word into a rendering in which a key that typed a letter in the current layout types a digit or a hyphen in the target layout. French and Italian place letters on the digit row, and the Spanish, Italian and German layouts type a hyphen on a key where Bulgarian has a letter; such renderings pass as numbers or hyphenated words, and neither is the letter the user meant.

#### Scenario: A French typo is not converted into English with a digit in it
- **WHEN** the user types the French typo `érites` on the French layout, and its rendering on the US layout is `2rites`, whose letters are an English word
- **THEN** the system SHALL leave the word unchanged

#### Scenario: A Bulgarian letter is not converted into a hyphen
- **WHEN** keys typed on the Bulgarian layout render on the Italian layout as a hyphenated string, such as `e-te`, whose pieces the dictionary accepts
- **THEN** the system SHALL NOT treat that rendering as an Italian word

#### Scenario: Cyrillic punctuation keys still convert
- **WHEN** a word typed on a Cyrillic layout ends in a letter whose key types `.` or `,` on the target layout
- **THEN** the conversion SHALL proceed as before, because the rule concerns digits and hyphens only

### Requirement: Elided words are judged by their language's grammar
For French and Italian, as already for English, the system SHALL believe a dictionary's verdict on a word containing an apostrophe only when the word has the shape that language's elision produces — an elided article, pronoun or conjunction before a word (`l'eau`, `c'est`, `qu'il`, `jusqu'à`, `dell'anno`, `un'altra`, `po'`). Other apostrophe strings SHALL NOT count as words of those languages, whatever the dictionary answers for their pieces.

#### Scenario: A real elision is kept
- **WHEN** the user types `l'eau` on the French layout
- **THEN** the system SHALL treat it as a French word and leave it unchanged

#### Scenario: Apostrophe junk is not a target
- **WHEN** keys typed on a Cyrillic layout render on the French layout as an apostrophe string that is not an elision, such as `fr'd`
- **THEN** the system SHALL NOT treat that rendering as a French word

### Requirement: Dictionary answers that are not evidence
The system SHALL NOT treat a string as a word of a Latin-script language merely because the dictionary accepts it when the string is four or more letters made only of the Roman-numeral letters `i v x l c d m`: the macOS dictionaries of English, German, French, Spanish and Italian accept every such string. Such a string SHALL count as a word only if it is one of the real words of that language spelled with those letters.

#### Scenario: A Roman-numeral string is not a French word
- **WHEN** Bulgarian keys render on the French layout as `mdxd`
- **THEN** the system SHALL NOT treat it as a French word, and SHALL NOT convert the word into it
