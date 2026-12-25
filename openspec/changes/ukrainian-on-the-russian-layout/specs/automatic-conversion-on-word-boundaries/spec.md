## ADDED Requirements

### Requirement: A word real in both Russian and Ukrainian follows a Ukrainian phrase
The system SHALL treat a word valid in both Russian and Ukrainian, whose two readings differ only at keys the two layouts place differently, as evidence for neither language. When the phrase holds a word valid only in Ukrainian and none valid only in Russian, such words SHALL be converted to Ukrainian: earlier ones in one replacement with the word that settles it, later ones as typed. The layout SHALL switch to Ukrainian. This overrides keeping a word valid where it was typed.

#### Scenario: Ukrainian typed on the Russian layout is converted
- **WHEN** the user, with the Russian layout active, types the keys of `так, обламала мені прогулянку лісом` (on screen `так, обламала мены прогулянку лысом`)
- **THEN** the system SHALL convert `мены` to `мені` when `прогулянку` is typed, SHALL switch the layout to Ukrainian, and SHALL convert `лысом` to `лісом`, leaving `так,`, `обламала` and `прогулянку` as typed

#### Scenario: A phrase with a Russian-only word is left as typed
- **WHEN** the user, with the Russian layout active, types `та да, обломала мены прогулянку лысом`, in which `да` and `обломала` are valid only in Russian
- **THEN** the system SHALL leave every word as typed and SHALL NOT switch the layout

#### Scenario: A Russian phrase with no Ukrainian-only word is left as typed
- **WHEN** the user, with the Russian layout active, types a phrase containing words such as `мены` or `лысом` and no word valid only in Ukrainian
- **THEN** the system SHALL leave those words as typed and SHALL NOT switch the layout

#### Scenario: A word the same in both readings is no evidence
- **WHEN** the phrase holds words spelled the same in Russian and Ukrainian and valid in both, such as `так`
- **THEN** the system SHALL count them as evidence for neither language

#### Scenario: The correction is undoable
- **WHEN** a correction under this rule has replaced a segment and the user activates the manual trigger with no input in between
- **THEN** the system SHALL restore the segment as typed and the Russian layout, following the standard conversion-undo cycle
