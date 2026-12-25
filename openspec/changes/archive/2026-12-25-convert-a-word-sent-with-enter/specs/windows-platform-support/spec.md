## ADDED Requirements

### Requirement: Hold an Enter that ends a word in the keyboard hook
The Windows build SHALL swallow, in its low-level keyboard hook, an Enter pressed while a word is buffered, and SHALL deliver it through the hold that queues keys during an automatic rewrite: the Enter first, with the Shift state recorded when it was pressed, then any keys typed behind it. The hold for an Enter SHALL be released within its own cap even if no rewrite begins.

#### Scenario: Converted and sent in a chat box
- **WHEN** a wrong-layout word is typed in a chat application's message box and Enter is pressed
- **THEN** the converted word SHALL be the text submitted, and exactly one message SHALL be sent

#### Scenario: Keys typed after the Enter
- **WHEN** the user goes on typing while the Enter is held
- **THEN** those keys SHALL arrive after the Enter, in order, none lost and none doubled

#### Scenario: A correct word sent with Enter waits only for the dictionary
- **WHEN** the user types a word that is left alone and presses Enter
- **THEN** the Enter SHALL be delivered once the dictionary has decided, without waiting for the password-field check, which runs after the Enter is delivered

#### Scenario: The read-back of a conversion before a held Enter
- **WHEN** a word is converted while its Enter is held
- **THEN** the read-back SHALL expect the converted word at the caret with no boundary after it

### Requirement: Hold a Tab that ends a word in the keyboard hook
The Windows build SHALL swallow, in its low-level keyboard hook, a Tab pressed while a word is buffered and neither Ctrl nor Alt is down, and SHALL deliver it through the same hold, in the same order and within the same cap as an Enter that ends a word.

#### Scenario: Converted before the focus moves
- **WHEN** a wrong-layout word is typed in a field and Tab is pressed
- **THEN** the converted word SHALL be in that field before the Tab is delivered, and exactly one Tab SHALL be delivered

#### Scenario: Keys typed after the Tab
- **WHEN** the user goes on typing while the Tab is held
- **THEN** those keys SHALL arrive after the Tab, in order, none lost and none doubled

### Requirement: Let the user switch the Enter and Tab holds off
The Windows build SHALL offer two switches in Settings, under Auto-fix: one for correcting a word sent with Enter, on by default, and one for correcting a word ended with Tab, off by default. With a switch off the key SHALL pass straight through and the word it ends SHALL be left as typed. Both switches SHALL be unavailable while Auto-fix is off, and a change SHALL take effect without restarting the app.

#### Scenario: Tab is off until asked for
- **WHEN** the app runs with settings that have never mentioned Tab
- **THEN** a Tab after a wrong-layout word SHALL NOT be held and the word SHALL NOT be converted

#### Scenario: Enter switched off
- **WHEN** the user switches off the correction of a word sent with Enter and sends a wrong-layout word with Enter
- **THEN** the Enter SHALL be delivered at once and the word SHALL be left as typed
