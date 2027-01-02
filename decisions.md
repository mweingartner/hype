---
type: decisions
title: Hype Decisions & Guardrails
description: Durable product-behavior and build guardrails (persistence, scripting, AI tooling, providers, runtime) — mandatory for substantive changes.
updated: 2027-01-01
---

# decisions.md

Product decisions and guardrails for how Hype should be built and behave.

These decisions are normative for agents and contributors. Read this file with
`architecture.md` before changing product behavior, persistence, scripting,
AI tooling, SpriteKit/Scene3D integration, provider integrations, or stack
document semantics.

## Product Architecture Guardrails

- Persist document state in self-contained SQLite-backed `.hype` packages. The runtime model remains value typed through `HypeDocument`, `Stack`, `Background`, `Card`, `Part`, `SpriteAreaSpec`, and `SceneSpec`.
- Do not persist live AppKit, SpriteKit, SceneKit, AVFoundation, AudioKit, or network objects.
- New stacks must ask for target platforms before normal authoring continues. The default selection is macOS, but iPhone, iPad, and tvOS are first-class selectable targets; iPad is not treated as just a large iPhone.
- The object palette must show only creation controls that work across every selected target platform. Target availability must be derived from the shipped runtime adapter catalog, not from intent or aspirational support. If a target runtime lacks a safe implementation for a control, hide that control from the creation panel and fail export validation rather than letting the user build a non-deployable stack by accident.
- Device Preview opens read-only. It must never execute handlers, load remote content or start media until the author explicitly chooses Run. Both states use the safe-area projection and rendering order of standalone deployment. Zoom, preview orientation and window size are session state.
- When opening an editable stack with sprite areas, start in Select so Browse cannot run scene handlers on the authoring document before preview. Returning to Edit from preview must also avoid activating Browse implicitly. Runtime and non-authoring stacks retain Browse.
- Run starts an independent runtime copy on the visible card with fresh globals. Honor script redirects and normal network approvals. Do not register this runtime under the author's stack ID or publish its changes, navigation or errors to the editor. Keep the running scene through rotation and zoom. Stop returns to the idle preview. Edit returns to the authored canvas. Both discard playback state without changing the document or its undo history.
- New Stack uses the selected device’s safe content size. Existing stacks keep current dimensions unless the user explicitly chooses to resize. Apply the draft as one undoable edit. Mac-only creation uses Fixed. Preserve the stored policy when decoding.
- Document version 3 adds Adaptive and the optional primary device profile ID. Migrate v2 targets on a temporary copy, retaining their existing platform defaults, dimensions and explicit policy. A missing policy in a v2 targets object means Fixed. See [SQLite storage](docs/SQLiteStackStorageDesign.md).
- Target layout behavior must remain declarative. Use target profiles, `layoutPolicy`, explicit constraints, and `LayoutResolver`; do not persist live platform view state or bake casual drag snapping into durable responsive constraints.
- Adaptive should prevent new overlap between controls and other visible parts. Preserve authored layers and explicit pins. Use available space before shrinking controls, respect platform interaction minimums when possible and report unresolved conflicts. Preserve the authored geometry when switching screens. Keep adjacent drawing components in proportion where possible without creating saved groups. Allow overflowing read-only paragraphs to scroll in Adaptive on Mac and iOS.
- AI-created card layouts must use target-aware HIG layout tools where possible. Prefer safe-area constraints, selected-target validation, and deterministic HIG arrangements over freehand coordinate sequences.
- Deployed stacks are runtime-only. Standalone exported apps must not expose edit mode, object palettes, property inspectors, script editor windows, AI/debug panels, or authoring-only preferences unless a future explicit runtime-authoring product mode is designed.
- Runtime export must validate the actual stack contents against the selected target platform. If existing parts are unsupported on a target, fail before package generation with actionable part names and reasons instead of producing a broken runtime artifact.
- Runtime export artifacts must be self-contained and diagnosable: include the embedded SQLite `.hype` package, runtime manifest, shell metadata, target app project files, runtime source dependencies needed for standalone builds, and entitlement/capability requirements; do not include API keys, local model endpoints, authoring preferences, temp files, or absolute user paths.
- HyperCard-compatible `userLevel` is stack state, not a local preference: 1 Browsing, 2 Typing, 3 Painting, 4 Authoring, 5 Scripting. It gates Hype's authoring UI, menus, script-editor access, inline field editing, paint tools, and AI authoring surfaces, but it is not a security boundary and must not replace dedicated file, network, AI-context, keychain, or debug/MCP permission checks.
- Hype intentionally keeps card/background creation, deletion, and layout mutation at Authoring or higher even though classic HyperCard allowed some card operations at Typing. In Hype, Typing means end-user text entry in unlocked fields only.
- Controls that render local media must store deployment resources in the stack, not as raw external file dependencies. PDF, video, Scene3D model, and recorded-audio file references should be copied into stack-owned assets or embedded data before runtime export. Webpage controls are the explicit exception because live web content is their purpose. Do not fetch remote media implicitly during export; require an explicit import/generation step instead.
- The target-device catalog should track Apple's currently shipping iPhone and iPad form factors and derive logical profile sizes from Xcode CoreSimulator metadata where available. Generic iPhone/iPad profiles may remain as authoring conveniences, but current device profiles must be available for emulation and regression coverage.
- Simulator testing is an authoring convenience over runtime export. It must reuse the same deployment validation and self-contained runtime package builder, never mutate the source stack, and launch Xcode's Simulator through explicit `xcrun` / `open` process arguments rather than shell-interpolated commands.
- Deployed non-macOS runtime scripts must prefer Apple built-in AI support through the runtime AI provider layer where available. iPhone and iPad default to Apple Foundation Models; tvOS must degrade gracefully until Apple exposes a supported on-device language-model runtime there. Do not embed OpenAI/Ollama/local-model endpoints or API keys in deployed non-macOS runtime defaults.
- Persist AudioKit-backed music as declarative patterns/tracks/assets in the stack; reconstruct `AudioEngine`, samplers, players, and playback tasks at runtime through providers.
- Keep `SceneSpec` and `SpriteAreaSpec` as the source of truth for SpriteKit content; `SceneBridge` projects specs into live SpriteKit nodes.
- On iPhone and iPad, rotation keeps a running sprite scene alive. Scope initial scene messages to the presentation of a card, part and active scene. Idle Device Preview shows the saved scene with actions, simulation, scripts and media idle.
- Keep held keys and simulated movement local to the presented sprite scene. A running keyboard scene can expose a collapsible controller in Run and on mobile. Deliver press and release separately. Preserve existing bodies, velocities and actions when another node changes. Keep this state out of saved scene definitions.
- Target 60 scheduled `frameUpdate` calls per active second on Mac, iPhone and iPad. Each call represents 1/60 second. Preserve existing fixed-increment and elapsed-time scripts, bound catch-up after delays and keep native SpriteKit playback on its own clock.
- Route HypeTalk through `MessageDispatcher`, `Interpreter`, and `StackRuntime` rather than bypassing the message hierarchy.
- Preserve HyperCard-style message pass-up: part -> card -> background -> active stack -> used stack scripts -> app, and scene/node -> sprite area -> card -> background -> active stack -> used stack scripts -> app.
- Multi-stack navigation must resolve through persisted stack-library metadata and return explicit project-navigation targets; app routing opens only `.hype` documents and then performs local card selection, while single-stack card navigation remains local to the active `HypeDocument`.
- Treat `.hype` stack files as self-contained user documents. User-created content should be persisted in the stack unless there is an explicit architecture-level reason to keep it external.
- Embedded video and QuickTime assets remain stack data, not persisted AVFoundation state. Runtime views may materialize those bytes into temporary files to satisfy platform playback APIs, but packages must not store temp paths or live player objects.
- Keep SQLite storage diagnosable: core stack layout, scripts, assets, AI context, SpriteKit scenes/nodes, and search indexes should be inspectable through tables, indexes, and validation views.
- Breaking document-model changes must bump `HypeDocument.currentDocumentVersion`, write the new version into `manifest.json` and `document_values`, and add a forward migration hook in `HypeSQLiteStackStore` before any old payloads are decoded.
- Migrations run on a temporary database copy during load/search/validation. Opening an older stack must not rewrite the user's source package until the user explicitly saves it.
- Only stack document windows persist launch window geometry; auxiliary windows (tool-hover panels, the script editor, the asset repository, About, the console, Theme Designer, import helper windows, and Settings) must never write it. Saved frames are app-local `UserDefaults` state (`AppLaunchState`), keyed per stack file's canonical path with a legacy global frame as the untitled-document fallback — never part of the `.hype` package. Hype does not use `NSQuitAlwaysKeepsWindows` or any system window-restoration override; the app delegate manually reopens only the single last-opened stack, so multi-window-at-launch OS restoration does not apply, and the residual race where a second document window could persist mid-session is accepted as self-healing rather than actively prevented.

