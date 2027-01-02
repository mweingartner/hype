# Mobile sprite areas

Reuse the scene bridge in HypeCore. Mac preview renders a single offscreen frame. An iOS SKView owns the live scene, updating existing nodes as the runtime edits the document. Send scene events through the same interpreter, node ancestry and card navigation as other parts. Scene identity controls initial load, independent of frame and rotation.

Design review accepts the existing target picker, accessibility label, bounds and clipping. Measure the saved frame separately because scripts may immediately change it. Security review requires no script, playback, action, media extraction or external loading during preview. Use the existing runtime and embedded assets on device. No new permissions, file format, network, keychain or AI access.

## Revisions from device testing

A running scene exposed two issues. Aspect Fit on a narrow surface introduced black bands. Center the fitted viewport in the declared background and leave transparent margins clear. A frame counter read an empty value from the millisecond clock. Use the same Unix epoch as the existing seconds property, allow local shadowing of the bare name and keep time-dependent checks out of deterministic replay.

## Conditions for Builder

- Keep lifecycle messages ordered and frame dispatch bounded. Ignore stale targets.
- Preserve existing desktop behavior and use real SpriteKit nodes.
- Verify package compilation, saved frames and live motion. Keep all user documents and captures local.
