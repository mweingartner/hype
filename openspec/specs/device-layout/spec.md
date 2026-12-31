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
