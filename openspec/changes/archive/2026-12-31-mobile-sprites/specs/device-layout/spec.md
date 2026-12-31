## ADDED Requirements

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
