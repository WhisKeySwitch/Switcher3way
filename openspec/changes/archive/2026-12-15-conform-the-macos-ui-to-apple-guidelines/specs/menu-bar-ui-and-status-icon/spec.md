# Spec Delta

## ADDED Requirements

### Requirement: Status item is legible to assistive technology
The status-bar button SHALL carry an accessibility label, and a matching tooltip, that name the app, the active layout, and the current state (active, paused or disabled, or stopped by a fault), kept in step with the icon. The paused and fault states SHALL NOT be carried by the glyph alone.

#### Scenario: VoiceOver or a hover reads the status item
- **WHEN** VoiceOver focuses the status-bar button, or the pointer hovers it
- **THEN** it SHALL report the app name, the active layout, and the current state in words, not only the raw emoji of the icon

#### Scenario: The report tracks the state
- **WHEN** the app moves between active, paused or disabled, and stopped-by-a-fault
- **THEN** the accessibility label and tooltip SHALL change to name the new state

### Requirement: Reach About from the status menu
The status menu SHALL offer an About item. The app is a menu-bar accessory with no application menu, so the status menu is the only command surface; without this item the app's version, credits and licence are not reachable except by opening a Settings tab the user has no reason to open.

#### Scenario: Opening About from the menu
- **WHEN** the user opens the status menu and chooses About
- **THEN** the system SHALL present the app's About information (version, identity, credits/licence) without requiring the user to hunt through the Settings tabs
