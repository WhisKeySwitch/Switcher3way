## ADDED Requirements

### Requirement: Record the state of Caps Lock, not a press of it
The Windows build records, with every key it buffers, whether Caps Lock was on. That record decides
the case of the letter when the word is rendered, and a word with any key recorded under Caps Lock
is judged by the Caps Lock rules: its capitals mean nothing, so a second capital is not lowered and
the two-capitals correction does not apply.

The Windows build SHALL record Caps Lock as on for a key only when the lock is on at the time the
key is pressed. It SHALL NOT record it as on because the Caps Lock key, or any other key, was
pressed or released shortly before.

#### Scenario: The first word after Caps Lock is switched off
- **WHEN** Caps Lock is switched on and off again, and a wrong-layout word is then typed with Shift on its first letter
- **THEN** the converted word SHALL begin with a capital

#### Scenario: A word typed under Caps Lock
- **WHEN** a wrong-layout word is typed with Caps Lock on, including a word that is not the first typed since the lock was switched on
- **THEN** the converted word SHALL be in capitals, as it was on screen

#### Scenario: Two capitals after Caps Lock was used
- **WHEN** Caps Lock is off, the two-capitals correction is switched on, and a word of the active layout's language is typed with two leading capitals straight after Caps Lock was switched off
- **THEN** the system SHALL correct the second capital, and SHALL NOT refuse with the reason that Caps Lock is on

#### Scenario: Shift released just before the next letter
- **WHEN** Caps Lock is off and a word is typed with Shift released immediately before its second letter
- **THEN** the system SHALL record the second letter as typed without Caps Lock
