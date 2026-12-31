# Verification

The mpd executable was unavailable. The checks below used the project directives and configured scripts directly.

- [x] Design mock PASS. Compared the authored canvas and device output in both orientations. Independent projection displaced individual drawing components and truncated a paragraph on a phone.
- [x] Architecture PASS. Reviewed projection, constraint solving, spacing, shared target rendering and standalone adapter validation. The design keeps the authored model intact.
- [x] Design review PASS. Reserve a drawing's footprint while retaining separate targets for controls. Keep the editable runtime field distinct from the inert preview and show the same first lines when a paragraph overflows.
- [x] Security plan PASS. Use copies. Keep handlers disabled for launch comparisons and remove user location, annotations and custom coordinates from the map replay. Keep documents and device captures local.
- [x] Build PASS. Ran scripts/mpd-test.sh. Generated apps compiled for Mac, iPhone, iPad and Apple TV. Rebuilt the shared rendering changes and reran the wrapper after the secure field correction.
- [x] Security review PASS. Reviewed pinned parts, bounded inference, secure display and keyboard gestures. Locked secure fields now use masking even outside the native secure editor. No new network calls, media starts, script dispatch, permissions or document writes. Gitleaks found no staged secrets.
- [x] Design sign-off PASS. Reviewed the four device configurations, compared the projected artwork and field captures, and checked scrolling in the running iPhone app. Checked a separate eleven-shape example for the public guide.
- [x] Tests PASS. All 57 focused tests passed including five AppKit tests. The final project wrapper reported 3,719 test records. Individual records showed 3,688 passes and 31 skips with zero failures. This included all four standalone compile probes and the interpreter fuzz and metamorphic suites.
- [x] Documentation PASS. Updated the device guide with a synthetic before and after comparison. Updated the projection description and decisions.
- [x] Deployment PASS. Verified the signature of the installed release and launched it on an isolated card. The locked desktop prevented a toolbar click check. Preview captures used the editor view in ImageRenderer. Matched the installed runtime snapshot and a generated project for each mobile target to the tested sources.
- [x] Documentation validation PASS. Checked behavior, exceptions and screenshots against the build. Verified local links in the guide and archive.

## Device evidence

- Three copies, 90 cards and 758 parts. Reloaded copies differed from their source documents only in target settings. At each of four safe-area sizes the rectangle audit found no new overlaps, lost authored overlaps or out-of-bounds parts. This checks visible axis-aligned frames.
- The visual sample included six cards. Compared 24 preview and Simulator pairs on iPhone 17 and iPad Pro 11-inch (M5), each in portrait and landscape on the 27.3 simulators. The 64 measured non-text bounds matched in pixels. The largest difference among 28 text bounds was 3.5 points over 24 lines. Live map content and system chrome were excluded.
- For reproducibility, each script-free replay opened one card. The normal exporter rejected an unsupported sprite area in one original. Its replay used a labeled read-only field with matching geometry. The test runtime separately checked the unsupported placeholder. No support restrictions were relaxed.
- Built and launched twelve generated apps. Compared the installed SQLite payloads and manifests with the built apps. XCUITest scrolled the long landscape example to its final line and confirmed its button remained hittable. Script execution and physical devices were outside this comparison.
