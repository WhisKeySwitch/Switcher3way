## MODIFIED Requirements

### Requirement: Abort conversion when the user keeps typing
While a conversion is rewriting a word, the system SHALL hold back the keys the user types and deliver them once the rewrite and its layout switch are complete, in the order they were typed, so that no key lands inside the word being rewritten. Synthetic events emitted by the retype engine itself SHALL NOT count as user input and SHALL NOT be held. If a real keystroke arrives after the word boundary but before the hold has begun, the system SHALL NOT start the rewrite. If the hold cannot be set up, the system SHALL fall back to aborting the in-flight conversion as soon as a real keystroke is detected. An aborted conversion SHALL restore any characters it already erased, so the on-screen text is never left partially deleted, and SHALL be treated as not having happened: no exception-list, undo-cycle, or conversion bookkeeping may record it. A hold SHALL end within a bounded time even if the rewrite does not finish, and the log SHALL record how many keys were held, never which.

#### Scenario: User types during the rewrite
- **WHEN** a conversion is rewriting a word and the user presses keys before the replacement has been fully inserted
- **THEN** the system SHALL hold those keys and deliver them after the replacement and the layout switch, in order, so they appear after the converted word and render in its layout

#### Scenario: A key typed before the hold begins
- **WHEN** the user presses a key after the word boundary but before the hold has begun
- **THEN** the system SHALL NOT erase or rewrite anything, and the text SHALL remain exactly as typed

#### Scenario: User types during the injection window
- **WHEN** the hold could not be set up, and the user presses a key before the replacement has been fully injected
- **THEN** the system SHALL stop injecting further backspaces or text, and restore any already-erased characters

#### Scenario: A stuck rewrite does not keep the keyboard
- **WHEN** a hold has lasted longer than its bound
- **THEN** the system SHALL end the hold and deliver the held keys

#### Scenario: No concurrent typing
- **WHEN** a conversion runs to completion without any real keystroke arriving during it
- **THEN** the system SHALL replace the word exactly as before this change
