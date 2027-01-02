# Design

Keep LayoutResolver as the only projection entry point. After solving explicit constraints in local safe coordinates, repair only Adaptive layouts. Determine separation from authored rectangles, preserving intentional overlap and ignoring invisible parts. Solve horizontal and vertical order along intersecting lanes. Use available space before reducing control sizes. Respect minimum hit sizes, canvas anchors and linked edges. Allow a secondary axis when the preferred direction is infeasible. Validate unresolved pairs in HIGLayoutCatalog and present actionable guidance in DeviceCanvas. Reuse the existing SwiftUI card surface and make no model changes.

A uniform scale shrinks touch targets. A global grid changes the design even when there is no overlap. Prefer local changes and verify the original landscape example, an overfull row, constrained cases and the unchanged policies in core tests, rendered previews and generated apps.

## Conditions for Builder

- No saved edits, implicit constraints, migration, new preferences, network access, permission changes or script execution in preview.
- Respect pins, hidden parts, existing overlaps and minimums. Bound work and avoid oscillation on dense or impossible input. Keep part identity and layer order stable.
- Verify the original failure in Simulator and check interactive frames, non-Adaptive cases, fuzz suite, release bundle and installed editor.
