## ADDED Requirements

### Requirement: A read-back that is behind the screen is not treated as a mismatch

On Windows, the verification of a rewrite SHALL judge only a reading of the target's text that reflects the rewrite. Where the caret's position cannot be counted, a reading that shows the text as it was before the rewrite, or a moment of the rewrite in progress, or anything at all when the reading taken before the rewrite did not show the word just typed, SHALL be waited on for a bounded time and SHALL NOT cause the rewrite to be undone. A conversion that landed as intended SHALL NOT be put back because the target was slow to report its text.

#### Scenario: A form that re-renders as you type

- **WHEN** the user types a wrong-layout word in a text box on a web page whose accessibility tree runs behind the field, and the app converts it
- **THEN** the converted word stays, and the rewrite is logged `Ok` once the reader shows it, or `Unverified` if it never does

#### Scenario: A plain multi-line text box

- **WHEN** the user types a wrong-layout word on a line after a line break in a multi-line text box in Chrome or Edge
- **THEN** the converted word stays and the rewrite is logged `Ok`

#### Scenario: The replacement lands beside the original

- **WHEN** the old text is not removed and the replacement arrives next to it
- **THEN** the rewrite is reported as a mismatch and the replacement is removed, leaving the original, as before

#### Scenario: The reader still shows the rewrite half done when the wait ends

- **WHEN** the reading taken before the rewrite was current, the caret cannot be counted, and after the bounded wait the reader still shows the old text partly erased or the new text partly typed
- **THEN** the rewrite is reported as a mismatch and nothing further is typed or erased, because a late reader and a rewrite that stopped half way cannot be told apart and need opposite repairs

#### Scenario: A target whose caret can be counted

- **WHEN** the target reports the caret's position, as Notepad does
- **THEN** the verification judges the second reading as it did before, and a replacement that landed short or wrong is repaired

### Requirement: The Store build's update check points to the Store

On a packaged build, "Check for updates" SHALL tell the user that updates are delivered by the Microsoft Store and SHALL offer to open the app's Store page. It SHALL NOT say that the app is up to date. The packaged build SHALL NOT query the Store or any network service for updates, and SHALL NOT download or install an update itself.

#### Scenario: The user checks for updates on the Store build

- **WHEN** the user chooses "Check for updates" on a packaged build
- **THEN** a window says that updates come from the Microsoft Store, shows the installed version, and offers "Open Microsoft Store"

#### Scenario: No connection is made

- **WHEN** the user chooses "Check for updates" on a packaged build
- **THEN** the app itself makes no network request, and the listing's statement that the Store build makes no network connections remains true

### Requirement: The log folder shown is the log folder used

On Windows, the log path shown in Settings and the folder opened by "Open log folder" SHALL be the place where the running build writes its log, including when a packaged build's data folder is redirected by the system.

#### Scenario: A clean Store install

- **WHEN** the packaged build writes its log under the package's `LocalCache\Roaming` folder and the user presses "Open log folder"
- **THEN** that folder opens, and the path shown in Settings is the same one

#### Scenario: An install that had the direct-download build first

- **WHEN** `%APPDATA%\Switcher3way` already existed before the packaged build first ran
- **THEN** the log is written there, that path is shown, and that folder opens
