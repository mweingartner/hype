## ADDED Requirements

### Requirement: Adaptive spacing
Adaptive SHALL protect visible controls from new overlaps while retaining the authored order and explicit constraints wherever the device permits.

#### Scenario: Short display
- **GIVEN** a button below artwork and a pinned footer
- **WHEN** Adaptive brings the button into the artwork
- **THEN** the button clears the artwork and the footer retains its pins.

#### Scenario: Narrow row
- **GIVEN** separate actions in a row
- **WHEN** the available width is reduced
- **THEN** Adaptive uses free space and compresses flexible widths while respecting minimum hit sizes, with a second line if necessary and feasible.

#### Scenario: Authored layers
- **GIVEN** a deliberate overlap, a hidden part or a separate card
- **WHEN** the device changes
- **THEN** the placement pass ignores those relationships and does not change saved coordinates.

#### Scenario: Insufficient space
- **GIVEN** anchors or minimum sizes that leave no room for two controls
- **WHEN** the card is validated
- **THEN** the conflict identifies both objects and explicit constraints are preserved.
