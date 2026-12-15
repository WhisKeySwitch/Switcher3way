# Spec Delta

## ADDED Requirements

### Requirement: Settings window closes by keyboard and names its controls
The Settings window SHALL close on Esc and on Cmd+W; the app has no application menu to carry Cmd+W, so the window itself answers both keys. The window title SHALL reflect the selected tab. Each switch and popup SHALL carry an accessibility label taken from its visible row title.

#### Scenario: Closing the window by keyboard
- **WHEN** the Settings window is open and the user presses Esc, or Cmd+W
- **THEN** the window SHALL close

#### Scenario: The title follows the tab
- **WHEN** the user switches between the toolbar tabs
- **THEN** the window title SHALL show the selected tab's name (General, Auto-fix, Advanced, About)

#### Scenario: VoiceOver names a control
- **WHEN** VoiceOver focuses a switch or popup in any tab
- **THEN** it SHALL announce the control's row-title name together with its state, not only "on/off, switch"

### Requirement: Exceptions list removal interactions
Beyond the remove button, the exceptions list SHALL support Delete-key removal of the selected row or rows, non-contiguous (Cmd-click) and range (Shift-click) multi-selection, and a right-click contextual menu containing Remove. Every removal path SHALL honor the protected-password-manager guard, and the remove button SHALL carry an accessibility label rather than being announced as its "−" glyph.

#### Scenario: Removing with the Delete key
- **WHEN** the user selects one or more removable rows and presses Delete or Backspace
- **THEN** those rows SHALL be removed with the same persistence as the remove button, and any protected row in the selection SHALL be left in place

#### Scenario: Multi-selecting rows
- **WHEN** the user Cmd-clicks or Shift-clicks several rows and removes them
- **THEN** all selected removable rows SHALL be removed together

#### Scenario: Right-clicking a row
- **WHEN** the user right-clicks a row
- **THEN** a contextual menu SHALL appear offering Remove, disabled when the row is protected

#### Scenario: A protected row resists every removal path
- **WHEN** the user tries to remove a protected password-manager row via Delete, via multi-selection, or via the context menu
- **THEN** the row SHALL remain, exactly as it does when the remove button is used
