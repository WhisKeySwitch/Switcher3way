## MODIFIED Requirements

### Requirement: Do not attempt a replacement that cannot succeed
Where the boundary that ended a word has already reached the application and the replacement cannot reproduce it, the system SHALL decline the conversion rather than attempt it. A failed attempt leaves the text unchanged anyway and adds a rewrite, a verification failure, an undo and an interruption. An Enter or a Tab held before delivery is not in the text, so this requirement does not decline it.

#### Scenario: A word ended by a key whose character cannot be re-typed
- **WHEN** a word is completed by a boundary that has already reached the application and that the injection method used for text cannot reproduce — an Enter or a Tab that could not be held because the hold is switched off or unavailable
- **THEN** the system SHALL leave the text and layout unchanged, SHALL record why in the diagnostic log, and SHALL NOT begin a replacement
- **AND** SHALL NOT raise a failure notification, because nothing failed — the app declined

#### Scenario: Reproducing the boundary as a keystroke is not a substitute
- **WHEN** a boundary character has already been delivered and cannot be injected as text
- **THEN** the system SHALL NOT re-issue it as a key press in order to proceed, because the same key means different things in different targets — inserting a line break in an editor, and submitting in a message box where it has already been pressed once — and the two cannot be told apart before acting

#### Scenario: Ordinary word boundaries are unaffected
- **WHEN** a word is completed by a space
- **THEN** conversion SHALL proceed exactly as before

## ADDED Requirements

### Requirement: Hold the Enter that ends a word
When the user presses Enter while a word is buffered, the system SHALL hold the Enter back until the word has been decided, convert the word exactly when it would be converted after a space, replacing only the word, and then deliver the Enter exactly once, on every path. An Enter with no word buffered SHALL pass through at once.

#### Scenario: A single wrong-layout word sent with Enter
- **WHEN** the user types a word on the wrong layout that the system would convert after a space, and presses Enter
- **THEN** the system SHALL replace the word with its conversion, switch the layout, and then deliver the Enter once

#### Scenario: A short word sent alone
- **WHEN** the user types a word that the system would hold for the next word after a space, and presses Enter
- **THEN** the system SHALL leave it as typed and deliver the Enter at once, as it does today

#### Scenario: Numeric keypad Enter
- **WHEN** the user ends a wrong-layout word with the numeric keypad's Enter
- **THEN** the system SHALL treat it exactly as the main Enter key

### Requirement: Deliver a held Enter as it was pressed, without needless delay
A held Enter SHALL be delivered with the modifier state it was pressed with. When the decision leaves the text unchanged the Enter SHALL wait for nothing but the decision itself. When the decision fails, times out or is overtaken by a focus change, the Enter SHALL be delivered and the word left as typed.

#### Scenario: A correct word sent with Enter
- **WHEN** the user types a word that the system leaves alone and presses Enter
- **THEN** the Enter SHALL be delivered once, as soon as the decision is made

#### Scenario: Shift released before delivery
- **WHEN** the user presses Shift+Enter after a word and releases Shift before the held Enter is delivered
- **THEN** the system SHALL deliver Shift+Enter, not Enter

#### Scenario: The decision does not arrive
- **WHEN** a held Enter has waited longer than its cap without a decision
- **THEN** the system SHALL deliver the Enter, leave the word as typed, and record why in the diagnostic log regardless of the debug setting

### Requirement: No undo after an Enter-held conversion
A conversion followed by its held Enter SHALL NOT be undoable by the trigger, because the Enter may have submitted the text. The system SHALL clear its buffers, seed no candidate cycle, and its conversion feedback SHALL NOT offer an undo.

#### Scenario: The trigger after an Enter-held conversion
- **WHEN** the user presses the trigger after a conversion that was followed by its held Enter
- **THEN** the system SHALL NOT erase or retype anything

### Requirement: Hold the Tab that ends a word
When the user presses Tab while a word is buffered, the system SHALL treat it as it treats an Enter that ends a word: hold it back until the word has been decided, convert the word exactly when it would be converted after a space, replacing only the word, deliver the Tab exactly once with the Shift state it was pressed with, on every path and within the same limit, and offer no undo afterwards.

#### Scenario: A wrong-layout word followed by Tab
- **WHEN** the user types a word on the wrong layout that the system would convert after a space, and presses Tab
- **THEN** the system SHALL replace the word with its conversion, switch the layout, and then deliver the Tab once

#### Scenario: Shift+Tab after a word
- **WHEN** the user presses Shift+Tab after a word and releases Shift before the held Tab is delivered
- **THEN** the system SHALL deliver Shift+Tab, not Tab

#### Scenario: Tab with no word buffered
- **WHEN** the user presses Tab after a space, on an empty line, or after the focus has moved
- **THEN** the system SHALL deliver the Tab at once and SHALL NOT hold it

#### Scenario: Switching windows
- **WHEN** the user presses Alt+Tab or Ctrl+Tab after a word (Cmd+Tab, Ctrl+Tab or Option+Tab on macOS)
- **THEN** the system SHALL NOT hold the key and SHALL NOT convert the word
