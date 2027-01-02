# Architecture

1. TargetRuntimePackageBuilder produces platform-specific Xcode settings, a portable HypeCore source snapshot and a runtime-only shell. Move platform-neutral shape logic outside AppKit. Isolate unavailable platform APIs. Drive lifecycle with StackRuntime and use a generated-project compile test.
2. LayoutResolver owns frame projection, safe insets and constraint precedence. Share the runtime presentation of ordinary controls and layers with an inert device preview. Keep authored and displayed coordinates separate. Support adaptive placement preserving control size when possible. Test matching bounds against Simulator screenshots.
3. StackTargetSelectionSheet holds a draft, offers a device and explicit orientation/size selection, displays a miniature and applies one tracked edit. Persist the existing stack size and target fields. Cancel must abandon the draft.
4. MainContentView and GoMenuCommands expose zoom, device selection and validation. Use SwiftUI-native layout and an AppKit scroll surface where hit testing must track magnification. SimulatorLaunchSheet uses the chosen target. Validation reuses HIGLayoutCatalog. Keep release builds and tests usable on the selected Xcode installation.

## Conditions for Builder

- Never modify user fixtures or persist window size, preview device, zoom, or projected parts. Make author-requested changes undoable.
- Do not run scripts or network-capable controls in previews. Dispatch startup only inside the actual runtime. Bound lifecycle redirection. Keep permissions and AI policy intact.
- Generate source from trusted build resources. Escape interpolated stack names, use safe project names and process arguments, and omit credentials. Do not package private files.
- Validate numeric inputs, keep deployment errors visible, preserve supported targets and test exported projects with isolated fixtures.
