# Release checks

The mpd executable was unavailable. Use the repository gate scripts and verify the published installer directly.

- [x] Design mock PASS — the installation contract uses two native Finder items and one instruction.
- [x] Architecture PASS — the installer is created after signing the ZIP feed.
- [x] Design review PASS — a Finder shortcut works with mouse and keyboard without a custom installer.
- [x] Plan security PASS — signed payload, read-only mount, no automatic copy and no new release credentials.
- [x] Build PASS — scripts/mpd-test.sh recorded 3,706 passes, 31 skips and no failures. Tested the installer on the published 2.0.1 payload.
- [x] Security review PASS — Gitleaks found no secrets. A strict check rejected the first signed app copy for extra Finder metadata. Removed forced extension hiding, rebuilt, signed and notarized the replacement. Both the image and the copied app passed Gatekeeper, stapler and signature checks.
- [x] Design sign-off PASS — inspected the mounted Finder window and corrected Retina scaling. The public image displays the instruction and both native icons with the arrow between them.
- [x] Release tests PASS — downloaded both public formats and compared the files and framework links in the two apps. Launched a copy from the DMG after ejecting it and confirmed Sparkle reports 2.0.1 as current. Rehearsed the two release paths locally using recorded Apple and Sparkle outputs and a simulated GitHub upload. Both selected five assets. A package failure stopped the rehearsal before upload.
- [x] Regression PASS — the second scripts/mpd-test.sh run passed 3,706 tests with 31 skips and zero failures. The old image with forced Finder metadata failed the new verification script, as expected.
- [x] Documentation PASS — installation comes first in README.md. The Mac updates guide covers the two notarization options, installer layout, checksums and the ZIP-only feed.
- [x] Deploy PASS — published Hype-2.0.1.dmg and its SHA-256 file on the existing v2.0.1 release. The original three asset IDs, digests and modification times were unchanged. The release creates a disk image from the already deployed version. Its deployment check used the public download and a disposable destination instead of replacing the user's application.
- [x] Documentation validation PASS — verified local links and installation steps against the mounted public image, GitHub release and Mac editor update command.
