# Design

LayoutResolver identifies adjacent visible, unconstrained shapes in the same layer and group. Project the bounds once, reserve that footprint during AdaptiveSpacing and restore each member using the same translation and scale. Leave full-span decoration, other policies, explicit links, hidden shapes and controls alone. Exclude ambiguous sets intersecting controls. Bound grouping cost on dense imports. Preserve point sizes on roomy screens.

In Adaptive use extra vertical space for narrowed paragraphs before solving constraints and spacing. Keep text at its authored size. In TargetRuntimeControlViews draw multiline previews with a static view instead of instantiating a platform editor. Keep editable runtime bindings and secure fields separate. If a locked field still overflows, allow scrolling on Mac and iOS while keeping preview on the first page. Share local keyboard geometry in preview with gestures disabled and match the authoring renderer’s masking for secure fields. Verify with DeviceCanvasTests, core geometry tests and the installed editor. Compare preview and generated-app screenshots, including both orientations on phone and tablet.

## Conditions for Builder

- No persisted groups, new script execution, device permissions, provider calls, credentials or changes to file formats and deployment security.
- Work on copies only. Remove handlers for isolated launch comparisons and use a generic map region. Keep captures and documents private. Preserve original package bytes and the user's other edits.
- Ignore degenerate shapes. Respect pins, layering and existing interaction minima. No unbounded grouping graph, invisible hit targets, live media or cleartext secure fields in preview.