## Mac editor updates

- Keep updates in the bundled Mac editor. Manual checks remain available when daily checks are off. Background downloads and installation on normal quit require opt-in. Preserve AppKit document handling when the user chooses to restart.
- Use the [signed stable release feed](docs/mac-app-updates.md) for `com.hype.app`. Require the matching bundle identifier and signed archive before extraction. Keep signature checks in force indefinitely and disable package updates and system profiling.
- Keep the Sparkle private key in the maintainer’s Keychain. Each stable version must increase. Ship the same signed and notarized app in a drag-to-Applications DMG and a ZIP. Sign and notarize the disk image separately. Keep the signed feed pointed at the ZIP and publish checksums for both downloads.

## HypeTalk Behavior Guardrails

- Generated, imported, or migrated scripts must parse through the existing parser and validator path before they are accepted as working output.
- Ollama thinking models must not think without bound by default: Hype sends the user's Thinking level (Off / Light / Full, default Light) with every Ollama request. Unbounded thinking made a single Script AI request take ~6 minutes, 96% of it hidden reasoning. Long model requests should stream and show live progress rather than a bare spinner, and Hype must not silently re-send a whole request because a reply came back empty.
- Script Editor snippets are placed structurally, not pasted at the caret: handlers never nest inside handlers, statements are indented to their block, unfilled `<#placeholder#>` tokens are syntax errors, and every library snippet must pass the syntax checker in its inserted position (enforced by `HypeTalkSnippetCatalogTests`). Library snippets must only use commands the interpreter really supports.
- AI-written scripts are never put into the Script Editor unverified: the Script Editor AI's drafts must pass `HypeTalkSyntaxChecker` (the real parser) plus the host gate's language-leak checks, and failures are sent back to the model with every error's line until clean or the attempt budget runs out. An unverified draft may only be applied by an explicit user action ("Use Anyway"), which highlights its remaining errors. Applying a script must be a single undoable edit and must not silently drop handlers the reply omitted.
- `HyperTalkConformanceCorpus` is the executable statement of HypeTalk semantics. Every case must pass (`HyperTalkConformanceTests`, `hypetalk --conformance`), interpreter changes must keep it green, and new language behavior should land with a corpus case. `TestStacks/HyperTalkConformanceDeck.hype` (regenerate with `hypetalk --write-conformance-deck <path>`) is the interactive copy.
- HyperCard semantics Hype follows: user function calls start at `me` and follow the message path; `round` is half-to-even; a chunk's container after `of` is a single factor while positions may be arithmetic expressions; trailing delimiters add no item/line and empty has zero chunks; `delete <chunk>` removes the chunk and its separator; arithmetic commands accept any container; `send "msg a,b"` passes parameters; sort modifiers follow the container; `then` may start the next line; command words and domain nouns (`status`, `body`, `file`…) are valid variable names; after `go` inside a handler, later statements resolve `this card`, part references, and `send` targets on the card it went to (dynamic path); part references (`button "Run"`, `field 2`) resolve on the current card and its background before any stack-wide fallback; `card N` is never matched against parts; `the number of this card` is the card's position.
- Deliberate deviations from HyperCard, chosen for safety with existing stacks and AI-written scripts: an unassigned local reads as empty (not as its own name; unquoted *object names* such as `field Scratch` still resolve); arithmetic results keep 15 significant digits with binary noise removed instead of applying `numberFormat` (values are strings, so 6-decimal display formatting would destroy precision in chained math); negative chunk positions count from the end (LiveCode-style), with `any` encoded by a dedicated sentinel.
- Syntax diagnostics must agree with what the interpreter accepts: the checker's fast path is the real `Parser`, and its extra passes only localize errors the parser already rejects — they never reject a script the parser accepts.
- Add parser/interpreter tests for new grammar, commands, properties, events, or legacy compatibility behavior.
- Do not silently swallow script errors. Route parse/runtime errors through existing logging and UI notification paths.
- Preserve HyperCard-style semantics where they exist in Hype: message dispatch, pass-up behavior, container ownership, and stack/card/background/object introspection.
- Preserve classic `it` semantics: commands such as `get`, `ask`, `answer`, `read`, request/reply, and explicit `put ... into it` may set `it`; ordinary `put ... into/after/before` another field, button, property, or scoped container must not clobber `it`.
- For legacy HyperCard compatibility, emulate behavior in Swift; never execute classic native XCMD/XFCN code.
- Import may enable a route-only compatibility translation for otherwise unsupported legacy movie-click scripts only when it can emit parser-validated HypeTalk that preserves explicit cross-stack navigation. Unsupported movie/window side effects stay inert and documented; scripts that cannot be safely reduced this way remain disabled as commented reference text.
- Debug HyperCard/stackimport automation must not overwrite default generated `.hype` packages that may already be open in AppKit document windows. Use isolated per-request temp output directories unless the caller explicitly requests an `outputDirectory`.
- Legacy external emulators should expose explicit script-visible outcomes (`it`, `the result`, runtime globals, visual-effect intent, or document mutation) instead of hidden no-ops.

