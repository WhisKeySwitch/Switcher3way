# Spec Delta

## ADDED Requirements

### Requirement: Use Fluent backdrop materials on app windows
The app's windows SHALL use the system backdrop material Fluent expects for their lifetime: Mica on long-lived windows (Settings, onboarding) and Acrylic on the transient, dismiss-on-deactivate tray flyout. A window that sets a backdrop SHALL NOT also paint an opaque root background that would hide it. On systems where the material is unavailable the window SHALL fall back to a solid base.

#### Scenario: A long-lived window
- **WHEN** the Settings or onboarding window is shown on a system that supports Mica
- **THEN** its background SHALL render as Mica rather than a flat opaque fill

#### Scenario: The transient flyout
- **WHEN** the tray flyout is shown on a system that supports Acrylic
- **THEN** its background SHALL render as Acrylic

#### Scenario: Material unavailable
- **WHEN** the backdrop material is not available on the running system
- **THEN** the window SHALL fall back to a solid background and remain fully legible

### Requirement: Name every control for assistive technology
Every interactive control SHALL expose an accessible name to Narrator, including icon-only buttons and switches whose visible label is a separate element. A toggle switch whose label is a sibling text block SHALL be associated with that label, and a glyph-only button SHALL carry its own name. When the tray flyout opens, it SHALL place keyboard focus on a sensible first control.

#### Scenario: A toggle switch in the flyout
- **WHEN** Narrator focuses a feature toggle in the tray flyout
- **THEN** it SHALL announce the toggle's name together with its on/off state, not only "toggle switch"

#### Scenario: A glyph-only button
- **WHEN** Narrator focuses the remove button in the Settings exceptions list
- **THEN** it SHALL announce a meaningful name rather than the glyph codepoint

#### Scenario: The flyout opens
- **WHEN** the tray flyout is shown
- **THEN** keyboard focus SHALL land on a first control so a keyboard or Narrator user is not left with no focus

### Requirement: Signal state without relying on colour alone
Any UI state the app conveys SHALL be distinguishable without colour, so it reads in high contrast and to assistive technology. The onboarding step indicator and the "try it" result, and the Settings status pill, SHALL each carry a non-colour signal (text, a glyph, or a state-matched system brush) in addition to any colour. No UI colour SHALL be a hard-coded value where a theme brush exists.

#### Scenario: Onboarding progress
- **WHEN** the onboarding window shows the current step
- **THEN** the step SHALL be conveyed by more than the fill colour of a dot, so it is clear in high contrast and to Narrator

#### Scenario: A non-success outcome
- **WHEN** the onboarding "try it" step reports that nothing was converted
- **THEN** it SHALL be visibly distinct from the success outcome by more than colour

#### Scenario: The Settings status pill
- **WHEN** the app is paused or off
- **THEN** the Settings status pill SHALL reflect that state rather than remaining in its active (success) colour

### Requirement: Keep caret feedback legible in high contrast and still under reduced motion
In a high-contrast theme the on-caret conversion chip SHALL take its colours from the system, and SHALL read them again each time it is shown, so that a theme changed while the app runs is followed by the next chip; a chip already on screen MAY keep the colours it was drawn with. Outside high contrast it SHALL keep its own palette. It SHALL honour the system "show animations" setting, showing and hiding without a fade when animations are off. Its existing click-through, non-activating behaviour and its suppression over password fields SHALL be preserved unchanged.

#### Scenario: High contrast is on
- **WHEN** the system is in a high-contrast theme and the conversion chip is shown
- **THEN** the chip's colours SHALL come from the system theme rather than fixed values, so it respects the user's chosen colours

#### Scenario: High contrast is off
- **WHEN** the system is not in a high-contrast theme and the conversion chip is shown
- **THEN** the chip SHALL look as it did before this change

#### Scenario: Animations are off
- **WHEN** the system "show animations" setting is off and the chip is shown or hidden
- **THEN** the chip SHALL appear and disappear without a fade

