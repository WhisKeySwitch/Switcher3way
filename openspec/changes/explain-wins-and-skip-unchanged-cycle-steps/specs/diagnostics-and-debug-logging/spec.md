# Spec Delta

## ADDED Requirements

### Requirement: Record the reason for every automatic conversion
When debug logging is enabled, every automatic conversion SHALL be preceded by a decision line that
names the language chosen and the word as each candidate layout renders it, with the renderings a
dictionary validated marked. This SHALL hold for the ordinary case of a single dictionary winner as
it does for refusals, holds, ambiguities and rescues. A conversion the user later undoes is the one
decision that most needs explaining, and without this line the log records that it happened and
nothing about why.

The line is word-level text and falls under "Never record typed characters before the password
guard has run": it SHALL be written only on the path the guard has already cleared.

#### Scenario: A single language validates the word
- **WHEN** debug logging is on and a word is converted because exactly one other language validates it
- **THEN** the log SHALL contain, before the conversion line, a decision line giving the winning language and each layout's rendering of the word

#### Scenario: Debug logging off
- **WHEN** debug logging is off and a word is converted
- **THEN** no decision line and no rendering SHALL be written anywhere
