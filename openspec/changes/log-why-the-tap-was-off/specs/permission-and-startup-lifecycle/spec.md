# Spec Delta

## ADDED Requirements

### Requirement: Record the circumstances when the event tap is found disabled

When the health check finds the event tap disabled while permissions are held, the system SHALL
log one line, regardless of the debug-logging setting, before re-enabling the tap. It SHALL give:
secure event input on or off, with its holding process when reported; the frontmost bundle
identifier; seconds since the tap last received a key press; the time since the previous health
check and how late this one ran; and whether the key-hold tap is enabled.

#### Scenario: The tap is found off with debug logging off

- **WHEN** debug logging is off and the health check finds the event tap disabled while permissions are held
- **THEN** the diagnostic log SHALL contain one line with each of the readings above, written before the re-enable attempt

#### Scenario: A reading is not available

- **WHEN** secure event input is on and the system does not report the process holding it
- **THEN** the line SHALL say the holder is unknown rather than omit the field or name a process

#### Scenario: The re-enable fails and the next check finds it off again

- **WHEN** the first re-enable fails and the next health check again finds the tap disabled
- **THEN** each of the two checks SHALL write its own line

#### Scenario: Readings only

- **WHEN** the line is written
- **THEN** it SHALL NOT state or guess a cause and SHALL NOT contain a typed character

#### Scenario: Behaviour unchanged

- **WHEN** the line has been written
- **THEN** the re-enable, the strike count and the fault state SHALL proceed exactly as they would without it
