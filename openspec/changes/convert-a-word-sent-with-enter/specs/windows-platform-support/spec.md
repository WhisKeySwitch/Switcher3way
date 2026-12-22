## ADDED Requirements

### Requirement: Hold an Enter that ends a word in the keyboard hook
The Windows build SHALL swallow, in its low-level keyboard hook, an Enter pressed while a word is buffered, and SHALL deliver it through the hold that queues keys during an automatic rewrite: the Enter first, with the Shift state recorded when it was pressed, then any keys typed behind it. The hold for an Enter SHALL be released within its own cap even if no rewrite begins.

#### Scenario: Converted and sent in a chat box
- **WHEN** a wrong-layout word is typed in a chat application's message box and Enter is pressed
- **THEN** the converted word SHALL be the text submitted, and exactly one message SHALL be sent

#### Scenario: Keys typed after the Enter
- **WHEN** the user goes on typing while the Enter is held
- **THEN** those keys SHALL arrive after the Enter, in order, none lost and none doubled

#### Scenario: The read-back of a conversion before a held Enter
- **WHEN** a word is converted while its Enter is held
- **THEN** the read-back SHALL expect the converted word at the caret with no boundary after it
