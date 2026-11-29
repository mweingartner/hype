---
type: reference
title: HypeTalk LLM Context
description: HypeTalk language reference distilled for LLM context — syntax, commands, control flow, chunks, and Hype extensions.
updated: 2026-11-28
---

# HypeTalk Language Reference — LLM Context Prompt

> **Status (2026-07-18): Actively maintained — property vocabulary is registry-driven.**
> The canonical in-app system-prompt copy is `Sources/HypeCore/AI/HypeTalkGuide.swift`
> (`llmContext` static property), whose part-property reference is reconciled against
> `PartPropertyRegistry` (`Sources/HypeCore/Models/PartPropertyRegistry.swift`), the
> single source of truth for HypeTalk + AI-tool property dispatch
> (`control-property-consistency`). This file's **Part properties** list below is a
> hand-reconciled STRICT SUBSET of the guide's property vocabulary — every name here
> must also appear there, and `HypeTalkGuideTests` enforces that mechanically. Keep
> both documents in sync per `AGENTS.md`: changes to language semantics, new
> built-ins, or property additions must update both files together.

You are writing scripts in HypeTalk, a modern HyperCard-inspired scripting language for the Hype app. HypeTalk is case-insensitive and English-like. Scripts attach to objects (buttons, fields, cards, backgrounds, stacks, sprite areas, scenes, and sprite nodes) and fire on events. Messages pass up the chain: scene node → parent group(s) → scene → sprite area part → card → background → stack → Hype.

## Handlers & Control Flow

```
on mouseUp
  -- comment
  if x > 10 then
    put "big" into field "out"
  else
    put "small" into field "out"
  end if
  pass mouseUp  -- pass to next in chain
end mouseUp

on idle
  -- fires repeatedly in browse mode
end idle

repeat 5 times
  beep
end repeat

repeat with i = 1 to 10
  put i into line i of field "list"
end repeat

repeat while x < 100
  add 1 to x
end repeat
exit repeat    -- break
next repeat    -- continue
```

## Writing scripts that run (verified by the conformance corpus)

- `on name a, b … end name` answers a message; call it as a statement: `name 1, 2`.
  `function name a, b … return v … end name` computes a value; call it with parentheses
  even when there are no arguments: `put name(1, 2) into r`, `if ready() then …`.
- `return v` in an `on` handler sets `the result`; in a `function` it is the call's value.
- Assignment is `put 5 into x` — never `x = 5`. No `++`, `+=`, braces, or semicolons.
- Close every block: `end if`, `end repeat`, `end <handlerName>`. Single-line
  `if c then stmt [else stmt]` needs no `end if`.
- The container after `of` is a single value: `word 1 of (a & b)` needs parentheses.
- `send "msg a,b" to me` passes parameters `a` and `b`.
- `sort lines of v numeric descending by item 2 of each`.
- `repeat for each item x in list … end repeat` iterates chunks.

## Events

`on mouseUp`, `on mouseDown`, `on mouseEnter`, `on mouseLeave`, `on mouseWithin`, `on openCard`, `on closeCard`, `on openField`, `on closeField`, `on enterKey`, `on idle`, `on keyDown`, `on keyUp`, `on listen`, `on chartChange`, `on sceneDidLoad`, `on openScene`, `on closeScene`, `on frameUpdate`, `on beginContact`, `on endContact`, `on actionFinished`

Sliders dispatch `valueChanged` during live changes and `mouseUp` once when the user releases the slider after a click or drag. Use `valueChanged` for immediate feedback and `mouseUp` for commit-style work.

Interactive spider/radar charts dispatch `chartChange` when a dragged data point changes. Param 1 is the series/dataset name, `it` is the data point name, and `chartValue` is the new value. Spider charts use series colors and per-point `min` / `value` / `max`; they do not have X/Y labels or chart-level min/max. `spider_decimal_places` controls drag and label precision; `0` or an omitted value means integer values. Use `pass chartChange` to continue up the part/card/background/stack chain.

