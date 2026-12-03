---
type: audit
title: Arcade Sprite Games Gap Analysis
description: What broke or was missing when building maze-chase, platform-climbing and missile-defense games in Hype sprite areas, what this change fixed, and what remains.
updated: 2026-11-28
---

# Arcade Sprite Games Gap Analysis

Goal: Hype sprite areas (SpriteKit scenes driven by HypeTalk) should be good
enough to build real, playable arcade games — a maze chase, a platform climber
and a missile-defense game — by a person scripting or by Hype's AI, using
Hype's own image / 3D-model generation for the art.

Method: read the sprite runtime end to end (`SceneSpec` → interpreter sprite
commands → `StackRuntime` → `CardCanvasNSView` sprite dispatch →
`SceneBridge` → `HypeSKScene`), the existing maze template
(`SpriteGameTemplateBuilder`, `TestStacks/PacmanAccessibilityTestbed.hype`),
the AI asset tools, and then build the three games in the running app through
the debug bridge. Each gap below is tagged with how it was established:
**[observed]** in the running app, **[code]** by reading the code path, or
**[test]** by a failing regression test written before the fix.

Status legend: ✅ fixed in this change · 🟡 mitigated / partially fixed ·
⏭ deferred (listed under "Remaining work").

## 1. Runtime model: how a frame actually executes

Every sprite event (frameUpdate, keyDown, beginContact, mouse, actionFinished)
dispatches a HypeTalk message through `StackRuntime`. The canvas first folds
live SKNode state into a copy of the document (`liveAccurateSnapshot`), the
interpreter mutates the sprite area's `SceneSpec` JSON, the result is written
back into the document binding, and `updateSpriteViews` diffs the new spec
against the last applied one and calls `SceneBridge.applyLiveUpdates`.

That design is sound for authoring edits but had several defects for a 60 Hz
game loop.

| # | Gap | Effect on games | Status |
|---|-----|-----------------|--------|
| R1 | `applyLiveUpdates` re-stamped `physicsBody.velocity` on every update whenever the spec carried a velocity **[code][test]** | Gravity never accumulates on a body whose velocity was ever set by script: jumps hover, falling stalls. | ✅ velocity / angular velocity are stamped only when the script changed them |
| R2 | Positions were diffed against the *last applied* spec, but the script result carries the *dispatch-time* live snapshot, so every moving body got its one-frame-old position stamped back **[code][test]** | Physics bodies stutter / move slower than their velocity; action-driven nodes snap back. | ✅ live updates diff against the exact snapshot the dispatch started from |
| R3 | Any added node (spawned bullet, missile, explosion) forced a **full scene rebuild** **[code][test]** | Rebuild tears down every node, restarts every SKAction, re-fires contacts for overlapping bodies and costs a frame hitch per spawn. | ✅ added nodes are built and attached incrementally; joints/constraints/fields changes still rebuild |
| R4 | `run action` appended an `ActionSpec` but live updates never ran it; it only ran on the next rebuild (and then *every* accumulated action re-ran) **[code]** | Scripted animations silently do nothing until something else forces a rebuild. | ✅ newly appended actions run immediately |
| R5 | Setting a physics property on a node that had no live body (e.g. `set the velocity of sprite "missile"` right after `create sprite`) updated the spec only **[code][test]** | Spawned projectiles never move. | ✅ body created / replaced live when the spec's body appears or changes shape |
| R6 | Sprite events were dispatched concurrently, each with its own snapshot; a later result could overwrite an earlier one **[code]** (also observed on a leftover stack whose idle loop reverted debug edits every 2 s **[observed]**) | Lost key presses, lost score/hide updates, intermittent "doesn't work". | ✅ sprite events are serialized per sprite area; frameUpdate coalesces; repeated keyDowns of a queued key are dropped |
| R7 | Every runtime result was also re-published through `stackRuntimeDocumentDidChange`, whose handler JSON-encodes the whole document twice (assets included) on the main thread just to discover nothing changed **[code]** | Main-thread cost per frame that grows with stack size; with idle scripts a stack burns >100 % CPU **[observed]**. | ✅ sprite-gameplay dispatches skip the redundant re-publish (the canvas already applied the result) |
| R8 | Unchanged nodes (e.g. 400 maze walls) were fully re-applied every frame **[code]** | O(nodes) main-thread work per frame. | ✅ scene specs are `Equatable`; unchanged nodes are skipped |
| R9 | Gameplay mutations were document edits: every frame dirtied the stack, registered an undo step and triggered autosave/recovery writes of the whole SQLite package **[observed]** (samples show `fileWrapper`/`HypeSQLiteStackStore.save` on the main thread during play) | Multi-ms main-thread stalls; a stack saved mid-game reopens mid-game; Undo steps through game frames. | ✅ browse-mode sprite scene state and globals are **play-session state** on the canvas (`SpritePlaySession`); the document is written only when something persisted changes, and leaving browse mode or the card restores the authored scene |
| R10 | Every visible statement inside a handler published the whole document to the main thread mid-handler ("progressive publish"), where `MainContentView` JSON-encoded the document twice to compare it **[observed]** | A 20-sprite frameUpdate took **~1350 ms** **[observed]**. | ✅ gameplay dispatches don't publish mid-handler (`progressivePublish: false`) |
| R11 | The runtime-status refresh (fired at the start and end of every dispatch) called `runtime(for:)`, which **replaced the running dispatch's document** with the authored one **[code]** | Lost updates; forced the expensive merge every frame. | ✅ read-only `existingRuntime(stackID:)` for status and cancel |
| R12 | `PaintLayer.isEmpty` scanned the 800×600 RGBA bitmap byte-by-byte through a generic iterator on every canvas redraw **[observed]** | Tens of ms per redraw while playing. | ✅ word-wise scan; gameplay results that changed nothing persisted no longer redraw the card |
| R13 | Every handler call, function call and even built-in call (`min()` first checks for a user handler) hashed each script on the path for the parse cache **[observed]** | Gearworks Climb frame: **59 ms** in a debug build. | ✅ MRU identity fast path → **13.5 ms** |

