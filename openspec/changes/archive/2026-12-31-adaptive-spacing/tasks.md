# Verification

The mpd executable was unavailable. This record tracks the project directives and checks performed directly.

- [x] Design mock PASS. Reproduced the 12 px landscape intersection in the saved preview and Simulator captures.
- [x] Architecture PASS. Reviewed the shared projection, constraint solver, validation and generated runtime.
- [x] Design review PASS. Reuse existing sheets and the accessible warning popover. Preserve intentional layering.
- [x] Security plan PASS. Keep the change in value geometry and local validation. See the design conditions.
- [x] Build PASS. Compiled the authoring app and generated projects on Xcode 27.3. Solved projected row and column spacing, regular grids, edge pins, linked axes and fallback warnings in HypeCore.
- [x] Security review PASS. The staged source diff only handles safe-area geometry, conflict messages and descriptions. It introduces no persistence, file reads, launches, script dispatch or permission changes. Graph size and pass counts are bounded. A staged Gitleaks scan found no leaks.
- [x] Design sign-off PASS. Reviewed the two sample layouts in device captures and the updated UI guidance. Confirmed the original 4 pt intersection became a 12 pt gap. Artwork and both footer margins remained fixed.
- [x] Tests PASS. 51 focused tests passed, including 12 Adaptive regressions and two AppKit tests. The final project test wrapper included generated standalone builds for all four platforms and interpreter fuzz and metamorphic suites. It reported 3,685 passes, 31 skips and zero failures in 3,716 test records. Opt-in integrations, local fixtures and empty regression seed lists account for the skips.
- [x] Documentation PASS. Updated the guide, screenshots, architecture, decisions and HypeTalk reference.
- [x] Deployment PASS. Verified the optimized app signature, launched the installed Mac app on a synthetic stack and checked the installed runtime snapshot against the implementation and generated packages.
- [x] Documentation validation PASS. Checked the algorithm, projection order, warning behavior and examples against the tested implementation and captures. Verified the links in the guide and archive.

## Device evidence

- Replayed the 800 × 600 card from the previous [layout checks](../2026-12-30-device-layout-parity/tasks.md). The four colored bounds matched in all 21 pairs of previews and Simulator captures. The iPhone 17 landscape square ended at pixel 334. Ready started at 370, formerly 322, on a 3× screen.
- Added a separate 800 × 600 card with Back, Pause and Next at 230 × 52 pt, ten numbered 64 × 50 pt buttons and a pinned 160 × 44 pt Save button. The resolver found no overlaps on 40 device profiles. In iPhone 17 portrait all 14 button outlines matched the preview. XCUITest checked accessible frames and minimum tap sizes. An edge tap on 7 changed its label to OK in place. Together the two cards yielded 98 matching regions in 22 pairs.
- Checked 369 feasible regular grid and window size combinations and 1,000 seeded layouts with unequal button dimensions. No new overlaps were observed. The seeded set also preserved order. A 100-button case fit on a 402 × 778 pt safe area. Deliberately overfull 250- and 500-button cases cannot fit at phone hit-size minima and retained conflicts. These are local layout measurements and simulator checks. No physical-device test is implied.