## Variables & Data

```
put "hello" into myVar        -- assign
put 42 into x
global sharedVar              -- declare global
add 5 to x                    -- arithmetic mutators
subtract 1 from x
multiply x by 2
divide x by 3
put "a" & "b" into result     -- concatenation ("ab")
put "a" && "b" into result    -- spaced concat ("a b")
```

## Object References

```
button "name"     -- or btn "name", button 1
field "name"      -- or fld "name", field 1
card "name"       -- or card 1
background "name" -- or bg "name"
spritearea "name" -- or spritearea 1
sprite "name"     -- scene node (any type)
label "name"      -- scene label node
shape "name"      -- scene shape node
```

## Properties (get/set)

```
put the name of button "OK" into n
set the loc of button "OK" to "100,200"
put the text of field "input" into t
set the visible of field "info" to false
```

Prefer canonical property syntax: `set the <property> of <object> to <value>` and
`the <property> of <object>`. The parser also tolerates the transparent word
`property` in forms like `set property span of map "mapper" to 0.005`, but do
not generate that form unless preserving a user's existing script.

**Part properties:** name, id, left, top, width, height, right, bottom, loc (x,y), rect (l,t,r,b), visible, enabled, hilite, style, textFont, textSize, textAlign, textStyle, fontColor (aliases textColor / color), textContent (aliases text / contents), fillColor, strokeColor, strokeWidth, cornerRadius, script, showName, autoHilite, lockText, url, helpText (aliases tooltip / help)

**Breaking changes (`control-property-consistency`, 2026-07):** `size` is now the geometry pair on BOTH get and set — SET parses "width,height" and writes width/height instead of textSize; a non-pair SET errors (`size expects "width,height" — use textSize to set the text size.`). `set the <property> of <object> to <value>` on an unrecognized property NAME, or a property that doesn't apply to the object's part type, is now a runtime error (with a "did you mean" hint) — never a silent variable write. `get`/`put the <property> of` stays lenient: it only errors on those same declared wrong-type cases; a fully unrecognized property NAME still reads back `""`. `textContent` (+ `text`/`contents`), `htmlContent`, and `searchText` all mask to `"(masked)"` when read from a secure-styled field, across every alias, on both HypeTalk and the AI tool surface. See `Sources/HypeCore/AI/HypeTalkGuide.swift` for the complete registry-conformant property reference, including type-scoped names (calendar/pdf/map/video/music/gauge/progressView/etc.).

**Global properties:** the date, the time, the long time, the English time, the ticks, the seconds, the mouseLoc (x,y), the mouseH, the mouseV, the version, the userLevel

`userLevel` is saved on the stack and follows HyperCard's 1-5 authoring tiers: 1 browsing, 2 typing, 3 painting, 4 authoring, 5 scripting. Use `set the userLevel to 5`, `set the userLevel to "authoring"`, or stack-scoped forms like `set the userLevel of stack to 3`. This gates Hype's authoring UI and scripting surfaces; it is not a security boundary.

## Chunk Expressions

```
put word 2 of "hello world" into w       -- "world"
put item 1 of "a,b,c" into firstItem     -- "a"
put char 3 of "hello" into c             -- "l"
put line 2 of field "list" into secondLine
put items 2 to -1 of "a,b,c,d" into rest  -- "b,c,d" (negative positions count from the end)
put item i + 1 of list into nextItem      -- positions may be expressions
delete word 2 of sentence                 -- removes the word and its separating space
put the number of words in x into count
put the length of "hello" into len        -- 5
```

## Functions

