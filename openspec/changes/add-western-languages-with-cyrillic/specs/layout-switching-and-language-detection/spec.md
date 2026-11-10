## ADDED Requirements

### Requirement: Western languages are detected alongside Cyrillic ones
The system SHALL detect French and Italian on macOS when the user has enabled a layout for one of them together with a layout for at least one of Ukrainian, Russian and Bulgarian, with or without English. Each of the two SHALL take part in detection with the same per-language knowledge the Cyrillic languages have — a short-word list, a vowel set, and a dictionary self-check — and SHALL be admitted only after every two- and three-language combination containing it and a Cyrillic language has been measured against the real spell checker and layouts and cleared the same bar as English, Ukrainian and Russian: no correctly typed word moved, no word converted into the wrong text, and typo conversions no higher than the worst language of the shipped English, Ukrainian and Russian combination.

A language that does not clear the bar SHALL NOT be admitted, and its failing combinations SHALL be recorded. German and Spanish were measured and not admitted: each failed the typo bar in a three-language combination with Bulgarian (ru+bg+de, ru+bg+es, uk+bg+es). They SHALL have no per-language knowledge and SHALL take part in detection on the dictionary alone, as before this change.

#### Scenario: A Ukrainian word typed on the French layout is converted
- **WHEN** the user has French and Ukrainian layouts enabled, French is active, and the user types a Ukrainian word long enough to judge
- **THEN** the system SHALL convert the word to Ukrainian and switch to the Ukrainian layout

#### Scenario: An Italian word typed on the Russian layout is converted
- **WHEN** the user has Italian and Russian layouts enabled, Russian is active, and the user types an Italian word long enough to judge
- **THEN** the system SHALL convert the word to Italian and switch to the Italian layout

#### Scenario: Correct French stays untouched
- **WHEN** the user types a correctly spelled French word, including one with é, è, à, ç or a dead-key circumflex, on the French layout
- **THEN** the system SHALL leave both the text and the layout unchanged

#### Scenario: A declined language takes part on the dictionary alone
- **WHEN** the user has German or Spanish enabled together with a Cyrillic language
- **THEN** the system SHALL consult that language's dictionary as it did before this change, with no short-word list, vowel set or dictionary self-check, and the user guide SHALL NOT describe it as supported

#### Scenario: A Western language without a Cyrillic partner is not tuned
- **WHEN** the only enabled layouts are Latin-script, such as French and Italian
- **THEN** the system SHALL behave as it does for any Latin-only combination today, and the measurement SHALL report that combination without gating admission on it

### Requirement: Dead-key accents are read as the user sees them
When rendering the keys of a word in a layout, the system SHALL combine a dead key with the key that follows it into the character that layout produces for the pair, so that a word typed with dead-key accents (French `être`; Spanish `está`, though Spanish itself is not admitted) is judged as the word on screen in the layout it was typed on and in every candidate layout. A dead key that a layout cannot combine with the following key SHALL make that layout's rendering unavailable for the word rather than produce text the user did not see.

#### Scenario: A French word with a dead-key accent is kept
- **WHEN** the user types `être` on the French layout using the dead circumflex key
- **THEN** the system SHALL judge it as the French word `être` and SHALL leave it unchanged

#### Scenario: A Russian word typed on the French layout reaches Russian
- **WHEN** the user types, on the French layout, a Russian word whose keys include the French dead circumflex key
- **THEN** the Russian candidate SHALL be rendered from the same keys as if each had been pressed on the Russian layout, and the word SHALL be judged in Russian

#### Scenario: Replacing a word with a dead-key accent erases exactly that word
- **WHEN** a word the user typed with a dead-key accent is replaced (automatically or by the trigger)
- **THEN** the system SHALL erase exactly the characters of that word as shown on screen — one per composed character, not one per key — and no character before it

#### Scenario: Backspace over a composed accent
- **WHEN** the user types a dead key and a letter that combine into one accented character, then presses Backspace once
- **THEN** the system's record of the word SHALL lose that whole accented character, matching what the application removed

### Requirement: Latin ties that read the same are settled by the layout, not dropped
When a word typed on a Cyrillic layout is valid in two or more Latin-script languages and renders as the same text in each of their layouts, the system SHALL convert it, because the text is right whichever language is chosen. The target layout SHALL be the phrase's settled language when it is one of the tied ones, and otherwise the tied language whose layout comes first in the user's macOS input-source order. When the tied Latin languages render different texts, the system SHALL keep the word unless the phrase's settled language is one of them.

#### Scenario: English typed on Russian with English and Italian enabled
- **WHEN** English, Italian and Russian layouts are enabled, Russian is active, the user types `рщеуд` (the keys of `hotel`), and `hotel` is a word in both English and Italian
- **THEN** the system SHALL replace it with `hotel` and switch to whichever of the English and Italian layouts is listed first in macOS input sources, unless the phrase has settled into one of them

#### Scenario: A French–English tie with different texts keeps
- **WHEN** the keys render as a different word on the French (AZERTY) layout than on the US layout, both are valid, and the phrase has not settled into either language
- **THEN** the system SHALL leave the word unchanged

#### Scenario: Italian typed on the US layout stays on the US layout
- **WHEN** English and Italian layouts are enabled, the US layout is active, and the user writes an Italian phrase whose words type identically on both layouts
- **THEN** the system SHALL NOT switch to the Italian layout, because nothing on screen would change and moving between two Latin layouts that type the same letters is not a correction
