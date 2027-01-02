## ADDED Requirements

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