## AI And Tooling Guardrails

- Keep AI authoring deterministic where tools exist. Prefer validated tools and templates over freehand raw script or node edits.
- Specific user intent outranks AI template defaults. Deterministic game templates may provide a baseline only when they match the requested game; explicit target names, existing-scene requirements, requested art generation, mechanics, and script behavior must be preserved through tool arguments and follow-up customization.
- SpriteKit authoring tools must fail closed when user intent names or implies an existing target. Do not create a default template area, run a narrow direct-edit shortcut, or claim success if the requested existing sprite area/scene was not actually mutated.
- Keep model prompts concise and source-grounded. Large catalogs should be discoverable through tools rather than always injected into the system prompt.
- Expand AI context through explicit, auditable tools rather than by adding large dynamic catalogs, private libraries, or broad project data directly to the prompt window.
- External scripting references should be curated into source-attributed, Hype-specific tool guides and parser-tested patterns. Do not paste large raw reference material into every model prompt or treat classic HyperTalk behavior as implemented until Hype compatibility is verified.
- Keep core deterministic creation offline. Optional OpenAI, Ollama, Meshy, web, or image-generation passes must not be required for baseline local template creation.
- Treat provider integrations as user-controlled side effects. Respect existing preferences, keychain handling, hostname allowlists, and stack-level opt-in gates.
- Keep deployed-runtime AI tools separate from authoring tools. Runtime AI may read runtime-safe stack/card/object context by default; any side-effect tool must be explicitly allowlisted by stack runtime AI settings.
- For stack context memory, use the stack-scoped AI context library and avoid secrets, API keys, credentials, or private tokens.
- Apply AI Context Library access through the centralized tool policy. Context read/import tools must be withheld from cloud providers until the stack opts in; write-only project-memory notes may remain available because they do not expose existing context. The local MCP/debug bridge is a privileged local boundary for diagnosis and automation.
- Tool changes need schema coverage and execution-path tests.
- AI transactions should preserve preview/apply/rollback semantics where applicable.
- The Built-in model (`HypeAIProvider.builtIn`) is a local provider: it needs no
  cloud AI-context opt-in, stores no credential, and must never send prompt or
  stack content off the Mac. Keep it that way.
