# Device playback controls

Keep the idle Preview and its existing device menu. In the preview toolbar put Run with a play symbol beside Edit. Replace it with Stop while playing and keep Rotate, Zoom and device selection in reach. Use accessible text labels and a tooltip explaining script activation and temporary changes. Route card navigation through playback, show loading and script errors inline and always keep Stop reachable. Stop returns to the idle preview on the authored card. Edit also exits playback.

Acceptance requires real animated scenes, pointer input at Fit and zoom, rotation without a second scene load, navigation and source isolation. Compare a working copy on iPhone and iPad in both orientations against standalone Simulator.

The installed-app check exposed an earlier entry point. Opening an editable stack with sprite areas must select the authoring tool before the native canvas can start its scene. Edit must also return there. Runtime and browsing-only stacks must retain Browse. Verify a fresh copy byte for byte across opening, preview, rotation, playback, Stop and Edit.
