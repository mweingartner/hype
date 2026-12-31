# Device layout

## Requirements

### Requirement: Deployable standalone runtime
Hype SHALL emit buildable runtime projects and start a stack through its lifecycle handlers.
#### Scenario: Initial load
- **GIVEN** a supported stack with openStack and openCard handlers
- **WHEN** the exported app starts
- **THEN** both handlers run in order and the first visible card reflects their edits.

### Requirement: Consistent device geometry
The editor SHALL preview the same projection as the runtime without saving transient layout.
#### Scenario: Pinned button
- **GIVEN** an authored bottom-right button with explicit constraints
- **WHEN** the author resizes, rotates or switches devices
- **THEN** it remains pinned inside the target safe area and the original coordinates are unchanged.

### Requirement: Intentional target changes
The editor SHALL separate target compatibility from choosing a design size.
#### Scenario: Existing custom layout
- **GIVEN** a custom card size and a phone target
- **WHEN** layout policy changes
- **THEN** only explicit resizing can alter saved dimensions and Cancel discards changes.

### Requirement: Accessible preview
Hype SHALL show a usable canvas, compatible controls and actionable layout issues.
#### Scenario: A tall tablet
- **GIVEN** a target taller than the available space
- **WHEN** the author chooses Fit
- **THEN** the entire preview is visible with its controls and navigation accessible.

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