- Built-in model weights are never fetched silently. A download starts only from
  an explicit user action, shows its size first, comes from the pinned Hugging
  Face revision over HTTPS from allow-listed hosts, and becomes active only after
  every file matches the SHA-256 pinned in `BuiltInModelManifests`. Disk use is
  visible and Hype's own copy is removable; weights adopted from the user's
  Hugging Face cache or a user directory are never modified or deleted — and are
  never trusted on size alone: small files are hashed on every lookup, weight
  files once (`BuiltInModelStore.verifyWeights`).
- Anything the Built-in engine persists must be reproducible, free of document
  or conversation content, and tamper-evident. The prompt-prefix cache holds only
  the KV state of Hype-authored prompt text (tool schemas, rules, guide — cut at
  the first `CURRENT STATE:` marker) and is rejected without a valid keyed tag.
- Tool schemas must render identically on every launch (sorted keys, no
  dictionary-order iteration): prompt-prefix caching in every provider depends
  on it (`HypeToolSchemaDeterminismTests`).
- HypeCore stays MLX-free. In-process inference lives in the macOS-only
  `HypeMLX` target behind the `BuiltInModelEngine` protocol; HypeMLX depends on
  HypeCore, never the reverse, and must not be linked into the `hypetalk` CLI.
- The Built-in engine serves one request at a time, keeps one model resident,
  never wires the full GPU working set, and takes its context cap from
  `BuiltInMemoryFitPolicy` (measured working set, a fixed system reserve, never a
  hard-coded percentage). Do not relax these without re-running a multi-hour soak
  on the smallest supported Mac.
