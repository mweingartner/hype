# Design — arcade-sprite-games

## Actor

Architect (Claude Code session; `mpd` CLI is not installed on this machine, so
phases are recorded in these artifacts instead of `.mpd/state`).

## Context

Browse-mode sprite gameplay runs through the same path as every other runtime
dispatch: snapshot (`liveAccurateSnapshot`) → `StackRuntime` queue →
interpreter mutates `SpriteAreaSpec` JSON → result written into the document
binding → `updateSpriteViews` → `SceneBridge.applyLiveUpdates(spec,
previousSpec)`. `previousSpec` was the last *applied* spec, so anything the
live simulation changed between snapshot and apply was treated as a script
edit and stamped back. See the gap analysis for the full defect list.

## Goals / Non-Goals

Goals: correct, cheap per-frame reconciliation; serialized sprite events;
input polling; texture swap; overlap test; physics control; idempotent setup;
3D→sprite rendering; guidance; three playable samples; automated play-testing
hooks.

Non-goals: a separate runtime scene model (R9), polyphonic SFX (S1), sprite
sheet clip playback (A3), serializing non-sprite dispatch sources.

## Decisions

1. **Baseline-diff reconcile.** `dispatchThroughRuntime` keeps the snapshot it
   sent; `applyDispatchResult` hands it to the canvas
   (`noteRuntimeBaseline(_:)`) before writing the result. `updateSpriteViews`
   uses the baseline's active scene for that part as `previousSpec` (consumed
   once), else falls back to the last applied spec. With serialized sprite
   events the baseline is exactly the state the script saw.
2. **Stamp-on-change for simulation-owned properties.** Position, rotation,
   alpha, hidden, velocity and angular velocity are written to the live node
   only when they differ from `previousSpec` (or the node is new / previous is
   unknown). Other properties are written when the node spec differs at all.
   Nodes whose spec `==` previous are skipped (`Equatable` synthesized on the
   scene value types; no Codable change).
3. **Incremental structure.** Removed ids → remove subtree (existing). Added
   ids → build with `makeNode` and attach to the registered parent (or the
   scene) in spec order, parents first. If `joints`, `sceneConstraints` or
   `fields` differ from previous → full rebuild (they reference nodes by name
   and are rare at runtime).
4. **Live physics.** If the node's `physicsBody` spec appears, disappears, or
   its `bodyType` / node size / asset changes vs previous, rebuild that node's
   body with the same builder `makeNode` uses (velocity carried over unless
   the script set one).
5. **Actions.** If a node's `actions` array grew vs previous, run the
   appended `ActionSpec`s with `buildAction` (named completion events
   preserved).
6. **Serialized sprite dispatch.** Per sprite-area FIFO in the canvas. One
   dispatch in flight per area; the next starts (and snapshots) after the
   previous result was applied. frameUpdate is coalesced (at most one queued);
   a keyDown whose key is already queued is dropped (auto-repeat). Mouse-move
   (`mouseWithin`) is coalesced like frameUpdate. Queue cleared on scene
   close / card change / error-block.
7. **No redundant re-publish.** `StackRuntime.dispatchAndWait` gains
   `publishesDocumentChange: Bool = true`; sprite gameplay dispatches pass
   `false`. Other callers unchanged.
8. **Key state.** `SpriteKeyboardState` (HypeCore, lock-guarded singleton like
   `SpriteSceneMouseState`) holds normalized key names. Canvas key down/up in
   browse mode updates it; `resignKey` / leaving browse / scene close clears
   it. `keyIsDown(name)` accepts the names `the key` produces plus aliases
   (`arrowleft`→`left`, `spacebar`→`space`). `the keysDown` returns a
   comma-separated sorted list.
9. **`intersect(a, b)`.** Special-cased in `.functionCall` so object-reference
   arguments are resolved, not evaluated to contents. Sprite nodes use
   axis-aligned bounds `position ± size*|scale|/2` (rotation ignored,
   documented); parts use their rects. Name strings are accepted as sprite
   names. Unresolvable → "false".
10. **Texture property.** `image`/`texture`/`asset` on sprite nodes resolves a
    repository asset by name (case-insensitive) and sets `assetRef`; if the node
    has no size yet it adopts the asset size. Unknown asset → runtime error
    "No image asset named …" (do not silently swallow, per decisions.md).
