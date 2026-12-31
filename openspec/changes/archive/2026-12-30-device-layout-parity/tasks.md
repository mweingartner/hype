# Verification record

The `mpd` executable was unavailable. This is a manual record of the repository directives and direct checks on Xcode 27.3. No CLI gate state was created or overridden.

- [x] Design mock PASS. See [mock](mock.md) for the existing patterns, states, keyboard paths and acceptance criteria.
- [x] Architecture PASS. See [design](design.md) and the [scenarios](specs/device-layout/spec.md).
- [x] Design review PASS. Keep primary size, additional targets and presentation separate. A passive preview leaves the authoring canvas intact.
- [x] Security plan PASS. Reviewed document, export and script boundaries in the design conditions.
- [x] Build PASS. Restored generated applications and scripted navigation, then shared device layout, added the setup draft and finished zoom, validation and Simulator selection.
- [x] Security review PASS. Reviewed the staged sources for script dispatch, file paths, process arguments, snapshot contents and permission changes. Previews use a stub provider and inert substitutes for live content. The export snapshot uses a source allowlist and excludes MCP. Migration works on a temporary copy. Gitleaks 8.30.1 found no leaks in the staged changes.
- [x] Design sign-off PASS. Inspected New Stack, Stack Settings, the zoomed preview and generated runtime screens. Verified device selection, orientation and layout controls. A UI test exposed an oversized accessibility frame. The corrected frame and edge tap were both verified.
- [x] Tests PASS. `scripts/mpd-test.sh` reported 3,704 tests across launch, core and CLI suites. Counting test records gave 3,673 passed, 31 skipped and zero failures. Skips include opt-in integrations, local fixtures and empty regression seed lists. The generated Mac, iPhone, iPad and tvOS Xcode builds, interpreter fuzz and metamorphic suites ran. A separate focused run included both AppKit canvas tests, verifying layer composition and coordinate conversion at 50%, 100% and 150%.
- [x] Documentation PASS. See [the guide](documentation.md), architecture, decisions, SQLite storage and HypeTalk references.

## Reproducing the visual checks

Use an 800 × 600 stack with an orange background stripe at (0, 60, 800, 20), a green card square at (20, 20, 100, 100), a blue button at (40, 180, 220, 60) and another at (620, 540, 160, 44). Pin the second button 20 pt from the right and 16 pt from the bottom. Have openStack and openCard successively rename the first button. Use an in-memory copy in the same post-startup state when rendering TargetPreviewCanvasView. The editor itself never needs to run startup handlers to show a preview.

Compare the outer bounds of the four colored regions in the preview rendered at device scale with full-resolution Simulator captures. Keep system bars visible and use full-screen windows. Exclude system chrome, text rasterization and native focus decoration from the comparison.

| Destination | Cases | Maximum absolute edge difference |
| --- | --- | --- |
| iPhone 17 | All four policies in portrait and landscape | 0 px |
| iPad Pro 11-inch (M5) | All four policies in portrait and landscape | 0 px |
| Apple TV 4K at 1080p | All four policies | 0 px |
| iPhone 18 Pro | Fit in portrait | 0 px |
| Standalone Mac | All four policies at 900 × 418 pt | Under 2 px accounting for the title bar and capture scale |

The Simulator checks covered 21 pairs and 84 regions. A separate two-card iPhone Air stack launched through Hype’s simulator launcher. XCUITest checked the Next button at (30, 153, 360, 60), tapped 5% from its left edge and verified the second card’s Arrived button at (30, 228, 360, 60). No physical-device or live media equivalence is claimed.

## Release verification

- [x] Deploy PASS. The deployment script installed the optimized build in Applications. Verified the deep signature and binary, launched the installed app and inspected New Stack. A standalone export harness loaded the installed source snapshot. Its generated Mac project built successfully.
- [x] Architecture documentation validation PASS. Checked profile selection, safe-area insets, projection and pin precedence, v3 migration and runtime boundaries against source, tests and measurements.
- [x] Design documentation validation PASS. Checked the guide against the two sheets, actual menu labels, preview actions and Simulator orientation behavior. Verified document and screenshot links.