#### Scenario: The theme changes while running
- **WHEN** high contrast is switched on, off or to another theme while the app is running
- **THEN** the next chip SHALL use the matching colours without an app restart

#### Scenario: Password suppression is preserved
- **WHEN** the focused control is a password field
- **THEN** the chip SHALL NOT be shown, exactly as before this change

### Requirement: Close windows on Esc
The update prompt, the rate prompt, the tray flyout, the Help window and the Settings window SHALL close on Esc. On the two prompts Esc SHALL be the same answer as "Later". In Settings, Esc SHALL first go to an open dialog, drop-down or text box. The first-run setup window SHALL NOT close on Esc.

#### Scenario: Esc on a prompt the app opened
- **WHEN** the update prompt or the rate prompt is open and the user presses Esc
- **THEN** the prompt SHALL close as if "Later" had been chosen: the version SHALL NOT be skipped, and the rate ask SHALL remain eligible to be shown again

#### Scenario: Esc on the flyout, Help or Settings
- **WHEN** the tray flyout, the Help window or the Settings window is open with nothing inside it using Esc, and the user presses Esc
- **THEN** it SHALL close

#### Scenario: Esc inside the Settings app picker
- **WHEN** the app picker is open in Settings and the user presses Esc
- **THEN** the picker SHALL close and the Settings window SHALL stay open

### Requirement: Do not act on a stray Enter
A window that the app brings to the foreground on its own SHALL NOT bind Enter to its default action, because the user is typing when it appears. A button that has keyboard focus SHALL still answer Enter as buttons do. In first-run setup Enter SHALL advance to the next step, except while the try-it text box has focus.

#### Scenario: Enter typed as a prompt appears
- **WHEN** the update prompt or the rate prompt takes the foreground while the user is typing and the next key is Enter, with no button focused
- **THEN** no update SHALL be installed and the Store rating dialog SHALL NOT open

#### Scenario: Enter in first-run setup
- **WHEN** the setup window is open and the user presses Enter outside the try-it text box
- **THEN** it SHALL advance as the Next button does

#### Scenario: Enter in the try-it box
- **WHEN** the try-it text box has focus and the user presses Enter
- **THEN** setup SHALL NOT advance or finish

### Requirement: Follow the system theme in rendered help content
The help window SHALL render its guide in the app's current light or dark theme, so the content does not show as a bright page inside a dark window. When the theme is dark, the rendered content SHALL be dark.

#### Scenario: Help opened in dark mode
- **WHEN** the system is in dark mode and the user opens the help window
- **THEN** the rendered guide SHALL be shown in a dark treatment rather than a bright white page

## MODIFIED Requirements

### Requirement: Present the interface in the user's language
Every string the interface displays SHALL be resolved through the localization layer rather than
hard-coded, and SHALL follow the interface language the user has chosen. English, Ukrainian and Russian
— the languages the application converts between — SHALL be translated in full. Where a language is
incomplete the application SHALL fall back to English and SHALL identify that language as incomplete
where it is chosen, rather than presenting a partial translation as a complete one. Names of physical
keys MAY remain untranslated, since they label the keyboard.

#### Scenario: Choosing a fully translated language
- **WHEN** the user selects Ukrainian or Russian as the interface language
- **THEN** every string in Settings and its dialogs, the tray flyout, the welcome flow, the update
  prompt, the rate prompt and the Help window's own text SHALL appear in that language, excluding
  names of physical keys and names Windows itself supplies

#### Scenario: Choosing an incomplete language
- **WHEN** the user opens the interface-language picker
- **THEN** languages that lack translations for some strings SHALL be identified as incomplete, and
  selecting one SHALL show English for the missing strings rather than blank or untranslated keys

#### Scenario: Language change does not clip the layout
- **WHEN** the interface language changes to one whose text is longer than English
- **THEN** the affected text SHALL remain fully readable — wrapped or given more room — rather than
  truncated

#### Scenario: The tray flyout's pause buttons
- **WHEN** the tray flyout is shown in a language other than English
- **THEN** the status line and the pause-duration buttons SHALL be in that language, and each
  button's label SHALL fit its button
