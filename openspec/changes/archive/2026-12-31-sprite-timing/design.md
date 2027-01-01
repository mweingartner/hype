# Sprite timing

Use SpriteKit timestamps, accumulating fractional steps per scene. Keep bounded work while busy and submit only one ordered batch when available. Each step is a full normal handler on the preceding state. Finish early on navigation, pause, scene replacement, cancellation or error. Advance native physics and actions only through SpriteKit. Avoid presenting intermediate setter results and avoid costly comparisons when the runtime base stays unchanged. Preserve the merge on reentrant document changes.

## Verification

Exercise fractional refresh, stalls, reset, input, fixed increments, elapsed seconds and dispatch termination. Compare measured motion in the Mac app, Run and standalone iPhone and iPad simulators using copies. Run the configured test and deployment commands and verify the installed bundle.

## Conditions for Builder

Keep work bounded under overload. Scope batching to automatically scheduled frames. Preserve the normal message hierarchy, script permissions and cancellation checks. Do not change stored data, grant providers access or transfer script state across windows. Keep user documents and local recordings private.
