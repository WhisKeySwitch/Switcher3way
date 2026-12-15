# Spec Delta

## MODIFIED Requirements

### Requirement: Help window behavior
The help window SHALL render the guide with working in-page anchors, SHALL be resizable and reusable (reopening brings the existing window forward), and SHALL open external links in the user's default browser rather than inside the help window.

The help window SHALL close on Esc and on Cmd+W (the app has no application menu to carry Cmd+W, so the window answers both), and SHALL remember its size and position across launches rather than re-centering on every open.

#### Scenario: External link
- **WHEN** the user clicks a link to an external website inside the help window
- **THEN** the link SHALL open in the default browser and the help window SHALL keep showing the guide

#### Scenario: Closing the help window by keyboard
- **WHEN** the help window is open and the user presses Esc, or Cmd+W
- **THEN** the help window SHALL close

#### Scenario: Reopening after a resize
- **WHEN** the user resizes or moves the help window, closes it, and opens it again
- **THEN** the window SHALL reopen at its last size and position