`keyIsDown(key)` (held key in a browse-mode sprite scene: "left", "space", "a"…), `intersect(obj1, obj2)` (bounding boxes overlap; sprites by reference or name, parts by rect), `length(x)`, `offset(needle, haystack)`, `random(max)`, `abs(x)`, `round(x)` (exact .5 rounds to even), `trunc(x)`, `sqrt(x)`, `sin(x)`, `cos(x)`, `tan(x)`, `atan(x)`, `exp(x)`, `ln(x)`, `log2(x)`, `min(a,b,...)`, `max(a,b,...)`, `average(a,b,...)` (any argument may be a comma list), `annuity(r,n)`, `compound(r,n)`, `charToNum(c)`, `numToChar(n)`, `value(expr)`

## Operators

`+`, `-`, `*`, `/`, `^` (power), `mod`, `div` (integer), `=`, `<>` (not equal), `<`, `>`, `<=`, `>=`, `and`, `or`, `not`, `is`, `is not`, `is in`, `is not in`, `is a number`, `is a point`, `contains`, `is within`, `there is a button "x"`

## Navigation

```
go next           go previous       go first         go last
go card "name"    go card 3         go back
show all cards    create card       create card with background "name"
```

## Dialogs

```
answer "Are you sure?"    -- alert, result in "it"
ask "What is your name?"  -- input, result in "it"
```

`it` persists within a handler until a result-producing command changes it.
Ordinary `put ... into/after/before field`, button, property, or scoped
container writes do not clobber `it`; explicit `put ... into it` does.

## Files

File commands require the stack file-access gate and use relative names inside
the per-stack sandbox.

```
read from file "data.txt"
read from file "data.txt" at 4 for 20
read from file "data.txt" until return
write "hello" to file "out.txt"
write "hello" to file "out.txt" at end
```

## Speech

```
say "this is a test of the speech support in Hype!"
set activateListener to true
set activateListener to false
answer the activateListener

on listen spokenText
  put spokenText into field "lastSpeech"
  pass listen
end listen
```

`say` uses OpenAI text-to-speech when OpenAI speech output is enabled in Hype preferences; otherwise it falls back to macOS text-to-speech. `activateListener` defaults to false. When true, Hype listens asynchronously and dispatches finalized spoken input as `param 1` to the current card, then background, then stack. Use `pass listen` to continue routing.

## Async Rules

HypeTalk is sync by default. Use explicit async forms when you want suspension or callbacks.

### Blocking / legacy forms
```
ask ai "Summarize this card"
put ollama("Write a short title") into field "out"
put the aiModels into field "out"
```

### Suspending forms
```
wait 2
wait until the sound is "done"
put await ollama("Summarize this card") into field "out"
put await ollamaModels() into field "out"
put request "http://localhost:8080/health" into reqId
```

`ollama(...)`, `ollamaModels()`, `the aiModels`, and `ask ai` use Hype's selected AI text provider while authoring on macOS. In deployed runtime mode on non-macOS targets, `ask ai` is target-aware: iPhone and iPad prefer Apple Foundation Models, and tvOS returns an unavailable status until Apple provides supported built-in model access there. Use `the aiAvailable`, `the aiProvider`, `the aiStatus`, and `the aiCapabilities` before relying on runtime AI. `reset ai session` is accepted and resets/acknowledges the runtime AI session boundary.

### Callback forms
```
ask ai "Write a mission briefing" with message "aiFinished"
request "http://localhost:8080/score" with message "requestFinished"
listen for http on port 8080 with message "networkRequest"
listen for tcp on port 9000 with message "socketEvent"
connect to host "127.0.0.1" on port 9000 with message "socketEvent"
```

Callback handlers receive an ID plus an event name:
- AI / HTTP request: `requestId, eventName`
- TCP: `connectionId, eventName`
- Common event names: `completed`, `error`, `request`, `connected`, `data`, `closed`, `stopped`

## AI

```
ask ai "Summarize the current scene"
ask ai "Write a tagline" with model "llama3.2"
ask ai "Write a quest hook" with message "aiFinished"

put await ollama("Summarize this card") into field "out"
put await ollama("llama3.2", "Write a quest hook") into field "out"
put await ollamaModels() into field "out"

put the aiModel into field "out"
put the aiModels into field "out"

on aiFinished requestId, eventName
  if eventName is "completed" then
    put the body of request requestId into field "out"
  end if
end aiFinished
```

