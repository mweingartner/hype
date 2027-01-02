# Design contract

Keep the existing device picker and part frame. Preview shows the saved scene inside the clipped part, with its own scale mode inside the resolved card geometry. A running device shows the same framing, including on rotation, and animates after load. Empty scenes keep their background. A missing renderer must have a legible fallback. Retain the part name for accessibility and honor visibility and enabled state. Send touches through the scene coordinate system. Keep the preview inert.

Acceptance requires a saved-state comparison and separate proof of live motion in both orientations on phone and tablet. Never substitute a field or generated graphic.
