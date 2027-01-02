## ADDED Requirements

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
