# Permission and Startup Lifecycle

## Purpose

The system SHALL manage app startup, permission checks, and monitoring state so that keyboard monitoring can operate only when the required macOS permissions are available.

## Requirements

### Requirement: Check permissions during startup
The system SHALL verify Accessibility and Input Monitoring permissions when the app launches and SHALL guide the user through granting them via a single persistent onboarding checklist window instead of sequential modal alerts.

These permissions are continuing preconditions, not a one-time gate. The system SHALL NOT treat a successful check at launch as evidence that monitoring still works later.

#### Scenario: Start monitoring when permissions are granted
- **WHEN** the app launches and both required permissions are already available
- **THEN** the system SHALL start keyboard monitoring and continue normal operation without showing the onboarding window

#### Scenario: Prompt for missing permissions
- **WHEN** the app launches and one or more required permissions are missing
- **THEN** the system SHALL present the onboarding checklist window before enabling monitoring

### Requirement: Synchronize login item state
The system SHALL keep the app’s login-item registration consistent with the user’s launch-at-login preference.

#### Scenario: Register login item when enabled
- **WHEN** the user enables launch-at-login
- **THEN** the system SHALL register the app as a login item

#### Scenario: Unregister login item when disabled
- **WHEN** the user disables launch-at-login
- **THEN** the system SHALL remove the app from the login-item registration

### Requirement: Rebuild the UI after lifecycle changes
The system SHALL refresh the menu and status UI when settings or permission state change so that the user sees the current state.

#### Scenario: Refresh the app menu after settings changes
- **WHEN** the user changes a setting that affects the menu or status indicators
- **THEN** the system SHALL rebuild the menu and update the visible state

### Requirement: Onboarding checklist window
The system SHALL present a single persistent checklist window covering both permissions, with a live-updating status for each, replacing the chained modal alerts.

#### Scenario: Live grant detection
- **WHEN** the user grants a permission while the checklist is open
- **THEN** the checklist SHALL reflect the new state within a few seconds without the user returning to the app

#### Scenario: Input Monitoring restart notice
- **WHEN** Input Monitoring is granted
- **THEN** the app SHALL restart itself, because macOS requires it before the grant takes effect

#### Scenario: Closing loses nothing
- **WHEN** the user closes the onboarding window with permissions still missing
- **THEN** the app SHALL continue running in its limited state, SHALL continue watching for the missing permissions to be granted, and the window SHALL be reopenable with current status shown
- **AND** a permission granted after the window is closed SHALL start monitoring without the user relaunching the app

#### Scenario: All permissions granted
- **WHEN** both permissions are granted
- **THEN** the checklist SHALL show a completed state and monitoring SHALL be running

### Requirement: Detect that monitoring has stopped working

While monitoring is supposed to be active, the system SHALL periodically confirm that it actually is — that the required permissions are still held and that the event tap is still enabled. A check performed only at launch SHALL NOT be treated as evidence of the current state.

macOS revokes these grants on its own — a changed code signature is enough — and users toggle them off. Both happened during development of this app.

#### Scenario: A permission is revoked while the app runs

- **WHEN** Accessibility or Input Monitoring is withdrawn while the app is running
- **THEN** the system SHALL detect it within a short, bounded time rather than continuing to believe it is working

#### Scenario: The event tap is disabled by the system

- **WHEN** the event tap is disabled while the permissions are still held
- **THEN** the system SHALL re-enable it and continue, without involving the user

#### Scenario: The check costs nothing noticeable

- **WHEN** the app runs normally for a long period
- **THEN** the periodic check SHALL NOT cause perceptible CPU use, and SHALL NOT itself be capable of interrupting or delaying a conversion

### Requirement: Never present the app as working when it is not

When monitoring has stopped working, the system SHALL make that visible without the user having to discover it by typing. The status item SHALL show a state distinct from both running and paused, and the menu SHALL say what is wrong and what would fix it.

This app's successful state is invisible: when it is working, nothing appears on screen. So an app that has silently stopped is indistinguishable from an app with nothing to do, and the user's reasonable conclusion — that it is broken — is one the app could have corrected.

#### Scenario: Permissions lost

- **WHEN** a required permission has been revoked
- **THEN** the status item SHALL indicate the app is not working, and the menu SHALL name the missing permission and offer the way to restore it

#### Scenario: Distinguishable from pause