11. **Physics property.** `physics` ∈ {none, rect, circle, texture, edge}.
    `none` removes the body spec. Others create/replace the body with
    `affectedByGravity` default **false** for script-created bodies via this
    property (arcade default) — documented.
12. **Idempotent create.** `create sprite|shape "x"` removes any node named
    "x" in the target scene first (case-insensitive), then appends a fresh
    node with a new id.
13. **`run action` parsing.** Match `ActionType` case-insensitively; keep
    parameter values' original case; map lower-cased keys to the camelCase
    keys `SceneBridge` reads (`assetname`→`assetName`, etc.).
14. **3D→sprite.** `render_3d_model_to_sprite(model_asset_name, asset_name,
    size=256, yaw=0, pitch=-15, frames=1)` in the authoring catalog only. Loads
    via `Scene3DAssetLoader`, auto-frames the bounding sphere with an
    orthographic camera, default lighting, clear background, `SCNRenderer`
    snapshot → PNG → `Asset(kind: .imageTexture, tags: ["ai-generated",
    "rendered-from-3d"])`. Frames > 1 → names `asset_name_1…N`, yaw stepped
    360/N. Caps: size ≤ 1024, frames ≤ 16. macOS-only (`#if canImport
    (SceneKit) && canImport(AppKit)`), otherwise a clear error.
15. **Debug bridge.** `debug/setTool {tool}`, `debug/spriteInput {area?,
    key?, phase: down|up|tap, x?, y?}` (mouse when x/y given),
    `debug/spriteState {area?}` (live nodes + frame metrics),
    `debug/captureSpriteArea {area?}` → PNG under the app temp directory. All
    gated by `allowMCPMutations()` except state reads.
16. **Samples.** HypeCore `ArcadeSampleStacks` builds the three stacks
    (assets from `TestStacks/ArcadeAssets/*.png` when present, procedural
    fallback otherwise); builder writes `TestStacks/<Name>.hype` SQLite
    packages. Scripts are plain HypeTalk strings validated by the parser in
    tests and simulated headlessly in interpreter tests.

## Risks / Trade-offs

- Serialization adds at most one handler latency to input (ms). Accepted.
- Skipping the runtime re-publish for sprite dispatches means other windows
  watching the same stack update on their next ordinary change. Only one
  window hosts a given stack's canvas, so accepted.
- `create sprite` replace semantics change behavior for scripts that relied on
  duplicates; duplicates were unaddressable, so practical impact is nil.

## Test plan

- `SceneSpecEquatableTests` (HypeCore): equality / inequality per field.
- `ArcadeHypeTalkTests` (HypeCore): keyIsDown/keysDown, intersect (sprites,
  parts, names), image property + missing-asset error, physics property,
  create replace, run action case.
- `ArcadeSampleStacksTests` (HypeCore): each sample builds, every script
  parses, headless simulation of scripted frames: maze player moves on grid
  and eats seeds, platform gravity/jump lands on girder, missile blast
  destroys meteor; win/lose transitions.
- `SceneBridgeReconcileTests` (HypeTests): velocity not re-stamped,
  position not snapped back, incremental add without rebuild, new body
  created, appended action runs, unchanged node skipped.
- `InterpreterFuzzTests`: grammar fuzzer gains `keyIsDown`, `intersect`,
  `the keysDown`, sprite `image` / `physics` sets.
- Render tool: executor test with a generated OBJ model asset → PNG asset.

## Conditions for Builder

1. No `Codable` change to any scene type; `Equatable` only.
2. Never stamp position/rotation/velocity/angularVelocity/alpha/hidden on a
   live node unless the spec value differs from `previousSpec` or there is no
   previous node.
3. Serialization must not deadlock: every queued dispatch completes (result
   applied or error/cancel) and advances the queue; queue cleared on scene
   teardown and on `blockSpriteDispatch`.
4. `publishesDocumentChange: false` only for sprite gameplay events.
5. New HypeTalk functions must not become reserved words; existing variables
   named `keysDown`, `intersect` etc. keep working.
6. Missing-asset `set the image` is a reported runtime error, not a no-op.
7. `render_3d_model_to_sprite` must not be in the runtime tool catalog, must
   enforce caps, must not read files outside the repository asset.
8. Debug capture writes only under the app temporary directory.
9. Keep `swift test --no-parallel --filter HypeCoreTests --filter
   HypeCLITests` green and extend the fuzz suite.