## Commands

```
beep              beep 3
wait 120          -- ticks by default; 60 ticks = 1 second
wait 2 seconds
wait until the sound is "done"
wait while the sound is not "done"
hide button "x"   show button "x"
delete button "x"
lock screen       unlock screen
visual effect "dissolve"
send "mouseUp" to button "OK"
do "put 1+1 into x"
doMenu "Next Card"               -- invoke an enabled Hype menu item by title
doMenu "Revert"                  -- dispatches through the real app menu when present
set the pencilSize to 5
set the pencilColor to "#FF0000"
set dragSpeed to 100              -- classic global property; stored for compatibility
choose select tool
choose browse tool
drag from 100,100 to 300,300      -- bitmap drawing; quoted coordinates also work
```

## Networking

### HTTP client
```
put request "http://localhost:8080/health" into reqId
put the status of request reqId into s
put the body of request reqId into t
put the header "Content-Type" of request reqId into h

request "http://localhost:8080/submit" method "POST" headers "Content-Type: application/json" body "{\"score\":42}" with message "requestFinished"

on requestFinished requestId, eventName
  if eventName is "completed" then
    put the body of request requestId into field "out"
  else
    put the error of request requestId into field "out"
  end if
end requestFinished
```

### HTTP server
```
listen for http on port 8080 host "127.0.0.1" with message "networkRequest"

on networkRequest requestId, eventName
  if eventName is "request" then
    reply to request requestId with status 200 body "hello from Hype"
  end if
end networkRequest
```

### Raw TCP
```
listen for tcp on port 9000 host "127.0.0.1" with message "socketEvent"
connect to host "127.0.0.1" on port 9000 with message "socketEvent"
send "ping" to connection someConnectionId
close connection someConnectionId
stop listener someListenerId
```

Runtime object properties:
- `request <id>`: `status`, `state`, `method`, `url`, `body`, `error`, `statusCode`, `header "Name"`
- `listener <id>`: `status`, `state`, `host`, `port`, `transport`, `callbackMessage`
- `connection <id>`: `status`, `state`, `host`, `remoteAddress`, `port`, `remotePort`, `lastData`, `body`, `error`

## Turtle graphics

Classic Logo turtle; one turtle, `the turtle`, per open stack session. Case-insensitive; numeric args coerce via toNumber (garbage -> 0); colors accept `#RRGGBB`/`#RRGGBBAA` or a classic name (red, blue, ...).
```
forward n / fd n              back n / bk n
right deg / rt deg            left deg / lt deg
setHeading deg / setH deg     setPos x, y / setXY x, y
home
penUp / pu                    penDown / pd
setPenColor c                 setPenWidth w / setPenSize w
setFillColor c
beginFill                     endFill
circle r                      arc deg, r
dot                           dot d
clean                         clearScreen / cs
reset turtle
```
Coordinates are card coordinates (top-left origin, y-down) -- same as `the loc`/`drag`. Heading is degrees, 0 = up, clockwise positive, normalized [0, 360). Defaults: pen down, penColor "#000000", penWidth 2, fillColor "#000000", home = card center, heading 0. Turtle state also reads/writes via `the <prop> of the turtle`: `position` (alias loc, location), `xcor`/`ycor` (read-only), `heading`, `penDown`, `penColor`, `penWidth`, `fillColor`, `filling` (read-only).

Every flush emits an ordinary shape part -- `.freeform` for strokes/fills, `.oval` for dots -- named `turtle path N` / `turtle fill N` / `turtle dot N` (N = smallest free integer per prefix per card); these are real parts `get_card_parts` sees and HypeTalk can select/move/script.

```
on mouseUp
  setPenColor "blue"
  repeat 4 times
    forward 100
    right 90
  end repeat
end mouseUp
```

