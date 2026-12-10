## ADDED Requirements

### Requirement: A phrase correction does not turn a rescued word into a non-word

When a phrase correction spans a word that was converted by the gibberish rescue, the system SHALL re-render that word toward the correction's language only if the re-rendered text is a word of that language. Otherwise the word SHALL be left exactly as it is on screen, and the rest of the correction SHALL proceed.

#### Scenario: A name in the middle of a sentence

- **WHEN** the user types `Microsoft Store була` on the Ukrainian layout, `Ьшскщіщае` is rescued to `Microsoft`, and `була` then settles the phrase as Ukrainian
- **THEN** `Microsoft` stays `Microsoft`

#### Scenario: A rescue that the phrase really overturns

- **WHEN** a word was rescued into one language and a phrase correction toward another language re-renders it as a dictionary word of that language
- **THEN** the word is converted with the rest of the correction, as before
