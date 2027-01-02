## ADDED Requirements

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
