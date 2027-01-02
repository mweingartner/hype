## ADDED Requirements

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
