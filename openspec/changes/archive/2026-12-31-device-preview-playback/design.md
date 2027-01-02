# Device playback

MainContentView owns an optional session per window. DeviceCanvasToolbar switches between idle and running. A fresh StackRuntime receives value-typed document state, private notifications and no editor binding or registry entry. DeploymentLifecycle opens the current card, honoring redirects. The target surface renders live controls. Use the existing magnified DeviceCanvas host for native event transforms. Share the mobile SpriteKit scene and dispatch queue, converting AppKit pointer events to the same scene positions as touches.

Design review keeps the Run action distinct from Test in Simulator. Preserve zoom and orientation through Stop and restore the unchanged authoring selection. Security review requires script effects to stay out of editor document notifications, host commands, privileged file operations and undo. The normal permission gate must remain in place for script network requests. Run may start active controls and media. Dispose running tasks and views on exit. No new persisted options.

## Conditions for Builder

- Keep static previews inert. Isolate lifecycle, errors and edits and reject callbacks from a stopped session.
- Reuse the runtime message hierarchy, card geometry, scene handling and navigation.
- Exercise live content and compare placement, timing behavior and interaction in both orientations. Keep user content local.
- Initialize Select before creating an editable sprite canvas. The existing default Browse can dispatch sceneDidLoad on the authoring document and autosave a script mutation before Preview appears. Preserve explicit Browse, normal stack opening messages and the tool defaults for stacks without sprite areas. This is a view-state decision with no migration.
- The installed editor also reassigns saved coordinates to a map during canvas creation. Avoid an identical binding write while keeping locationResolved and genuine changes. Exercise the setter with counted writes and validate the complete package as well as decoded values across launch and playback.
