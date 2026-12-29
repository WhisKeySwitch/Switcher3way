## ADDED Requirements

### Requirement: A licence key unlocks the trial build
The Mac trial build SHALL offer "Enter Licence Key…" in its menu while the trial runs and after it
has ended. A key the build accepts SHALL make the entitlement purchased: conversion SHALL work
whatever the trial clock says, and the menu SHALL show neither the trial's days nor Buy, and SHALL
say the copy is licensed.

#### Scenario: Entering a valid key after the trial ended
- **WHEN** the trial has ended and the user enters a key signed by a trusted key for this app
- **THEN** the system SHALL accept it, automatic conversion and the trigger SHALL work again at once, and the menu SHALL say the app is licensed

#### Scenario: Entering a valid key during the trial
- **WHEN** the user enters a valid key while days of the trial remain
- **THEN** the system SHALL accept it and SHALL stop showing the days left

### Requirement: The key is verified offline against public keys fixed at build time
The system SHALL verify a key with the Ed25519 public keys compiled into the build and SHALL NOT
contact any server to do so. It SHALL check the signature before it reads the key's contents, and
SHALL accept a key only if its version and product are the ones this app understands. A key signed
for Paddle's sandbox SHALL be accepted only by a build compiled to trust the sandbox, and no setting
or stored value SHALL change which keys a build trusts.

#### Scenario: A forged or damaged key
- **WHEN** the user enters a key whose contents or signature were changed
- **THEN** the system SHALL refuse it, SHALL say it is not valid and to check it was copied whole, and SHALL leave the entitlement unchanged

#### Scenario: Something that is not a key
- **WHEN** the user enters text without the key's shape
- **THEN** the system SHALL say it does not look like a Switcher3Way licence key

#### Scenario: A key for another product
- **WHEN** a correctly signed key names a product other than this app
- **THEN** the system SHALL refuse it as not a key for this app

#### Scenario: A sandbox key in a published build
- **WHEN** a key signed with the sandbox key is entered into a build not compiled to trust the sandbox
- **THEN** the system SHALL refuse it as not valid

#### Scenario: A key wrapped by an email client
- **WHEN** the pasted key contains line breaks or spaces inside it
- **THEN** the system SHALL remove them before checking

### Requirement: The key is kept and checked again at every launch
The system SHALL keep an accepted key in the keychain, with user defaults as a fallback, so that
reinstalling the app does not lose it. It SHALL verify the stored key again at every launch and
SHALL NOT treat a key as valid because it was stored. A stored key that no longer verifies SHALL be
ignored and logged, and SHALL NOT be deleted.

#### Scenario: Relaunch with a stored key
- **WHEN** the app starts with a stored key that verifies
- **THEN** the entitlement SHALL be purchased from the first decision onward

#### Scenario: A stored key this build does not trust
- **WHEN** the app starts with a stored key that does not verify against this build's keys
- **THEN** the system SHALL fall back to the trial clock, log that the stored key was not accepted, and keep the key stored
