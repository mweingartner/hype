# Playback verification

The mpd CLI is unavailable. Run the configured commands directly.

- [x] Design mock PASS. Audited Browse, Run, scene focus and projection. See [behavior and checks](mock.md).
- [x] Architecture PASS. Traced the title-screen failures to dropped dispatch context. Reviewed the earlier arcade worktree, shared bridge and fixed clock. See [design](design.md).
- [x] Design review PASS. Preserve existing scripts, placement, input routes and static preview behavior.
- [x] Security plan PASS. Use disposable local documents, session-specific input, existing actor queues and existing providers. No persistence or permission expansion.
- [x] Build PASS. Ran the configured build suite with 3,704 passing tests and 31 skips. Rebuilt after correcting short taps and explicit send routing. All 13 focused gameplay, timing, mobile and shape tests passed.
- [x] Security code PASS. Reviewed updates to dispatch, local input, held key lifetime, scene reconciliation and controller accessibility. The staged diff passed Gitleaks. No new permissions or storage formats. Compared original scripts, scenes and asset IDs with all test exports.
- [x] Design sign-off PASS. Moved controls off the player and HUD, reserved space when expanded, separated accessibility labels and checked the result on both orientations. Reproduced missed quick presses on iPad and retested with direct gesture callbacks.
- [x] Input revision PASS. A simulated 650 ms iPad direction change reached the SwiftUI drag handler as about 3 ms. Native touch buttons preserved 649–650 ms and both orientations completed the turn. Repeated the source review, secret scan, release builds and all 16 mobile scenarios after the revision.
- [x] Test PASS. All 14 focused tests passed, including velocity readback across two simulation steps and an image change. The final configured suite ran 3,705 passing tests, 31 skipped, zero failures, including interpreter fuzz and metamorphic checks and standalone builds. Cross-checked original documents and excluded them from git.
- [x] Playback PASS. Compared four existing stacks in desktop Browse with interactive previews and iPhone 17 and iPad Pro 11-inch (M5) Simulator in portrait and landscape. Checked jumps, landings, pickup removal and scoring, projectile creation, changes in direction and an in-play rotation. The same live preview scene survived rotation in both directions on both profiles. Kept captures and copies local.
- [x] Documentation PASS. Added input, comparison and simulation guidance to the device guide, architecture, decisions and language references. Reviewed title, scope, use and links.
- [x] Final test PASS. Rechecked the native input buttons and held keys in the release players, including the 650 ms reversal, and expanded force and asset coverage. The final run of scripts/mpd-test.sh counted 3,705 passes and 31 skips with no failures. All 14 focused tests passed.
- [x] Deploy PASS. Ran scripts/mpd-deploy.sh, checked the installed signature, compared the executable and bundled runtime source, launched /Applications/Hype.app on each disposable copy and restored the previous launch preferences.
- [x] Doc validation PASS. Checked the controls, letterboxing and scene lifetime against the installed player and captured runs. Verified the script reference against the live-key and hit tests, validated the guide links and checked the source packages again. No saved document changes were required.