- Whatever the Built-in engine renders before the first user turn must be
  static (rules, guide, tool schemas) — per-turn state goes with the request it
  describes. A chat template that renders tool schemas after the system text
  gets the `CURRENT STATE:` block relocated to the latest user message, behind
  a data notice and a salted `REQUEST <tag>:` heading — document text must never
  be able to forge the line where the author's request begins. Do not add
  per-turn content to the system prompt above that marker.
- Judge a candidate Built-in model on the path Hype ships: `hype-mlx-probe
  --tournament` (real engine, real tools, a real seeded stack). The Python
  harness answers tool calls with canned strings, which flatters models that
  never look and punishes models that do; use it for cross-provider comparison
  only, and bound `mlx_lm.server`'s prompt cache by bytes for dense models.
- Built-in model variants are untuned: their identifiers must not start with
  `hypetalk-`, which is reserved for tuned models whose weights contain the
  HypeTalk guide. Do not change a variant without regenerating its manifest
  (`scripts/built-in-model/generate_manifest.py`) and re-running the authoring
  tournament against the exact artifact.

## Game Recipe Authoring Guardrails

- Game-authoring recipes compile through the deterministic `RecipeCompiler` to
  validated HypeTalk. The compiler is the single authoritative lowering path for
  both AI-driven and manual (Property Inspector) recipe authoring; the two paths
  must not diverge.
- Recipe-supplied strings (entity names, status messages, art-role names, HUD
  labels) must be sanitized through `sanitizedLiteral(...)` before interpolation
  into generated HypeTalk script. No recipe string should ever escape a string
  literal in generated code, regardless of what the AI or user provides.
- Generated scripts must pass the real Lexer + Parser validator gate before being
  stored in the document. An emitted script that fails to parse is replaced with
  a safe minimal fallback and a diagnostic is recorded; no invalid HypeTalk may
  reach the `SceneSpec` via the recipe path.
