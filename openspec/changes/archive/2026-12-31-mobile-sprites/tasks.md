# Mobile sprite areas

The mpd executable was unavailable. Ran the configured commands directly and recorded the checks here. Private test documents, images and videos stayed local.

- [x] Design mock PASS. Checked the existing device picker, Edit and Rotate controls, the saved scene, clipping and the distinction between a saved preview and a live script.
- [x] Architecture PASS. The shared renderer projects the active scene. Only the generated iOS app hosts the touch-driven SKView. The editor takes a single stationary frame. No storage changes.
- [x] Design review PASS. Center the fitted viewport with the area background, preserve clear margins and keep the scene alive across rotation.
- [x] Security plan PASS. Bound preview texture dimensions, skip embedded audio and video extraction during preview and keep actions and script messages in playback only. Use disposable document copies.
- [x] Build PASS. Both generated mobile apps built with the shared scene bridge. The four-platform build check passed. Rebuilt both mobile targets after removing double fitting.
- [x] Security review PASS. Checked preview media and action guards, existing asset loading, cancellation and scene identity checks. No new permissions or remote requests. Staged diff passed Gitleaks.
- [x] Design sign-off PASS. Verified both orientations of iPhone 17 and iPad Pro 11-inch (M5) on Simulator 27.3. Confirmed the part's accessibility label and six taps through two rotation cycles. Each device reported exactly one scene load and three consecutive hits at (240, 180). A separate two-color texture moved to its destination and fired its named completion handler. Confirmed no dark seam at either transparent edge after the fractional viewport correction.

## Comparison method

Use the editor's TargetPreviewCanvasView at device scale. For the saved-state Simulator comparison use a separate copy with the active scene script cleared. For motion run the full copy with the original scene script and capture a movie plus two stills five seconds apart. Only the deployment settings and QA app identity change for live testing.

Each comparison covers the row of circles, shapes at the origin, frame counter, button and drawing. The five boxes are measured in display pixels. The moving row's top and bottom and median stroke spacing come from both live samples. Operating system chrome is outside the comparison.

| Target | Saved edges, largest difference | Moving row edges, largest difference | Median spacing in all three frames |
| --- | ---: | ---: | ---: |
| iPhone portrait | 1 px | 1 px | 37 px |
| iPhone landscape | 1 px | 0 px | 53 px |
| iPad portrait | 0 px | 0 px | 40 px |
| iPad landscape | 0 px | 0 px | 40 px |

The saved and running scenes can have different node counts because handlers run only in the app. A timing probe reproduced the stale counter, then verified that the original handler refreshed it with the new clock. Physical hardware was outside this check.

## Readiness

- [x] Test PASS. The final scripts/mpd-test.sh run reported 3,723 records. Counting individual results gave 3,692 passes, 31 skips and no failures, including the four-platform compile check, interpreter fuzz and metamorphic tests. The focused run had 58 passes and five opt-in skips. The separate mobile checks above used actual generated apps.
- [x] Documentation PASS. Updated the device guide, architecture, decisions and clock vocabulary. Checked scope, script behavior and the saved-frame example against the build.
- [x] Deployment PASS. Ran scripts/mpd-deploy.sh, checked the installed signature and opened the release on a disposable stack copy. Both mobile packages generated with the installed runtime snapshot included the same host, bridge, event and shell sources as the tested projects. The Mac was locked, so the installed toolbar could not be clicked. The optimized editor canvas produced four byte-identical PNGs to the comparison previews.
- [x] Documentation validation PASS. Checked the guide, API descriptions and limitations against the release, the package manifests, response to rotation and the saved-frame and playback evidence.
