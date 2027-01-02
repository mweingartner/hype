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

### Requirement: Composite artwork
Adaptive SHALL keep eligible neighboring shapes on one layer in proportion without persisting groups.

#### Scenario: Rotating a drawing
- **GIVEN** a drawing assembled from nearby unpinned shapes and a separate button
- **WHEN** the target changes between narrow portrait and short landscape
- **THEN** relative offsets and sizes in the drawing share a single scale, while the button keeps its platform minimum when space permits

### Requirement: Wrapped field content
Adaptive SHALL use available height to accommodate a narrowed paragraph. Static preview SHALL keep multiline fields inert.

#### Scenario: Reading a wide instruction field
- **GIVEN** a full paragraph above an action on a short desktop card
- **WHEN** the card is previewed on a tall narrow phone
- **THEN** the paragraph gains height without covering the action or editing the saved field

#### Scenario: More lines than the device can show
- **GIVEN** a locked paragraph that still overflows on a phone
- **WHEN** the stack runs in landscape
- **THEN** the user can scroll inside the field without moving the action beside it

### Requirement: Inert preview content
The preview SHALL show multiline text and the geometry of piano keys without editing text or playing notes. It SHALL keep secure values masked.

#### Scenario: Looking at resting controls
- **GIVEN** a stack with a multiline editor, a locked secure field, a piano keyboard and a map
- **WHEN** the author selects Preview
- **THEN** the editor and keys draw at their resolved bounds, the secure field shows bullets, and the map remains a placeholder

### Requirement: Mobile sprite areas
Hype SHALL display saved sprite scenes in device preview and run them in exported iPhone and iPad apps.

#### Scenario: Preview a scripted scene
- **GIVEN** a sprite area with authored nodes and a frame handler
- **WHEN** the author previews a phone or tablet in either orientation
- **THEN** the saved nodes appear at the same scale and position as the initial device scene without starting actions, scripts or media.

#### Scenario: Play and rotate
- **GIVEN** an exported app with a sprite area
- **WHEN** the scene loads and the device rotates
- **THEN** the live scene responds to scripts and touch in scene coordinates and adapts to the new frame without duplicating startup handlers.

### Requirement: Millisecond timing
HypeTalk SHALL expose whole milliseconds since the Unix epoch through the global clock property and function.

#### Scenario: Measure a frame interval
- **GIVEN** a handler that saved the milliseconds at scene load
- **WHEN** an update reads the milliseconds again
- **THEN** the difference measures elapsed wall time in milliseconds and the handler can refresh a counter on a one-second interval.

### Requirement: Interactive device preview
Hype SHALL offer explicit Run and Stop actions inside Device Preview without requiring Simulator or changing the authored stack.

#### Scenario: Play the visible card
- **GIVEN** a device preview with scripts and animated nodes
- **WHEN** the author chooses Run
- **THEN** a temporary session runs the stack lifecycle starting at the previewed card, honors script redirects, animates and handles input in device coordinates.

#### Scenario: Change the view
- **GIVEN** a running preview
- **WHEN** the author rotates or zooms
- **THEN** the live session continues with the new geometry and no duplicate scene startup.

#### Scenario: End a run
- **GIVEN** a run with temporary edits or a failed script
- **WHEN** the author stops playback or returns to Edit
- **THEN** the temporary runtime shuts down and the original card, document and undo history are preserved.

#### Scenario: Open a stack before previewing
- **GIVEN** an authorable stack with sprite areas and a scene startup handler
- **WHEN** the editor creates its desktop canvas or returns there from Preview
- **THEN** it does not implicitly enter Browse and run the scene against the authoring document. Explicit Browse and runtime-only stacks retain normal interaction.

### Requirement: Consistent scripted sprite speed
The system SHALL run scheduled frameUpdate handlers at a target of 60 steps per active second in desktop Browse, interactive device previews and standalone iPhone and iPad playback.

#### Scenario: A script moves one unit per step
- **WHEN** rendering is faster or slower than 60 frames per second and script execution can keep up
- **THEN** each active second advances the sprite 60 units and the step arguments total one second without editing the stack

#### Scenario: Playback stalls or pauses
- **WHEN** a handler is busy or the scene is suspended
- **THEN** the player bounds catch-up work, leaves input available and excludes inactive time on resume

#### Scenario: A step ends playback
- **WHEN** a handler navigates, fails, cancels or replaces its active scene
- **THEN** the player stops the remaining steps for that scene

### Requirement: Existing sprite gameplay
Live device previews and mobile players SHALL support scene-local gameplay handlers and preserve ongoing physics when scripts edit other nodes.

#### Scenario: A running scene calls another handler
- **WHEN** a handler changes sprites, calls a local handler and continues
- **THEN** the called handler sees pending changes and its results survive the caller

#### Scenario: A moving body survives a scene update
- **WHEN** another sprite is added, removed or updated
- **THEN** a surviving body retains its velocity, live position and action progress

#### Scenario: Playing a keyboard-driven scene
- **WHEN** the player starts, steers and releases input
- **THEN** the active scene sees key messages and held-key state without changing other sessions
