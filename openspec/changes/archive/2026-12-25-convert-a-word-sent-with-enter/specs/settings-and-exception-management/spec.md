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

## MODIFIED Requirements

### Requirement: Present Settings as a native macOS 13+ preferences window
The Settings window SHALL use toolbar-style icon tabs in the order General, Auto-fix, Exceptions, Advanced, About, and SHALL present its controls as grouped form sections using switches (NSSwitch) for boolean options instead of bare checkboxes. The tab previously named "Auto-conversion" SHALL be labeled "Auto-fix".

#### Scenario: Opening Settings shows toolbar tabs
- **WHEN** the user opens the Settings window
- **THEN** the window SHALL show icon toolbar tabs labeled General, Auto-fix, Exceptions, Advanced, and About in that order, with the active tab highlighted

#### Scenario: Boolean options render as switches
- **WHEN** any tab displays a boolean preference (e.g. launch at login, automatic conversion)
- **THEN** the option SHALL be rendered as a switch inside a grouped section, and toggling it SHALL persist the value exactly as the previous checkbox did

### Requirement: Unified exceptions list with segmented filter
The Exceptions tab SHALL present the three exception lists (denied apps, never-convert words, always-convert words) as one full-height list controlled by a segmented filter whose segments show live item counts, with a search field that filters the visible list and an explicit add button ("+ Add app…" for the Apps segment, a text-entry affordance for the word segments).

#### Scenario: Switching segments
- **WHEN** the user selects the "Never convert" segment
- **THEN** the list SHALL show only never-convert words and the add affordance SHALL switch to word entry

#### Scenario: Adding an app via the picker
- **WHEN** the user clicks "+ Add app…" on the Apps segment and chooses an application
- **THEN** the app SHALL be appended to the denied-app list using the same persisted representation as today

#### Scenario: Searching within a segment
- **WHEN** the user types in the search field
- **THEN** the list SHALL show only entries matching the query, and clearing the query SHALL restore the full list
