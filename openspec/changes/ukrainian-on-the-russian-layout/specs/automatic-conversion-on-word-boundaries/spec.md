## ADDED Requirements

### Requirement: A word real in both Russian and Ukrainian follows a Ukrainian phrase
The system SHALL treat a word valid in both Russian and Ukrainian, whose two readings differ only at keys the two layouts place differently, as evidence for neither language. When the phrase holds a word valid only in Ukrainian and none valid only in Russian, such words SHALL be converted to Ukrainian: earlier ones in one replacement with the word that settles it, later ones as typed. The layout SHALL switch to Ukrainian. This overrides keeping a word valid where it was typed.

#### Scenario: Ukrainian typed on the Russian layout is converted
- **WHEN** the user, with the Russian layout active, types the keys of `так, обламала мені прогулянку лісом` (on screen `так, обламала мены прогулянку лысом`)
- **THEN** the system SHALL convert `мены` to `мені` and `лысом` to `лісом` and SHALL switch the layout to Ukrainian, leaving `так,`, `обламала` and `прогулянку` as typed (`обламала` and `прогулянку` are valid only in Ukrainian, so the phrase reads as Ukrainian from the first of them the dictionary knows)

#### Scenario: A phrase with a Russian-only word is left as typed
- **WHEN** the user, with the Russian layout active, types `та да, обломала мены прогулянку лысом`, in which `да` and `обломала` are valid only in Russian
- **THEN** the system SHALL leave every word as typed and SHALL NOT switch the layout

#### Scenario: A Russian phrase with no Ukrainian-only word is left as typed
- **WHEN** the user, with the Russian layout active, types a phrase containing words such as `мены` or `лысом` and no word valid only in Ukrainian
- **THEN** the system SHALL leave those words as typed and SHALL NOT switch the layout

#### Scenario: A word the same in both readings is no evidence
- **WHEN** the phrase holds words spelled the same in Russian and Ukrainian and valid in both, such as `так`
- **THEN** the system SHALL count them as evidence for neither language

#### Scenario: A Ukrainian-only word that looks like a Russian typo is no evidence
- **WHEN** the user, with the Russian layout active, types a Russian phrase in which a slipped key has made a word valid only in Ukrainian that Russian holds one edit away, such as `мого` for `много` in `мого думаю о том, как быстро`
- **THEN** the system SHALL NOT count that word as Ukrainian evidence, and SHALL leave `быстро` as typed

#### Scenario: A word that would settle a Russian phrase still protects it
- **WHEN** the user, with the Russian layout active, types `мой ноутбук уже стрый`, a Russian phrase whose last word is a typo that reads as Ukrainian `стрій`
- **THEN** the system SHALL judge `стрый` against a Russian phrase, as `мой` and `ноутбук` settled it before this rule, and SHALL leave it as typed

#### Scenario: The correction is undoable
- **WHEN** a correction under this rule has replaced a segment and the user activates the manual trigger with no input in between
- **THEN** the system SHALL restore the segment as typed and the Russian layout, following the standard conversion-undo cycle

### Requirement: A word real in both Ukrainian and Russian follows a Russian phrase
The system SHALL treat a word valid in both Ukrainian and Russian, whose two readings differ only at keys the two layouts place differently, as evidence for neither language. When the phrase holds a word valid only in Russian and none valid only in Ukrainian, such words SHALL be converted to Russian: earlier ones in one replacement with the word that settles it, later ones as typed. The layout SHALL switch to Russian. This overrides keeping a word valid where it was typed.

#### Scenario: Russian typed on the Ukrainian layout is converted
- **WHEN** the user, with the Ukrainian layout active, types the keys of `сегодня горжусь сыном` (on screen `сегодня горжусь сіном`)
- **THEN** the system SHALL convert `сіном` to `сыном` and SHALL switch the layout to Russian, leaving `сегодня` and `горжусь` as typed

#### Scenario: A sibling pair typed before the Russian evidence is converted with it
- **WHEN** the user, with the Ukrainian layout active, types the keys of `сыном сегодня горжусь` (on screen `сіном сегодня горжусь`)
- **THEN** the system SHALL convert `сіном` to `сыном` in the same replacement that settles the phrase on `сегодня`, and SHALL switch the layout to Russian

#### Scenario: A Ukrainian phrase with no Russian-only word is left as typed
- **WHEN** the user, with the Ukrainian layout active, types a phrase containing words such as `сіном` and no word valid only in Russian, such as `пахло сіном`
- **THEN** the system SHALL leave those words as typed and SHALL NOT switch the layout

#### Scenario: A phrase with a Ukrainian-only word is left as typed
- **WHEN** the user, with the Ukrainian layout active, types a phrase holding both a word valid only in Russian and a word valid only in Ukrainian, together with `сіном`
- **THEN** the system SHALL leave `сіном` as typed and SHALL NOT switch the layout

#### Scenario: A Russian-only word that looks like a Ukrainian typo is no evidence
- **WHEN** the user, with the Ukrainian layout active, types a Ukrainian phrase in which a dropped letter has made a word valid only in Russian that Ukrainian holds one edit away, such as `дивился` for `дивилися` in `дивился старі фільми`
- **THEN** the system SHALL NOT count that word as Russian evidence, and SHALL leave `старі` as typed

#### Scenario: A word that would settle a Ukrainian phrase still protects it
- **WHEN** the user, with the Ukrainian layout active, types `на околиці міта`, a Ukrainian phrase whose last word is a typo that reads as Russian `мыта`
- **THEN** the system SHALL judge `міта` against a Ukrainian phrase, as `околиці` settled it before this rule, and SHALL leave the phrase as typed

#### Scenario: The mirror correction is undoable
- **WHEN** a correction under this rule has replaced a segment and the user activates the manual trigger with no input in between
- **THEN** the system SHALL restore the segment as typed and the Ukrainian layout, following the standard conversion-undo cycle
