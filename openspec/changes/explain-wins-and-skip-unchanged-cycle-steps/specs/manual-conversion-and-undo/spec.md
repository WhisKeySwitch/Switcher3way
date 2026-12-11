# Spec Delta

## MODIFIED Requirements

### Requirement: Order candidates by the evidence
The first candidate offered SHALL be the one the evidence points at, so a single trigger press gives
the same answer auto-fix would:

1. when exactly one language validates the render, that language's candidate leads;
2. when more than one validates it, the candidate of the **preferred ambiguity language** from
   settings leads, provided that language is among the validating ones;
3. otherwise the established rotation order stands, except that a candidate whose text is identical
   to the text already on screen SHALL follow every candidate that changes it.

A candidate promoted by rule 1 or 2 SHALL lead even when its text is identical to the text on
screen. Candidates that rule 3 moves back SHALL remain in the cycle and keep their rotation order
among themselves.

This SHALL apply to candidates built from recorded keystrokes and to candidates built from a
selection alike.

#### Scenario: Word valid in only one of two identically-rendering languages
- **WHEN** the user triggers conversion of a word whose render is identical in Ukrainian and Russian but is a valid word only in Russian
- **THEN** the Russian candidate SHALL lead, regardless of which of the two layouts comes first in the input-source order

#### Scenario: Ambiguous word follows the preference
- **WHEN** the render is valid in both Ukrainian and Russian and the preferred ambiguity language is Russian
- **THEN** the Russian candidate SHALL lead, and the Ukrainian one SHALL remain reachable by triggering again

#### Scenario: Preference set to "do not convert"
- **WHEN** the render is valid in both languages and the ambiguity preference is "do not convert"
- **THEN** the rotation order SHALL stand, since the user has expressed no preference between them

#### Scenario: Preference names a language that does not validate the word
- **WHEN** the preferred ambiguity language is not among the languages that validate the render
- **THEN** it SHALL NOT be promoted, so the preference cannot drag a word into a language it does not belong to

#### Scenario: No dictionary evidence either way
- **WHEN** no installed language validates the render and every candidate changes the text on screen
- **THEN** the rotation order SHALL stand

#### Scenario: No evidence, and the next layout in rotation shows the same text
- **WHEN** the user triggers conversion of `п1` typed on the Ukrainian layout, with Russian next in the input-source order and English after it
- **THEN** the English candidate `g1` SHALL lead, and the Russian candidate SHALL remain reachable by triggering again

#### Scenario: A same-text candidate the evidence points at
- **WHEN** the text on screen is a valid word only in Russian, the Ukrainian layout is active and the two layouts render it identically
- **THEN** the Russian candidate SHALL lead, although it changes no visible character

#### Scenario: Selected text
- **WHEN** the user triggers conversion on selected text
- **THEN** the system SHALL apply the same ordering as for the keystroke path