- **WHEN** the app is not working because a permission was revoked
- **THEN** its indication SHALL be distinguishable from the paused and disabled states, which are deliberate user choices rather than faults

#### Scenario: Recorded for a field report

- **WHEN** monitoring stops working for any reason
- **THEN** the reason SHALL be written to the diagnostic log, so that a user reporting "it stopped working" can be answered from evidence

### Requirement: Recover without a relaunch where recovery is possible

Where the app can resume by itself it SHALL do so silently. Where it cannot — a permission genuinely withdrawn — it SHALL return to the same state it uses when permissions were never granted, including watching for them to come back, so that re-granting resumes normal operation without a relaunch.

#### Scenario: Permission restored after revocation

- **WHEN** a revoked permission is granted again while the app is running
- **THEN** monitoring SHALL resume without the user relaunching the app, and the status item SHALL return to its normal state

#### Scenario: Recovery is not silently assumed

- **WHEN** the app attempts to resume monitoring and fails
- **THEN** it SHALL remain in the not-working state and SHALL NOT report itself as recovered

### Requirement: Never discard a permission grant on the app's own initiative

The system SHALL NOT remove or reset its own permission entries unless the user asks for it in the
moment. A reading that a permission is missing is not evidence that the grant is gone: the reading
can be early, and macOS states that grants survive its updates. A grant the app removes costs the
user a full approval, which from macOS 27.3 includes a system warning and an admin password.

#### Scenario: A permission reads as missing at launch on an install that had it

- **WHEN** the app launches, a required permission reads as missing, and the app has run with its
  permissions granted before
- **THEN** the system SHALL keep checking for a short, bounded time before showing anything, SHALL
  start monitoring without involving the user if the permission then reads as granted, and SHALL
  NOT reset any permission entry

#### Scenario: The permission is still missing after the wait

- **WHEN** that bounded time has passed and the permission still reads as missing
- **THEN** the system SHALL show the onboarding checklist, saying that macOS reports the
  permissions as missing, and SHALL offer a control that resets the app's permission entries

#### Scenario: The user asks for a reset

- **WHEN** the user presses the reset control
- **THEN** the system SHALL reset only the app's permission entries that read as missing (all of
  them when none does), SHALL record that in the diagnostic log, and SHALL relaunch itself so that
  the checklist reopens on fresh readings for the permissions to be granted again

#### Scenario: The outcome is recorded either way

- **WHEN** a permission that read as missing at launch is later read as granted, or the wait ends
  without it
- **THEN** the diagnostic log SHALL say which happened and how long it took, so that a transient
  reading and a real loss can be told apart from a field report

### Requirement: Name the permission as the running macOS shows it

The onboarding checklist SHALL name each permission by the name of the list the user will find in
System Settings on the macOS version that is running, in the interface language where macOS has a
translation. Where macOS gives the grant a scope, the checklist SHALL say which scope the app needs.

#### Scenario: macOS 27.3 or later

- **WHEN** the checklist is shown on macOS 27.3 or later
- **THEN** the first permission SHALL be named "System & App Protection Override" as macOS
  translates it, and the checklist SHALL tell the user to add the app with "Override System
  Protections" and not with "Choose Apps", naming both as macOS translates them, and SHALL say
  that macOS then asks for each item to be confirmed and for a password

#### Scenario: Earlier versions keep their names

- **WHEN** the checklist is shown on macOS 27.0 to 27.2, or on a version before 27
- **THEN** the first permission SHALL be named "Device Control and Data Access", or
  "Accessibility", respectively, and no scope guidance SHALL be shown

### Requirement: A grant counts only when the app can do its work with it

The system SHALL treat a permission as granted only when it can both read and rewrite text with it.
A reading that the app is trusted SHALL NOT be taken as that on its own.

#### Scenario: Added with Choose Apps on macOS 27.3 or later

- **WHEN** the app has been added to System & App Protection Override with "Choose Apps", so that
  it reads as trusted and macOS does not deliver the keys it posts
- **THEN** the system SHALL NOT start monitoring, SHALL show the permission as not granted, and
  SHALL say in the checklist that the app was added with "Choose Apps", that it cannot type a
  correction that way, and how to add it again

#### Scenario: Permissions read as granted and the keyboard tap cannot be created

- **WHEN** every permission reads as granted and the keyboard tap still cannot be created
- **THEN** the system SHALL retry one attempt at a time at a growing interval, SHALL show the
  not-working state after a few failures, and SHALL NOT describe itself as working