The AI tool `draw_with_turtle` accepts the same vocabulary (plus `repeat` loops) as a standalone program string and executes through the identical engine — see `draw_with_turtle` in the tool catalog.

## SpriteKit (Sprite Scenes)

### Creating Scenes & Nodes
```
create spritearea "game" at rect 20,20,760,560
create scene "main" in spritearea "game" with size 760,560
create sprite "player" in scene "main" with asset "ship"
create sprite "ball" in scene "main"
create shape "wall" in scene "main" with type rectangle
remove sprite "enemy"
pause scene "main"
resume scene "main"
open scene "level2" with transition "fade" duration 1.0
```

### Node Properties (get/set — works for sprite, label, shape, emitter, camera)
```
set the loc of sprite "player" to "200,300"
set the left of shape "wall" to 0
set the top of shape "wall" to 0
set the size of sprite "player" to "48,48"
set the width of sprite "player" to 64
set the rotation of sprite "player" to 45
set the alpha of sprite "player" to 0.5
set the xScale of sprite "player" to 2.0
set the hidden of sprite "enemy" to true
set the zPosition of sprite "player" to 10
set the image of sprite "player" to "hero_walk_2"   -- texture swap (alias texture); unknown asset = error
set the physics of sprite "rock" to "circle"        -- none | rect | circle | texture | edge
put the loc of sprite "player" into pos
put item 1 of pos into xPos
put item 2 of pos into yPos
```

### Label Properties
```
set the text of label "score" to "Score: 100"
set the font of label "score" to "Helvetica"
set the fontSize of label "score" to 24
set the fontColor of label "score" to "#FF0000"
```

### Shape Properties
```
set the fillColor of shape "wall" to "#333333"
set the strokeColor of shape "wall" to "#FFFFFF"
set the lineWidth of shape "wall" to 2
set the cornerRadius of shape "box" to 8
```

### Physics
```
set the velocity of sprite "ball" to "100,-50"
set the angularVelocity of sprite "wheel" to 3.14
set the density of sprite "ball" to 2.0
set the friction of sprite "ball" to 0.5
set the restitution of sprite "ball" to 0.8
set the damping of sprite "ball" to 0.1
set the dynamic of sprite "wall" to false
set the affectedByGravity of sprite "ball" to true
apply force "10,20" to sprite "ball"
apply impulse "5,0" to sprite "ball"
create joint "rope" type pin from sprite "a" to sprite "b"
create physicsfield "wind" type linearGravity strength 5 direction 1,0
constrain sprite "enemy" distance 50 to 200 from sprite "player"
```

### Arcade Games
One scene script owns the game; split it into handlers and functions in that
script and call them. `create sprite "x"` again replaces the node named x.
```
on sceneDidLoad     -- reset globals, build the level, show a title label
on keyDown k        -- one-shot actions: start, jump, fire, pause
on mouseDown        -- clicks; the mouseLoc is the scene point
on frameUpdate dt
  global gState
  put min(dt, 0.05) into dt         -- cap, then scale speeds (px/s) by dt
  if gState is "play" then
    updatePlayer dt                 -- polls keyIsDown("left") every frame
    updateEnemies dt
  end if
end frameUpdate
```
- State machine in a global: title → ready → play → dying/cleared → over.
- Prefer scripted kinematics (own x/y/vy globals + `set the loc`) for players
  and enemies; SpriteKit velocity is +y up while positions are +y down.
- Spawned objects: serial-numbered names, one line per object
  (`name,x,y,vx,vy`) in a global list rebuilt each frame, `remove sprite` when done.
- Overlap with `intersect(sprite "a", sprite "b")`; animate with `set the image`.
- `the keysDown` lists held keys; `the milliseconds` is a ms clock.
- Gotchas: an `else` after a one-line `if … then stmt` binds to that `if` —
  use block ifs. Reserved words (by, last, next, item, line, key, …) are not
  variable names.
