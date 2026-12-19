# Spec Delta

## ADDED Requirements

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
