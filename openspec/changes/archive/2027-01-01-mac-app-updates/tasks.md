# Verification

The mpd executable was unavailable. Run the configured build, test and deploy commands directly and record evidence here.

- [x] Design mock PASS — mock.md covers the editor menu, Settings, opt-in and disabled states.
- [x] Architecture PASS — design.md and specs/mac-app-updates/spec.md define the host and release boundary.
- [x] Design review PASS — native settings and Sparkle dialogs keep controls available independently of a stack.
- [x] Plan security PASS — signed feed, pre-extraction validation, Keychain isolation, no stack access or forced termination.
- [x] Build PASS — SwiftPM resolved the pinned Sparkle binary and the signed Mac bundle launched. The first scripts/mpd-test.sh run reported 3,706 individual passes and 31 skips.
- [x] Code security PASS — verified the application public key against the dedicated Keychain account. Disabled the signed-feed expiration fallback and checked the final diff with Gitleaks. A separate test key signed the loopback fixtures. Rechecked rejection of a modified feed, a correctly signed feed for a different bundle ID and a changed ZIP. No private material belongs in the app or the repository.
- [x] Design sign-off PASS — inspected the menu and Updates pane on the running Mac. Accessibility exposed both switch titles, disabled state and values. The pane opens without reading the OpenAI key for its status badge. Turning checks off leaves both manual actions enabled.
- [x] Test PASS — the second scripts/mpd-test.sh run passed 3,706 tests with 31 skips and no failures. Tested a signed local 2.0.0 → 2.0.1 manual install, relaunch, restored scratch stack, same-version check and opt-in automatic download followed by normal quit. Verified the automatic download left the running version alone until quit. The installed file and link manifest matched the staged app. Checked release and bundle guard failures. No public release or Apple submission was made.
- [x] Documentation PASS — documentation.md covers all five required sections and includes first installation, release steps, key continuity and verification.
- [x] Deploy PASS — scripts/mpd-deploy.sh installed version 2.0.1 in /Applications. scripts/verify-update-bundle.sh verified signatures, policy, helper executables, version and run path there. Launched this copy, confirmed its own Sparkle framework loaded and inspected both update controls. The live feed returned HTTP 404 as expected before the first stable release.
- [x] Documentation validation PASS — compared the guide with the on-disk metadata, running menu, Settings switches, release script inputs, feed naming and failure behavior. Checked local links and the screenshot.
