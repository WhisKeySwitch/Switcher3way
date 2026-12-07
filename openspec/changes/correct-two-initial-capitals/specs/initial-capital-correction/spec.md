## ADDED Requirements

### Requirement: Correct two initial capitals in a correctly typed word

With the setting on, when a word typed in the active layout's language begins with two capital letters and continues in lowercase, the app SHALL rewrite it with the second capital lowered and SHALL NOT change the keyboard layout. It SHALL do so only for a word of five letters or more, with Caps Lock off, whose lowercase form is in that language's dictionary.

#### Scenario: A greeting typed with Shift held too long

- **WHEN** the user types `ВІтаю!` and a space on the Ukrainian layout
- **THEN** the text becomes `Вітаю! ` and the layout stays Ukrainian

#### Scenario: An English word

- **WHEN** the user types `THanks` and a space on an English layout
- **THEN** the text becomes `Thanks `

#### Scenario: Punctuation around the word is kept

- **WHEN** the user types `(ВІтаю)` and a space on the Ukrainian layout
- **THEN** the text becomes `(Вітаю) `

### Requirement: Leave deliberate capitals alone

The app SHALL NOT correct a word that is shorter than five letters, that has a capital after its second letter, that is entirely in capitals, that is not a dictionary word when written in lowercase, or that is a known word correctly written with two initial capitals.

#### Scenario: Plural of an abbreviation

- **WHEN** the user types `IDs`, `PCs` or `URLs` and a space
- **THEN** nothing is rewritten

#### Scenario: A unit

- **WHEN** the user types `МВт` and a space
- **THEN** nothing is rewritten

#### Scenario: A code identifier

- **WHEN** the user types `HTTPs` or `MYvarName` and a space
- **THEN** nothing is rewritten

#### Scenario: A word correctly written with two capitals

- **WHEN** the user types `ВКонтакте`, `ЄСівський` or `XEmacs` and a space
- **THEN** nothing is rewritten

#### Scenario: Not a word

- **WHEN** the user types `XYzzy` and a space, and `xyzzy` is not a dictionary word
- **THEN** nothing is rewritten

#### Scenario: Caps Lock is on

- **WHEN** Caps Lock is on and the user types a word whose first two letters are capitals
- **THEN** nothing is rewritten

### Requirement: Repair the capitals whenever a layout conversion touches the word

With the setting on, when the app switches the layout for a word whose keys give the same letters on the old and the new layout, and that word begins with two capitals, the app SHALL lower the second capital as part of the same action. When a phrase correction re-renders an earlier word whose capitals were already repaired, the app SHALL keep the repair.

#### Scenario: Same letters on both layouts

- **WHEN** the phrase reads as Ukrainian, the Russian layout is active and the user types `ЗНову` and a space
- **THEN** the layout switches to Ukrainian and the text becomes `Знову `

#### Scenario: A phrase correction after a repair

- **WHEN** a word was converted and repaired to `Вітаю`, and a later word causes the phrase to be corrected
- **THEN** the re-rendered text still starts `Вітаю`, not `ВІтаю`

### Requirement: The correction obeys every guard of automatic conversion

The app SHALL NOT make a capital correction where it would not make an automatic layout conversion: in a password field, in an excluded application, while paused or disabled, when the buffered word is no longer safe to rewrite, or when the user has typed on before the rewrite could start. A word on the user's exception lists SHALL NOT be corrected.

#### Scenario: Password field

- **WHEN** the focused field is detected as a password field and the user types `PAssword` and a space
- **THEN** nothing is rewritten

#### Scenario: The user typed on

- **WHEN** the next letter arrives before the correction's rewrite begins
- **THEN** nothing is rewritten and the text stays as typed

#### Scenario: Keys typed during the correction

- **WHEN** the user types while the correction's rewrite is running
- **THEN** those keys are held and arrive after the corrected word, in order

### Requirement: The correction is visible and can be undone

The app SHALL show a capital correction in the same way it shows an automatic conversion, and the manual trigger pressed immediately afterwards SHALL restore the word exactly as it was typed. After such an undo the app SHALL NOT correct the same word again in that position.

#### Scenario: The chip

- **WHEN** `ВІтаю` is corrected and the conversion chip is enabled
- **THEN** the chip shows `ВІтаю` struck through, then `Вітаю`, with the trigger as the undo hint

#### Scenario: Undo

- **WHEN** the user presses the trigger immediately after `ВІтаю ` became `Вітаю `
- **THEN** the text is `ВІтаю ` again and the layout has not changed

### Requirement: The correction is an optional setting

The app SHALL provide a setting that turns the capital correction on or off, separate from the automatic layout conversion, and the setting SHALL be off until the user turns it on. With the setting off the app SHALL behave as it did before this capability, except that a word being converted between layouts still has its capitals repaired.

#### Scenario: A new or updated install

- **WHEN** the app is installed or updated and the user has not touched the setting
- **THEN** the setting is off and no capital correction is made

#### Scenario: Switched off

- **WHEN** the setting is off and the user types `ВІтаю` and a space on the Ukrainian layout
- **THEN** nothing is rewritten

#### Scenario: Auto-fix is off

- **WHEN** automatic conversion is turned off
- **THEN** no capital correction is made, whatever this setting says

### Requirement: Every capital decision is logged

With debug logging on, the app SHALL log each capital correction with its result, and each word of the two-capital shape that it decided not to correct, with the reason.

#### Scenario: A refusal

- **WHEN** the user types `IDs` and a space with debug logging on
- **THEN** the log has a line saying the word was left alone and why
