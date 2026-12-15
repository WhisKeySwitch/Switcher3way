# Spec Delta

## ADDED Requirements

### Requirement: The conversion badge is legible over any document
The conversion badge SHALL read clearly over both light and dark content, achieved with a backdrop opaque enough that the badge's own colors — not the document showing through — decide legibility. Being transient decorative chrome whose information the conversion already carries, the badge SHALL be kept out of the accessibility element tree rather than announced as loose fragments of the struck original, the arrow and the converted form.

#### Scenario: Badge over a light document
- **WHEN** a conversion badge is shown while the editable content behind the caret is light
- **THEN** the badge's text SHALL remain clearly legible rather than washing out against the content

#### Scenario: VoiceOver traverses the screen while a badge is shown
- **WHEN** the conversion badge is on screen and assistive technology reviews on-screen elements
- **THEN** the badge SHALL NOT be presented as a readable element, so it is not announced as disconnected fragments

### Requirement: Caret feedback respects the accessibility display settings
The caret feedback surfaces — the layout flag badge and the conversion badge, which share one panel — SHALL honor the system's "Reduce Motion" and "Reduce Transparency" settings. When Reduce Motion is on, the panel SHALL appear and disappear without animation. When Reduce Transparency is on, the panel's background SHALL be fully opaque. The panel SHALL react to a change of these settings while the app is running, not only at launch.

#### Scenario: Reduce Motion is on
- **WHEN** the system "Reduce Motion" setting is enabled and a badge is shown or hidden
- **THEN** the badge SHALL appear and disappear instantly, without a fade

#### Scenario: Reduce Transparency is on
- **WHEN** the system "Reduce Transparency" setting is enabled and a badge is shown
- **THEN** the badge's background SHALL be fully opaque

#### Scenario: The setting changes while the app runs
- **WHEN** the user turns Reduce Motion or Reduce Transparency on or off while the app is running
- **THEN** the next badge SHALL reflect the new setting without an app restart
