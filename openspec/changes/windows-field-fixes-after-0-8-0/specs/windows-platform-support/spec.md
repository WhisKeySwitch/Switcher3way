## ADDED Requirements

### Requirement: Verify a rewrite correctly after a line break

On Windows, the verification of a rewrite SHALL compare the text that is at the caret, in a multi-line text box as in a single-line one. A conversion that landed as intended SHALL NOT be reported as a mismatch, and SHALL NOT be put back, because the box holds a line break before the word.

#### Scenario: A word on the second line of a web form

- **WHEN** the user types a wrong-layout word on a line after a line break in a multi-line text box in Chrome or Edge, and the app converts it
- **THEN** the converted word stays, and the rewrite is logged `Ok` or `Unverified`, not `Mismatch`

#### Scenario: A real mismatch is still caught

- **WHEN** the replacement text does not arrive, or arrives beside the original
- **THEN** the rewrite is reported as a mismatch and the original is put back, as before

### Requirement: Find a selection the focused element does not report

On Windows, when the manual trigger is pressed with nothing in the keystroke buffer, the system SHALL attempt to read the selection by copying unless an element that holds the caret says that nothing is selected. An answer from an element that is not an edit area SHALL be treated as unknown.

#### Scenario: A word selected in a rich-text editor inside a page

- **WHEN** the user selects a word in Roundcube's HTML editor and presses the trigger
- **THEN** the selected word is converted

#### Scenario: Nothing selected

- **WHEN** nothing is selected and the buffer is empty
- **THEN** the system says there is nothing to convert, as before, and the clipboard is left as it was

### Requirement: The Store build's update check asks the Store

On a packaged build, "Check for updates" SHALL ask the Microsoft Store whether an update is available and SHALL tell the user the answer. The app SHALL NOT download or install an update itself.

#### Scenario: A newer version is on the Store

- **WHEN** the user chooses "Check for updates" on a packaged build older than the Store's
- **THEN** the app says that an update is available and offers to open the Store page

#### Scenario: The Store cannot be asked

- **WHEN** the Store query fails or times out
- **THEN** the app says that it could not check and offers to open the Store page, and does not say the app is up to date

### Requirement: The log folder shown is the log folder used

On Windows, the log path shown in Settings and the folder opened by "Open log folder" SHALL be the place where the running build writes its log, including when a packaged build's data folder is redirected by the system.

#### Scenario: A clean Store install

- **WHEN** the packaged build writes its log under the package's `LocalCache\Roaming` folder and the user presses "Open log folder"
- **THEN** that folder opens, and the path shown in Settings is the same one