- `SpriteAreaSpec.recipe` is additive optional state. Its presence or absence
  must not require a document-version bump; decoders use `decodeIfPresent` so
  all existing `.hype` files continue to load with `recipe == nil`. `SceneSpec`
  remains the runtime source of truth; the recipe is an authoring and
  regeneration input only.
- Recipe authoring must honor user intent verbatim: entity names, scene size,
  and art-role bindings must be preserved through compilation without
  normalization or substitution. Genre presets are data starting points, not
  overrides; the user customizes the recipe, not patched scripts.
- `build_game` must fail closed on existing targets. If the requested sprite area
  already exists and was not started in the current recipe session, the tool must
  refuse rather than silently overwrite it with a default template.
- Consistent with the existing "intent outranks template defaults" and "fail
  closed" guardrails in the AI and SpriteKit tooling sections above.

## Runtime And Provider Guardrails

- Runtime behavior should be available through explicit provider abstractions so app-facing code can use real AppKit, audio, speech, AI, network, and file-system services while tests can use deterministic fakes.
- Browse-mode user actions should use the same runtime dispatch path as automated or scripted actions unless there is a documented reason to diverge.
- Network-backed or paid services must be optional, preference-gated, and safe to disable without breaking local stack creation or playback.
- Stack content should remain portable. External assets, generated media, context notes, and model-created content should be embedded or copied into the stack package when that is the expected user-facing behavior.

## Visual QA And Debugging Guardrails

- Agentic development on Hype must include visual ownership, not just source-level correctness. For user-facing UI, control rendering, target-runtime export, layout, interaction, animation, or authoring workflow changes, build, deploy, open, and visually inspect the running app before calling the work complete unless the user explicitly asks for design-only analysis.
- Use first-class local automation for visual debugging: `/Applications/Hype.app` for deployed macOS behavior, `cliclick` for pointer/keyboard interaction when reliable, `screencapture` and `view_image` for screenshot inspection, `xcrun simctl` for iPhone/iPad simulator launch and screenshots, and the Hype MCP/debug bridge for live stack/app introspection and mutation.
- Prefer repeatable visual QA commands over ad hoc inspection. `scripts/visual_qa.sh` is the default harness for build/deploy/open, focused target/runtime/control tests, MCP validation, and screenshot artifacts under ignored `.hype/visual-qa/`. Use `--live-ios` whenever iPhone/iPad deployed runtime behavior is relevant; live simulators are expected validation tools for target-runtime work, not optional last resorts. Shut down simulators after the pass unless the user explicitly wants them left running.
- Treat visual artifacts as evidence. When validating a fix, inspect screenshots or the live app for legibility, clipping, layout fit, animation state, hit targets, and interaction feedback. Passing tests do not prove the UI is visually correct.
- Keep visual QA non-destructive for user documents. Do not mutate ordinary user `.hype` stack files or commit screenshot artifacts unless explicitly requested. Stacks whose document names or filenames start with `test` are agent-owned QA fixtures and may be opened, mutated, saved, exported, and run in simulators as needed for debugging. Use generated temporary test stacks, ignored `.hype/` artifacts, simulator runtime packages, and MCP/debug tools for inspection and deterministic mutation.
- When `cliclick` click delivery into Simulator is unreliable, use drag-down/drag-up sequences, simulator screenshots, source-level adapter tests, and MCP/debug introspection to triangulate behavior instead of over-trusting a single pointer event.

## References

- `architecture.md`: source of truth for architecture as built.
- `docs/SQLiteStackStorageDesign.md`: SQLite package storage schema and diagnostics.
- `AGENTS.md`: agentic harness workflow, verification steps, test commands, deploy commands, and git hygiene.
- `HypeTalk-LLM-Context.md`: AI-facing HypeTalk guidance.
- `Sources/HypeCore/AI/HypeTalkGuide.swift`: in-app HypeTalk model guidance.