## 2. HypeTalk surface

| # | Gap | Effect | Status |
|---|-----|--------|--------|
| H1 | No held-key state — only `keyDown` / `keyUp` events (with OS auto-repeat) **[code]** | Smooth movement and diagonal input are impossible; scripts juggle flags; repeats flood dispatch. | ✅ `keyIsDown("left")` and `the keysDown`; state clears when the window loses key focus |
| H2 | No way to change a sprite's texture at runtime **[code]** | No walk cycles, facing, power-up looks, damage flashes. | ✅ `set the image of sprite "x" to "asset"` (aliases `texture`, `asset`) and getter |
| H3 | `run action "setTexture …"` / `"animate …"` lower-cased the whole action string so the action type and parameter keys never matched **[code][test]** | Texture/animation actions were dead. | ✅ action type and keys matched case-insensitively; values keep case |
| H4 | No overlap test without physics bodies **[code]** | Grid/kinematic games (maze, missile defense) must hand-roll AABB math. | ✅ `intersect(sprite "a", sprite "b")` (HyperTalk's `intersect`), also for parts |
| H5 | `create sprite "x"` with an existing name created a duplicate that no reference could reach **[code][test]** | Restarting a level leaks unreachable duplicates. | ✅ `create sprite/shape` replaces an existing node of the same name (fresh node) — level setup is idempotent |
| H6 | No script control over a node's physics body shape / removal **[code]** | Spawned sprites get a default body that falls and collides with everything. | ✅ `set the physics of sprite "x" to "circle"/"rect"/"none"/"edge"` |
| H7 | Velocity is SpriteKit-style (+Y up) while positions are top-left (+Y down) — undocumented **[code]** | AI and humans write inverted jumps. | ✅ documented prominently in the guide (not changed: would break existing stacks) |
| H8 | Debug `runScript` had no host provider, so `choose browse tool` silently did nothing **[observed]** | Agents could not switch a stack into play mode. | ✅ runScript passes the AppKit host provider; new `debug/setTool`, `debug/spriteInput`, `debug/stepSpriteFrames`, `debug/spriteState`, `debug/captureSpriteArea` |
| H9 | **A scene (or node) script could not call its own handlers or functions** — the handler's execution context dropped the dispatch's script context, so `updatePlayer dt` silently did nothing and `tileAt(c, r)` returned empty **[test]** | Game logic could not be decomposed at all; every sample game failed until fixed. | ✅ `MessageDispatcher` passes the script context into each handler |
| H10 | **Sprite changes made inside a called handler were lost**: the caller's cached sprite-area batch was flushed over the callee's result, and the callee did not see the caller's pending changes **[test]** | `showBanner`, `placePlayer` and similar helpers appeared to do nothing. | ✅ batch flushed/reset around handler calls and `send`; fuzz relation "inline == called handler" |
| H11 | `create shape "x" with type circle` ignored the type (`type` lexes as a command keyword) **[test]** | Circles came out as rectangles. | ✅ parser accepts the keyword |
| H12 | No millisecond clock (`the milliseconds` returned empty) **[observed]** | Timing code broke silently. | ✅ `the milliseconds` / `milliseconds()` |
| H13 | Runtime errors report the handler's first line, not the failing statement's line **[observed]** | Slower debugging. | ⏭ deferred |
| H14 | A one-line `if … then stmt` followed by an `else` line binds the `else` to the one-line `if` (HyperTalk semantics) and `by`/`last`/`next` are reserved **[observed]** — both bit the sample games | Silent logic errors in AI- and human-written games. | ✅ documented as gotchas in the guide and the `arcade_games` skill |

## 3. Assets

| # | Gap | Status |
|---|-----|--------|
| A1 | Image generation (`generate_sprite_asset`, OpenAI) works for single sprites; there is no HypeTalk command (AI-tool only). | Accepted: generation is a paid, authoring-time side effect and stays an AI/authoring tool. |
| A2 | 3D models (Meshy) can only be shown in Scene3D parts — **no path from a 3D model to a 2D sprite** **[code]**. | ✅ new `render_3d_model_to_sprite` AI tool renders a model asset off-screen (SceneKit) to transparent PNG sprite assets, optionally as N-frame turntables. |
| A6 | The AI had no way to check that a game it wrote actually plays. | ✅ new `simulate_sprite_scene` tool (headless `SpriteSceneSimulator`): messages, held keys, N frames → errors, positions, labels, globals. |
| A3 | Sprite-sheet slices / animation clips exist in the repository model but the runtime ignores them **[code]**. | ⏭ deferred; frame animation works with per-frame assets + `set the image`. |
| A4 | Generated 1024 px images placed with `create sprite … with asset` render at native size **[code]**. | 🟡 guide tells authors to set width/height; samples do. |
| A5 | Chroma key isn't applied to sprite textures **[code]**. | 🟡 generation requests transparent backgrounds; noted in guide. |

## 4. Sound

| # | Gap | Status |
|---|-----|--------|
| S1 | `play` stops the previous sound first (single channel), so rapid SFX cut each other off **[code]**. | ⏭ deferred (samples use short note phrases; polyphonic SFX is follow-up work). |

## 5. AI guidance

The guide described individual sprite commands but no *game architecture*: no
frame-rate-independent loop, no state machine, no level setup / restart
pattern, no enemy AI patterns, and it taught `keyDown`-sets-velocity movement
(which stops on any key-up and fights auto-repeat). ✅ `HypeTalkGuide` and
`HypeTalk-LLM-Context.md` now carry an "Arcade game architecture" section with
the loop, state machine, input polling, grid movement, kinematic platforming,
spawning/cleanup and asset-generation workflow, and the three sample stacks
are parser-validated references.

## 6. Per-genre summary (before this change)

- **Maze chase** — worked only as a physics toy: movement by velocity on
  keyDown, ghosts with constant velocity and no AI, pellets removed from the
  *document*, no lives/levels/restart, R2 jitter against walls.
- **Platform climber** — jumps hovered or stalled (R1), barrels spawned by
  rebuild (R3), no held-key running (H1), ladder logic depended on contact
  begin/end pairs that R6 could reorder.
- **Missile defense** — every interceptor/explosion spawn rebuilt the scene
  (R3), new nodes had no live physics (R5), no overlap test for blast radius
  without bodies (H4).

## Measured result

Debug build, MacBook, driving frames through the real app pipeline with
`debug/stepSpriteFrames` (canvas queue → runtime → reconcile):

| Scene | Before | After |
|---|---|---|
| 409-node maze testbed + 20 scripted movers | ~1350 ms / frameUpdate | ~17 ms |
| Lantern Maze (4 enemy AIs, grid movement) | — (scripts could not call handlers) | ~18 ms |
| Gearworks Climb (kinematics, cogs) | — | ~13.5 ms |
| Skyshield (spawning, trails, blasts) | — | ~14 ms |

The deployed app is an optimized (release) build, so these are upper bounds.

## The three sample games

Captured from the running app with `debug/captureSpriteArea` while
driving input through `debug/spriteInput` / `debug/stepSpriteFrames`:

| Lantern Maze | Gearworks Climb | Skyshield |
|---|---|---|
| ![Lantern Maze](images/arcade/lantern-maze.png) | ![Gearworks Climb](images/arcade/gearworks-climb.png) | ![Skyshield](images/arcade/skyshield.png) |

## Remaining work (follow-up PRs)

1. Polyphonic SFX channel and procedural "chiptune" effects (S1).
2. Sprite-sheet slice / clip playback in `SceneBridge` (A3).
3. Serialize *all* runtime dispatch sources (idle, timers, `send … in`)
   against sprite dispatch, not just sprite events (R6 residual).
4. Statement-accurate line numbers in runtime errors (H13).
5. A progressive publish from a non-gameplay handler still overwrites an
   authoring sync that lands while it waits (pre-existing; gameplay
   dispatches are exempt).