- Verify with the `simulate_sprite_scene` tool before claiming a game works.
  Art: `generate_sprite_asset` (transparent) or `render_3d_model_to_sprite`.
  References: the Lantern Maze, Gearworks Climb and Skyshield sample stacks.

### Camera
```
create camera "cam"
set the loc of camera "cam" to "400,300"
set the zoom of camera "cam" to 2.0
set the target of camera "cam" to "player"
```

### Tile Maps
```
create tilemap "map" columns 20 rows 15 tilesize 32 with tileset "terrain"
set tile 5,3 of tilemap "map" to 2
put the columns of tilemap "map" into cols
```

### Target Platforms

Stacks have selected deployment targets: macOS, iPhone, iPad, and tvOS. New
stacks default to macOS but ask the user to confirm/select targets. The object
palette is filtered to controls that work across every selected target, and
deployed apps are runtime-only. When creating content, prefer controls that are
compatible with the stack's selected targets; do not assume macOS-only controls
are available for iPhone, iPad, or tvOS stacks.

Target layout is controlled by the stack `layoutPolicy` property: `fixed`,
`scaleToFit`, or `stretchToFill`. Use `list_target_profiles`,
`get_part_target_availability`, `preview_layout_profile`, and
`plan_stack_deployment` before making target-sensitive layout or deployment
changes. Treat `plan_stack_deployment` `deployable=false` output as a blocker:
replace or remove unsupported parts before asking Hype to export a runtime
package.

Runtime AI settings are stack properties: `runtimeAIProviderPolicy`
(`automatic`, `appleFoundationModels`, `disabled`), `runtimeAIToolsAllowed`,
`runtimeAIAllowedTools`, and `runtimeAIPersistTranscript`. Keep deployed-runtime
AI tools narrow; side-effect tools require explicit allowlisting.

### HypeTalk Skill Tools

Do not carry large HyperTalk references in the prompt. For nontrivial script
creation or repair, use `list_hypetalk_skills`, `get_hypetalk_skill_guide`,
`plan_hypetalk_script`, `inspect_message_path`, `suggest_handler_location`,
`get_hypetalk_pattern`, and `review_hypetalk_script`. Then run `check_script`
before storing the script. These tools provide source-attributed, Hype-specific
guidance for message hierarchy, handler placement, reusable custom handlers,
`me`/`target`/`it`, layout scripting, SpriteKit scene scripts, debugging, and
readability without bloating the always-on prompt.

### Target-Aware Layout Tools

For card/background layouts, use tools rather than hand-calculating many
coordinates. Call `list_target_profiles`, `get_hig_layout_guide`,
`apply_hig_layout`, `pin_part_to_safe_area`, `add_part_layout_constraint`,
`list_part_layout_constraints`, `preview_layout_profile`, and
`validate_hig_layout`. These tools use Hype's selected target platforms,
safe-area profiles, explicit `LayoutConstraint` model, and Apple HIG-informed
minimum hit-size/spacing/text-size checks. Validate all selected targets before
claiming a layout is complete. Use full-bleed only for intentional game/media
regions such as SpriteKit scenes, video, image, map, webpage, or Scene3D parts.

### Emitter Properties
```
set the birthRate of emitter "fire" to 200
set the particleLifetime of emitter "fire" to 1.5
set the particleSpeed of emitter "fire" to 150
set the particleColor of emitter "fire" to "#FF4400"
set the particleScale of emitter "fire" to 0.5
set the emissionAngle of emitter "fire" to 90
```

### Audio/Video
```
set the volume of audio "music" to 0.5
set the loop of audio "music" to true
set the autoplay of video "intro" to true
```

