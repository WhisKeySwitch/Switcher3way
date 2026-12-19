## ADDED Requirements

### Requirement: Do not keep the user's typing waiting for a reader that is behind
Keys held during an automatic rewrite SHALL NOT be kept waiting for a read-back that has not caught up with the screen. Once the replacement has been typed and read twice without a believable reading, the rewrite SHALL be treated as applied, the layout switched, and the held keys delivered in order.

The application MAY continue to read the text afterwards to record the outcome. It SHALL stop when the user types or asks for anything else.

#### Scenario: A page whose reader runs late
- **WHEN** a word is converted in a web page whose accessibility tree is several hundred milliseconds behind the field, and the user types the next word without pausing
- **THEN** the next word's characters appear after the converted word, in the new layout, without waiting for the reader to catch up

#### Scenario: A target whose caret can be counted
- **WHEN** a word is converted in a plain text box where the caret's position can be counted
- **THEN** the rewrite is verified and, if it landed wrong, repaired before any held key is delivered, as before

#### Scenario: The trigger is tapped while the outcome is still unknown
- **WHEN** the held keys have been delivered and the user taps the trigger to undo the conversion before a believable reading arrives
- **THEN** the undo starts without waiting for the reading

#### Scenario: The user types on while the outcome is still unknown
- **WHEN** the held keys have been delivered and the user types before a believable reading arrives
- **THEN** no further reading is taken for that rewrite, and the log records that its verification was abandoned

### Requirement: Make no repair after the user's keys have been delivered
A repair of a rewrite that landed wrong SHALL be made only while the user's keys are still held. Once they have been delivered, a reading that shows the rewrite landed wrong SHALL be reported in the log regardless of the debug-logging setting, SHALL NOT erase or retype anything, and SHALL end the phrase so that later corrections do not build on it.

#### Scenario: A wrong landing is seen only after the release
- **WHEN** the reader catches up after the held keys were delivered and shows the replacement beside the original
- **THEN** nothing on screen is changed by the application, the mismatch is logged, and the trigger does not offer to undo that conversion

#### Scenario: A wrong landing is seen at once
- **WHEN** the second reading, taken while keys are still held, is believed and shows the rewrite landed wrong
- **THEN** it is repaired as before and the held keys are delivered after the repair

### Requirement: Record how long the user's keys were held
Under debug logging, each hold SHALL record its duration and the number of keys queued during it, so that the cost of a rewrite to the typist can be read from the log.

#### Scenario: A hold with queued keys
- **WHEN** an automatic rewrite ends and three keys were typed during it
- **THEN** the log has one line giving the hold's length in milliseconds and the count of three
