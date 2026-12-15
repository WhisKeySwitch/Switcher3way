# Menu Bar UI and Status Icon

## Purpose

Provides the app's primary control surface: a menu-bar status item whose icon mirrors the currently active keyboard layout, and a menu exposing feature toggles, permission status, settings, and quit. This is how users see and control the app, which has no Dock presence.

## Requirements

### Requirement: Display active layout as status icon
The system SHALL display an emoji flag in the menu bar representing the currently active keyboard layout, resolved from the layout's language code rather than from substrings of its identifier.

The status icon SHALL also distinguish the states in which the app is not correcting text, because its working state produces nothing on screen and is therefore indistinguishable from a broken one. Those states are: **paused or disabled** by the user, and **not working** because a required permission or the event tap has been lost. A deliberate choice and a fault SHALL NOT look the same.

#### Scenario: Layout with a known language code
- **WHEN** the active layout's language code maps to a flag
- **THEN** that flag is shown as the status-bar icon

#### Scenario: Paused or disabled by the user
- **WHEN** the user has paused or disabled the app
- **THEN** the status icon SHALL indicate that deliberate state alongside the layout flag

#### Scenario: Not working through a fault
- **WHEN** monitoring has stopped because a permission was revoked or the event tap cannot run
- **THEN** the status icon SHALL indicate a fault, distinguishably from the paused and disabled states

### Requirement: Track system-initiated layout changes
The status icon SHALL update when the active input source changes for any reason, including switches initiated outside the app, by observing the system input-source-changed notification and additionally refreshing on a periodic safety timer.

#### Scenario: User switches layout via the system shortcut
- **WHEN** the active input source changes through the macOS layout switcher
- **THEN** the status icon updates to the new layout's flag

### Requirement: Provide feature toggles in the status menu
The status menu SHALL expose a "Quick toggles" group containing automatic conversion (labeled "Auto-fix as I type"), key sound, and caret flag, each reflecting its current persisted state and labeled without beta suffixes (beta badges remain only in Settings). The remote-desktop toggle SHALL only appear when its beta flag is enabled.

#### Scenario: Toggling a feature from the menu
- **WHEN** the user clicks a feature toggle in the status menu
- **THEN** the setting is persisted and the menu item's checked state reflects the new value

#### Scenario: Remote-desktop beta hidden
- **WHEN** the remote-desktop beta flag is not enabled
- **THEN** the remote-desktop toggle does not appear in the menu

#### Scenario: No beta labels in the menu
- **WHEN** the user opens the status menu
- **THEN** no toggle label contains a "(beta)" suffix

### Requirement: Rebuild menu on state changes
The system SHALL rebuild the status menu when the interface language changes or when menu-relevant state changes, so that labels and check states remain accurate.

#### Scenario: Interface language changed
- **WHEN** the interface language changes
- **THEN** the menu is rebuilt with localized labels

### Requirement: Show version and app identity in the menu
The status menu SHALL display the app's version (with a development tag when present) inside the status header row rather than as a separate disabled top item. Update-check, support, and repository links SHALL NOT appear in the menu.

#### Scenario: Menu opened
- **WHEN** the user opens the status menu
- **THEN** the current version string is visible within the status header and no update/support items are present

### Requirement: Status-first menu header
The status menu SHALL open with a header row showing the currently active layout (short badge plus layout name), a one-line reminder of the manual trigger, and the app version. The layout name SHALL be consistent with the app's effective interface language: when the interface language differs from the macOS system language, a language-neutral name derived from the input-source ID SHALL be shown instead of the system-localized name.

#### Scenario: Header reflects the active layout
- **WHEN** the user opens the menu while the U.S. layout is active
- **THEN** the header SHALL show the U.S. layout's badge and name, the trigger reminder, and the version

#### Scenario: Interface language differs from system language
- **WHEN** the macOS system language is Russian and the app's interface language is English
- **THEN** the header SHALL show the layout's language-neutral name (e.g. "Russian"), not the Russian system-localized name

### Requirement: Pause with durations
The menu SHALL replace the "Enable Switcher3way" checkbox with a "Pause Switcher3way" submenu offering 30 minutes, 1 hour, and until-restart durations. While paused, the status icon SHALL visibly indicate the paused state, and the menu item SHALL become "Resume". Timed pauses SHALL re-enable the app automatically when the duration elapses.

#### Scenario: Timed pause elapses
- **WHEN** the user pauses for 30 minutes and the interval passes
- **THEN** the app SHALL resume monitoring automatically and the status icon SHALL return to the active-layout indicator

#### Scenario: Paused state is visible
- **WHEN** the app is paused
- **THEN** the status icon SHALL differ from the normal layout flag so a disabled switcher never looks enabled

#### Scenario: Manual resume
- **WHEN** the user selects Resume while paused
- **THEN** monitoring SHALL restart immediately regardless of remaining pause time

### Requirement: Help menu item
The status menu SHALL contain a localized Help item, placed after Settings…, with the standard ⌘? key equivalent, that opens the in-app help window.

#### Scenario: Opening help from the menu
- **WHEN** the user selects Help in the status menu
- **THEN** the help window SHALL open showing the user guide in the interface language

### Requirement: Conditional permissions menu item
The "Check Permissions…" item SHALL appear in the menu whenever a required permission is missing — whether it was never granted or has since been revoked — and SHALL open the onboarding checklist window. When a permission has been lost while the app was running, the menu SHALL additionally say plainly that the app has stopped working and name what is missing, rather than relying on the user noticing an item that is merely present.

#### Scenario: Permissions healthy
- **WHEN** both required permissions are granted
- **THEN** the menu SHALL NOT contain a permissions item

#### Scenario: Permissions broken
- **WHEN** a required permission is missing
- **THEN** the menu SHALL contain the permissions item and selecting it SHALL open the onboarding window

#### Scenario: Permission revoked while running
- **WHEN** a permission is withdrawn while the app is running
- **THEN** the menu SHALL state that the app has stopped correcting text and name the missing permission, in a form that is legible rather than a disabled grey label

### Requirement: Check-for-updates menu item
The status menu SHALL include a localized "Check for Updates…" item in the utility group that triggers a user-initiated update check. While a check or an update installation is in progress the item SHALL be disabled and indicate the in-progress state.

#### Scenario: User checks for updates from the menu
- **WHEN** the user selects "Check for Updates…" from the status menu
- **THEN** the system SHALL run an interactive update check and report the result (update prompt, up to date, or error)

#### Scenario: Item disabled while busy
- **WHEN** an update check or installation is already running
- **THEN** the menu item SHALL be disabled and reflect that work is in progress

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