### Music (AudioKit-backed)
Music patterns are stored in the stack and projected to AudioKit at runtime.
Tempo is an integer BPM clamped to 1...320, default 120.
Piano Keyboard parts play clicked or dragged-over keys in Browse mode. Set or
read `the keys` / `the keyCount` of a pianoKeyboard to choose 49, 61, 76, or
88 rendered keys; invalid values normalize to the closest supported size. Step
Sequencer parts audition clicked or dragged-over grid steps. Music Player and
Music Mixer parts play their assigned pattern when clicked.
Use tools first for authoring: `create_music_pattern`, `create_music_player`,
`create_piano_keyboard`, `create_step_sequencer`, `create_music_mixer`,
`list_music_instruments`, `list_music_patterns`, `export_music_pattern`.

```hypertalk
create music pattern "Theme" with instrument "Harpsichord" tempo 120 notes "c4q e4q g4q c5h"
play pattern "Theme" loop
pause music
resume music
stop music
export pattern "Theme" to audio asset "Theme WAV"
put the musicState into field "status"
put the musicPatterns into field "songs"
put the musicInstruments into field "instruments"
```

### Apple Music (MusicKit references)
Apple Music is separate from AudioKit. AudioKit controls (`musicPlayer`,
`pianoKeyboard`, `stepSequencer`, `musicMixer`) play stack-contained Hype
patterns only. Use Apple Music search for catalog or library search criteria
(MusicKit is the underlying framework name, not a scripting or UI term — the
control is `appleMusicBrowser`). Hype stores Apple Music IDs and metadata
snapshots, not protected audio bytes. Use tools first: `get_apple_music_capabilities`,
`authorize_apple_music`, `search_apple_music`, `set_apple_music_selection`,
`play_apple_music`, `seek_apple_music`, `create_apple_music_browser`. Do not expand the base prompt
with Apple Music catalog/library context; query it through tools.

```hypertalk
authorize appleMusic
search appleMusic for "Miles Davis" type songs limit 10
play appleMusic song "123456789"
seek appleMusic to 42
pause appleMusic
resume appleMusic
stop appleMusic
set the musicSource of musicPlayer "Player" to "appleMusicCatalog:song:123456789"
set the musicPosition of appleMusicBrowser "Search" to 42
put the appleMusicAuthorization into field "status"
```

### Mouse Tracking in Scenes
```
on mouseWithin
  put the mouseLoc into pos
  set the loc of sprite "cursor" to pos
end mouseWithin
```

## Common Patterns

**Button navigation:**
```
on mouseUp
  go next
end mouseUp
```

**Idle logic (use for custom state, not physics simulation):**
```
on idle
  global pulse
  if pulse is empty then put 0 into pulse
  add 1 to pulse
  set the text of label "debug" to "tick " & pulse
end idle
```

Treat any request that touches a sprite area, scene, or sprite node as
SpriteKit scene authoring first, not as generic part scripting.

For physics toys (bouncing balls, stacking, ragdolls) prefer native physics
bodies, restitution, velocity, and actions. For arcade games (maze chases,
platformers, shooters) script the motion in `on frameUpdate dt` — it is
deterministic, frame-rate independent, and testable with
`simulate_sprite_scene`. Use `on idle` only for slow non-game state.

**Smooth keyboard movement (poll held keys every frame):**
```
on frameUpdate dt
  put the loc of sprite "player" into p
  if keyIsDown("left") or keyIsDown("a") then subtract 220 * dt from item 1 of p
  if keyIsDown("right") or keyIsDown("d") then add 220 * dt to item 1 of p
  set the loc of sprite "player" to p
end frameUpdate
```
`keyDown`/`keyUp` are for one-shot actions (jump, fire); they auto-repeat while held.

**Score tracking:**
```
on beginContact
  global score
  add 10 to score
  set the text of label "score" to "Score: " & score
  remove sprite "coin1"
end beginContact
```

**Mouse-following sprite:**
```
on mouseWithin
  set the loc of sprite "cursor" to the mouseLoc
  put the mouseH into mx
  put the mouseV into my
  set the text of label "coords" to mx & "," & my
end mouseWithin
```
