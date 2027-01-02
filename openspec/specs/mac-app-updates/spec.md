# Mac editor updates

## Requirements

### Requirement: Mac editor update controls

Hype SHALL provide manual checks independently of scheduled checks and optional automatic download and installation.

#### Scenario: Manual update
- **WHEN** a user checks for updates with scheduling off and a newer signed Mac release exists
- **THEN** the user can install it in place and relaunch using normal Mac document termination

#### Scenario: Automatic update
- **WHEN** a user enables automatic installation
- **THEN** Hype can prepare an update in the background and install at quit without forcing a restart during editing

### Requirement: Trusted GitHub releases

Hype SHALL accept only a signed feed for this app and a verified archive.

#### Scenario: Damaged release
- **WHEN** the feed or archive is altered
- **THEN** the working app remains in place

#### Scenario: Publishing
- **WHEN** a maintainer prepares a stable release
- **THEN** the feed points to the versioned archive and both signatures can be verified before publication

### Requirement: Direct Mac installation

Stable Mac releases SHALL offer a signed and notarized DMG alongside the signed Sparkle ZIP.

#### Scenario: First installation
- **WHEN** someone opens the read-only disk image
- **THEN** Finder shows Hype and an Applications shortcut with a clear drag direction

#### Scenario: Automatic update
- **WHEN** Sparkle reads the release feed
- **THEN** its enclosure remains the ZIP and carries the same app as the DMG
