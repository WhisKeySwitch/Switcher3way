## ADDED Requirements

### Requirement: Switches for correcting a word sent with Enter or ended with Tab on macOS
The macOS Settings window SHALL offer two switches on the Auto-fix tab, below the capital correction: one for correcting a word sent with Enter, on by default, and one for correcting a word ended with Tab, off by default. With a switch off the key SHALL pass straight through and the word it ends SHALL be left as typed. A change SHALL take effect from the next key typed, without restarting the app.

#### Scenario: Tab is off until asked for
- **WHEN** the app runs with preferences that have never stored the Tab switch
- **THEN** a Tab after a wrong-layout word SHALL NOT be held and the word SHALL NOT be converted

#### Scenario: Enter switched off
- **WHEN** the user switches off the correction of a word sent with Enter and sends a wrong-layout word with Enter
- **THEN** the Enter SHALL be delivered at once and the word SHALL be left as typed

#### Scenario: Auto-fix off
- **WHEN** the user switches Auto-fix off
- **THEN** both switches SHALL be shown as unavailable, and SHALL become available again when Auto-fix is switched on

#### Scenario: Read by VoiceOver
- **WHEN** VoiceOver moves to either switch
- **THEN** it SHALL read the switch's row title as its name
