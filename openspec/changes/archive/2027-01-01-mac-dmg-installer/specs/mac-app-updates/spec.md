## ADDED Requirements

### Requirement: Direct Mac installation

Stable Mac releases SHALL offer a signed and notarized DMG alongside the signed Sparkle ZIP.

#### Scenario: First installation
- **WHEN** someone opens the read-only disk image
- **THEN** Finder shows Hype and an Applications shortcut with a clear drag direction

#### Scenario: Automatic update
- **WHEN** Sparkle reads the release feed
- **THEN** its enclosure remains the ZIP and carries the same app as the DMG
