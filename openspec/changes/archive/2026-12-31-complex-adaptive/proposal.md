# Preserve drawings and readable fields in Adaptive

## Why
Testing copies of existing stacks showed that independently repositioning shapes pulled drawings apart even on larger screens. A wide paragraph also truncated on a narrow phone with spare height. A native editor could leave a missing-view symbol in a static capture.

## What
Resolve nearby shapes as a unit where safe. Use extra height for wrapped fields. Render inert multiline text without a native editor.

## Impact
Device layout, target preview and generated apps. Existing documents retain their original geometry and format.
