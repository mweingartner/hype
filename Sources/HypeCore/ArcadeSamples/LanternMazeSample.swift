import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// "Lantern Maze" — an original maze-chase game.
///
/// The Wisp eats glowseeds in a 19×15 maze while four Shades hunt it, each
/// with its own targeting rule (direct chase, ambush ahead, wander near,
/// shy). Lanterns frighten the Shades so the Wisp can eat them. Grid
/// movement with buffered turns, tunnels, scatter/chase phases, lives,
/// levels with rising speed, and a high score — all in HypeTalk.
public enum LanternMazeSample {
    public static let tileSize = 32
    public static let columns = 19
    public static let rows = 15

    /// `#` wall, `.` glowseed, `o` lantern, `-` pen door, `G` pen,
    /// `P` Wisp start, space = empty floor (the side tunnels).
    public static let maze: [String] = [
        "###################",
        "#........#........#",
        "#o##.###.#.###.##o#",
        "#.................#",
        "#.##.#.#####.#.##.#",
        "#....#...#...#....#",
        "####.###.#.###.####",
        "####.#.......#.####",
        "####.#.##-##.#.####",
        "    .#.#GGG#.#.    ",
        "####.#.#####.#.####",
        "#........#........#",
        "#o##.###.#.###.##o#",
        "#........P........#",
        "###################",
    ]

    static let art: [ArcadeArtSpec] = [
        ArcadeArtSpec(name: "lm_wisp_1", width: 28, height: 28,
                      prompt: "Cute glowing teal will-o'-the-wisp flame spirit with two big friendly eyes looking right, teardrop flame body with its tail streaming to the left, 2D arcade game sprite, crisp clean outline, transparent background"),
        ArcadeArtSpec(name: "lm_wisp_2", width: 28, height: 28,
                      prompt: "Same cute glowing teal will-o'-the-wisp flame spirit looking right, flame tail flickering upward in a second animation frame, 2D arcade game sprite, crisp clean outline, transparent background"),
        ArcadeArtSpec(name: "lm_shade_1", width: 28, height: 28,
                      prompt: "Spooky crimson hooded shadow creature with glowing white eyes and a ragged hem, 2D arcade game enemy sprite, transparent background"),
        ArcadeArtSpec(name: "lm_shade_2", width: 28, height: 28,
                      prompt: "Spooky violet hooded shadow creature with glowing white eyes and a ragged hem, 2D arcade game enemy sprite, transparent background"),
        ArcadeArtSpec(name: "lm_shade_3", width: 28, height: 28,
                      prompt: "Spooky moss-green hooded shadow creature with glowing white eyes and a ragged hem, 2D arcade game enemy sprite, transparent background"),
        ArcadeArtSpec(name: "lm_shade_4", width: 28, height: 28,
                      prompt: "Spooky amber hooded shadow creature with glowing white eyes and a ragged hem, 2D arcade game enemy sprite, transparent background"),
        ArcadeArtSpec(name: "lm_shade_scared", width: 28, height: 28,
                      prompt: "Frightened pale blue hooded shadow creature, wobbly worried mouth, small eyes, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "lm_shade_flash", width: 28, height: 28,
                      prompt: "Frightened white hooded shadow creature, wobbly worried mouth, small red eyes, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "lm_shade_eyes", width: 28, height: 28,
                      prompt: "Just a pair of floating glowing yellow eyes in a wisp of smoke, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "lm_seed", width: 8, height: 8,
                      prompt: "Tiny glowing golden seed of light, 2D arcade game pickup, transparent background"),
        ArcadeArtSpec(name: "lm_lantern", width: 22, height: 22,
                      prompt: "Small brass paper lantern glowing warm orange, 2D arcade game power-up icon, transparent background"),
        ArcadeArtSpec(name: "lm_maze_tiles", width: 64, height: 32,
                      prompt: "Maze tile sheet: wall block and gate bar",
                      tilePrompts: [
                          "Single square top-down game tile filling the whole image: deep indigo mossy stone block with softly glowing cyan rune edges, seamless flat arcade style, no border margin",
                          "Single square top-down game tile: a thin glowing pink magic gate bar running horizontally across the middle on a fully transparent background, arcade style",
                      ]),
    ]

    /// Tile-map data: 0 = wall, 1 = pen door, -1 = empty.
    static var tileData: [[Int]] {
        maze.map { row in
            row.map { ch -> Int in
                switch ch {
                case "#": return 0
                case "-": return 1
                default: return -1
                }
            }
        }
    }

    static func nodes(repository: AssetRepository) -> [HypeNodeSpec] {
        let t = Double(tileSize)
        var nodes: [HypeNodeSpec] = [
            ArcadeSampleStacks.tileMapNode(
                "maze", sheet: "lm_maze_tiles", repository: repository,
                tileData: tileData, tileSize: t, sheetColumns: 2
            ),
            ArcadeSampleStacks.spriteNode("wisp", asset: "lm_wisp_1", repository: repository,
                                          x: 9 * t + t / 2, y: 13 * t + t / 2, width: 28, height: 28, z: 10),
        ]
        let penColumns = [8, 9, 10, 9]
        for index in 1...4 {
            let column = Double(penColumns[index - 1])
            let row: Double = index == 4 ? 7 : 9
            nodes.append(ArcadeSampleStacks.spriteNode(
                "shade\(index)", asset: "lm_shade_\(index)", repository: repository,
                x: column * t + t / 2, y: row * t + t / 2, width: 28, height: 28, z: 9
            ))
        }
        nodes.append(ArcadeSampleStacks.labelNode("hud", text: "SCORE 0", x: 304, y: 506, size: 16, color: "#9FF6FF"))
        nodes.append(ArcadeSampleStacks.labelNode("banner", text: "LANTERN MAZE", x: 304, y: 228, size: 30, color: "#FFE27A", z: 60))
        nodes.append(ArcadeSampleStacks.labelNode("subBanner", text: "Press Space to start", x: 304, y: 300, size: 16, color: "#FFFFFF", z: 60))
        return nodes
    }

    /// `function mazeTemplate` returning the maze rows, generated from
    /// `maze` so the script and the tile map can never disagree.
    static var mazeFunction: String {
        var lines = ["function mazeTemplate", "  put empty into m"]
        for row in maze {
            lines.append("  put \"\(row)\" & return after m")
        }
        lines.append("  return m")
        lines.append("end mazeTemplate")
        return lines.joined(separator: "\n")
    }

    public static var script: String { header + "\n" + mazeFunction + "\n" + logic }

    static let header = #"""
-- LANTERN MAZE (Hype arcade sample)
-- Grid-based maze chase. Tiles are 32 px; the maze is 19 x 15.
-- Coordinates are Hype top-left scene points; speeds are px/second
-- and every frame scales them by dt, so play speed does not depend on
-- the frame rate. Game state lives in globals (prefix g).
"""#

    static let logic = #"""
on sceneDidLoad
  global gState, gBest
  if gBest is empty then put 0 into gBest
  put "title" into gState
  resetMaze
  buildSeeds
  placeActors
  showBanner "LANTERN MAZE", "Press Space to start"
  updateHud
end sceneDidLoad

on keyDown k
  global gState, gWant
  if k is "space" or k is "return" or k is "enter" then
    if gState is "title" or gState is "over" then startGame
    exit keyDown
  end if
  if k is "p" then
    if gState is "play" then
      put "paused" into gState
      showBanner "PAUSED", "Press P to continue"
    else if gState is "paused" then
      put "play" into gState
      showBanner "", ""
    end if
    exit keyDown
  end if
  -- Buffer taps so a turn pressed early is taken at the next junction.
  put inputDirection(k) into d
  if d is not "none" then put d into gWant
end keyDown

function inputDirection k
  if k is "left" or k is "a" then return "left"
  if k is "right" or k is "d" then return "right"
  if k is "up" or k is "w" then return "up"
  if k is "down" or k is "s" then return "down"
  return "none"
end inputDirection

on startGame
  global gState, gScore, gLives, gLevel
  put 0 into gScore
  put 3 into gLives
  put 1 into gLevel
  startLevel
end startGame

on startLevel
  global gLevel, gWispSpeed, gShadeSpeed
  put 118 + 8 * gLevel into gWispSpeed
  put 104 + 9 * gLevel into gShadeSpeed
  resetMaze
  buildSeeds
  startRound
end startLevel

-- Put everyone back at the start and show READY for a moment.
on startRound
  global gState, gStateTime, gPhase, gPhaseTime, gScaredTime, gEatChain
  placeActors
  put "scatter" into gPhase
  put 5 into gPhaseTime
  put 0 into gScaredTime
  put 200 into gEatChain
  put "ready" into gState
  put 1.4 into gStateTime
  showBanner "READY!", ""
  updateHud
end startRound

on resetMaze
  global gMaze
  put mazeTemplate() into gMaze
end resetMaze

on placeActors
  global gPX, gPY, gDir, gWant, gAnimTime, gSX, gSY, gSDir, gSMode, gSRelease, gLevel
  put 9 * 32 + 16 into gPX
  put 13 * 32 + 16 into gPY
  put "none" into gDir
  put "left" into gWant
  put 0 into gAnimTime
  set the loc of sprite "wisp" to gPX & "," & gPY
  set the rotation of sprite "wisp" to 0
  set the xScale of sprite "wisp" to 1
  set the yScale of sprite "wisp" to 1
  set the image of sprite "wisp" to "lm_wisp_1"
  -- Shade 4 starts outside the pen; the others leave it one by one.
  put "272,304,336,304" into gSX
  put "304,304,304,240" into gSY
  put "up,up,up,left" into gSDir
  put "pen,pen,pen,hunt" into gSMode
  put max(0.5, 1.5 - gLevel * 0.2) into r1
  put r1 & "," & (r1 * 3) & "," & (r1 * 6) & ",0" into gSRelease
  repeat with i = 1 to 4
    set the loc of sprite ("shade" & i) to (item i of gSX) & "," & (item i of gSY)
    set the image of sprite ("shade" & i) to "lm_shade_" & i
    set the hidden of sprite ("shade" & i) to false
  end repeat
end placeActors

on buildSeeds
  global gMaze, gSeedsLeft
  put 0 into gSeedsLeft
  repeat with r = 0 to 14
    put line (r + 1) of gMaze into row
    repeat with c = 0 to 18
      put char (c + 1) of row into ch
      if ch is "." or ch is "o" then
        put "seed_" & c & "_" & r into nm
        if ch is "o" then
          create sprite nm with asset "lm_lantern"
          set the size of sprite nm to "22,22"
        else
          create sprite nm with asset "lm_seed"
          set the size of sprite nm to "8,8"
        end if
        set the loc of sprite nm to (c * 32 + 16) & "," & (r * 32 + 16)
        set the zPosition of sprite nm to 2
        add 1 to gSeedsLeft
      end if
    end repeat
  end repeat
end buildSeeds

on frameUpdate dt
  global gState, gStateTime
  put min(dt, 0.05) into dt
  if gState is "play" then
    updateWisp dt
    updatePhase dt
    repeat with i = 1 to 4
      updateShade i, dt
    end repeat
    checkCollisions
  else if gState is "ready" then
    subtract dt from gStateTime
    if gStateTime <= 0 then
      put "play" into gState
      showBanner "", ""
    end if
  else if gState is "dying" then
    animateDeath dt
  else if gState is "cleared" then
    subtract dt from gStateTime
    if gStateTime <= 0 then nextLevel
  end if
end frameUpdate

-- ---------- grid helpers ----------

function dirDX d
  if d is "left" then return -1
  if d is "right" then return 1
  return 0
end dirDX

function dirDY d
  if d is "up" then return -1
  if d is "down" then return 1
  return 0
end dirDY

function reverseOf d
  if d is "left" then return "right"
  if d is "right" then return "left"
  if d is "up" then return "down"
  if d is "down" then return "up"
  return "none"
end reverseOf

function tileAt c, r
  global gMaze
  if r < 0 or r > 14 then return "#"
  if c < 0 then add 19 to c
  if c > 18 then subtract 19 from c
  return char (c + 1) of line (r + 1) of gMaze
end tileAt

function isOpen c, r, allowDoor
  put tileAt(c, r) into ch
  if ch is "#" then return false
  if ch is "-" and allowDoor is not true then return false
  return true
end isOpen

-- ---------- the Wisp ----------

on updateWisp dt
  global gPX, gPY, gDir, gWant, gWispSpeed, gAnimTime
  -- Held keys steer continuously; taps were buffered by keyDown.
  if keyIsDown("left") or keyIsDown("a") then put "left" into gWant
  if keyIsDown("right") or keyIsDown("d") then put "right" into gWant
  if keyIsDown("up") or keyIsDown("w") then put "up" into gWant
  if keyIsDown("down") or keyIsDown("s") then put "down" into gWant
  put trunc(gPX / 32) into c
  put trunc(gPY / 32) into r
  -- Reversing is always allowed, even between tiles.
  if gWant is reverseOf(gDir) then put gWant into gDir
  if atCentre(gPX, gPY) then
    eatAt c, r
    if isOpen(c + dirDX(gWant), r + dirDY(gWant), false) then
      put gWant into gDir
    else if not isOpen(c + dirDX(gDir), r + dirDY(gDir), false) then
      put "none" into gDir
    end if
  end if
  if gDir is "none" then exit updateWisp
  put stepToward(gPX, gPY, gDir, gWispSpeed * dt) into p
  put item 1 of p into gPX
  put item 2 of p into gPY
  set the loc of sprite "wisp" to gPX & "," & gPY
  -- Face the direction of travel and flicker between two frames.
  if gDir is "left" then
    set the xScale of sprite "wisp" to -1
    set the rotation of sprite "wisp" to 0
  else
    set the xScale of sprite "wisp" to 1
    if gDir is "right" then set the rotation of sprite "wisp" to 0
    if gDir is "up" then set the rotation of sprite "wisp" to -90
    if gDir is "down" then set the rotation of sprite "wisp" to 90
  end if
  add dt to gAnimTime
  if gAnimTime > 0.24 then put 0 into gAnimTime
  if gAnimTime < 0.12 then
    set the image of sprite "wisp" to "lm_wisp_1"
  else
    set the image of sprite "wisp" to "lm_wisp_2"
  end if
end updateWisp

function atCentre px, py
  put trunc(px / 32) * 32 + 16 into cx
  put trunc(py / 32) * 32 + 16 into cy
  return abs(px - cx) < 0.01 and abs(py - cy) < 0.01
end atCentre

-- Advance a point along d by stepPx, stopping exactly on the tile
-- centre ahead so that turn decisions always happen on centres.
-- Wraps through the side tunnels. Returns "x,y".
function stepToward px, py, d, stepPx
  put trunc(px / 32) * 32 + 16 into cx
  put trunc(py / 32) * 32 + 16 into cy
  put dirDX(d) into dx
  put dirDY(d) into dy
  put (cx - px) * dx + (cy - py) * dy into ahead
  if ahead > 0 and ahead <= stepPx then
    put cx into px
    put cy into py
  else
    add dx * stepPx to px
    add dy * stepPx to py
  end if
  if px < 0 then add 608 to px
  if px >= 608 then subtract 608 from px
  return px & "," & py
end stepToward

on eatAt c, r
  global gMaze, gScore, gSeedsLeft, gScaredTime, gSMode, gSDir, gEatChain, gLevel, gState, gStateTime
  put tileAt(c, r) into ch
  if ch is not "." and ch is not "o" then exit eatAt
  put " " into char (c + 1) of line (r + 1) of gMaze
  remove sprite ("seed_" & c & "_" & r)
  subtract 1 from gSeedsLeft
  if ch is "." then
    add 10 to gScore
  else
    add 50 to gScore
    -- A lantern turns the hunters into prey.
    put max(2, 7 - gLevel) into gScaredTime
    put 200 into gEatChain
    repeat with i = 1 to 4
      if item i of gSMode is "hunt" then
        put "scared" into item i of gSMode
        put reverseOf(item i of gSDir) into item i of gSDir
        set the image of sprite ("shade" & i) to "lm_shade_scared"
      end if
    end repeat
    play "flute" tempo 480 "c5s e5s g5s c6s"
  end if
  updateHud
  if gSeedsLeft <= 0 then
    put "cleared" into gState
    put 2.2 into gStateTime
    showBanner "MAZE CLEAR!", "Level " & (gLevel + 1) & " next"
    play "harpsichord" tempo 360 "c5e e5e g5e c6q"
  end if
end eatAt

-- ---------- the Shades ----------

-- Scatter (head for their corners) and chase phases alternate; the
-- clock pauses while the Shades are frightened.
on updatePhase dt
  global gPhase, gPhaseTime, gScaredTime, gSMode, gSDir
  if gScaredTime > 0 then
    subtract dt from gScaredTime
    put gScaredTime < 1.6 and (trunc(gScaredTime * 5) mod 2 = 0) into flashing
    repeat with i = 1 to 4
      if item i of gSMode is "scared" then
        if gScaredTime <= 0 then
          put "hunt" into item i of gSMode
          set the image of sprite ("shade" & i) to "lm_shade_" & i
        else if flashing then
          set the image of sprite ("shade" & i) to "lm_shade_flash"
        else
          set the image of sprite ("shade" & i) to "lm_shade_scared"
        end if
      end if
    end repeat
    exit updatePhase
  end if
  subtract dt from gPhaseTime
  if gPhaseTime > 0 then exit updatePhase
  if gPhase is "scatter" then
    put "chase" into gPhase
    put 18 into gPhaseTime
  else
    put "scatter" into gPhase
    put 5 into gPhaseTime
  end if
  -- Changing phase makes hunting Shades turn around: a visible tell.
  repeat with i = 1 to 4
    if item i of gSMode is "hunt" then put reverseOf(item i of gSDir) into item i of gSDir
  end repeat
end updatePhase

on updateShade i, dt
  global gSX, gSY, gSDir, gSMode, gSRelease, gShadeSpeed
  put item i of gSX into px
  put item i of gSY into py
  put item i of gSDir into d
  put item i of gSMode into md
  if md is "pen" then
    -- Bob inside the pen until this Shade's release time.
    subtract dt from item i of gSRelease
    if item i of gSRelease <= 0 then put "leave" into item i of gSMode
    exit updateShade
  end if
  put trunc(px / 32) into c
  put trunc(py / 32) into r
  if atCentre(px, py) then
    if md is "leave" and c = 9 and r = 7 then
      put "hunt" into md
      put "left" into d
    else if md is "eaten" and c = 9 and r = 9 then
      -- Back home: re-form and head out again.
      put "leave" into md
      put "up" into d
      set the image of sprite ("shade" & i) to "lm_shade_" & i
    end if
    if md is "scared" then
      put randomDir(c, r, d) into d
    else
      put shadeTarget(i, c, r, md) into tgt
      put bestDir(c, r, d, item 1 of tgt, item 2 of tgt, md is "leave" or md is "eaten") into d
    end if
  end if
  put gShadeSpeed into spd
  if md is "scared" then put spd * 0.55 into spd
  if md is "eaten" then put spd * 2 into spd
  if md is "leave" then put spd * 0.7 into spd
  if r = 9 and (c < 4 or c > 14) then put spd * 0.5 into spd
  put stepToward(px, py, d, spd * dt) into p
  put item 1 of p into item i of gSX
  put item 2 of p into item i of gSY
  put d into item i of gSDir
  put md into item i of gSMode
  set the loc of sprite ("shade" & i) to p
end updateShade

-- Each Shade has its own idea of where the Wisp will be.
function shadeTarget i, c, r, md
  global gPX, gPY, gDir, gPhase
  if md is "leave" then return "9,7"
  if md is "eaten" then
    if r <= 7 then return "9,8"
    return "9,9"
  end if
  put trunc(gPX / 32) into pc
  put trunc(gPY / 32) into pr
  if gPhase is "scatter" then
    if i = 1 then return "17,0"
    if i = 2 then return "1,0"
    if i = 3 then return "17,14"
    return "1,14"
  end if
  -- 1 Grim: straight for the Wisp.
  if i = 1 then return pc & "," & pr
  -- 2 Murk: ambushes three tiles ahead of the Wisp.
  if i = 2 then return (pc + 3 * dirDX(gDir)) & "," & (pr + 3 * dirDY(gDir))
  -- 3 Drift: prowls a random spot near the Wisp, re-rolled per junction.
  if i = 3 then return (pc + random(9) - 5) & "," & (pr + random(9) - 5)
  -- 4 Shy: chases from afar, backs off to its corner when close.
  if abs(pc - c) + abs(pr - r) > 6 then return pc & "," & pr
  return "1,14"
end shadeTarget

-- Pick the open direction (never a U-turn unless it is a dead end)
-- whose next tile is closest to the target tile.
function bestDir c, r, d, tc, tr, allowDoor
  put "none" into best
  put 999999 into bestScore
  repeat for each item cand in "up,left,down,right"
    if cand is reverseOf(d) then next repeat
    put c + dirDX(cand) into nc
    put r + dirDY(cand) into nr
    if not isOpen(nc, nr, allowDoor) then next repeat
    put (nc - tc) * (nc - tc) + (nr - tr) * (nr - tr) into score
    if score < bestScore then
      put score into bestScore
      put cand into best
    end if
  end repeat
  if best is "none" then return reverseOf(d)
  return best
end bestDir

function randomDir c, r, d
  put empty into choices
  repeat for each item cand in "up,left,down,right"
    if cand is reverseOf(d) then next repeat
    if isOpen(c + dirDX(cand), r + dirDY(cand), false) then put cand & "," after choices
  end repeat
  if choices is empty then return reverseOf(d)
  return item random(the number of items in choices) of choices
end randomDir

-- ---------- collisions, death and levels ----------

on checkCollisions
  global gPX, gPY, gSX, gSY, gSMode, gSDir, gScore, gEatChain
  repeat with i = 1 to 4
    put item i of gSMode into md
    if md is "pen" or md is "eaten" then next repeat
    put item i of gSX - gPX into dx
    put item i of gSY - gPY into dy
    if dx * dx + dy * dy < 20 * 20 then
      if md is "scared" then
        add gEatChain to gScore
        put gEatChain * 2 into gEatChain
        put "eaten" into item i of gSMode
        set the image of sprite ("shade" & i) to "lm_shade_eyes"
        play "boing" tempo 600 "g5s c6s"
        updateHud
      else
        loseLife
        exit checkCollisions
      end if
    end if
  end repeat
end checkCollisions

on loseLife
  global gState, gStateTime
  put "dying" into gState
  put 1.6 into gStateTime
  play "harpsichord" tempo 240 "g4e e4e c4e g3q"
end loseLife

on animateDeath dt
  global gState, gStateTime, gLives, gBest, gScore
  subtract dt from gStateTime
  put max(0, gStateTime / 1.6) into k
  set the rotation of sprite "wisp" to (1 - k) * 720
  set the xScale of sprite "wisp" to k
  set the yScale of sprite "wisp" to k
  if gStateTime > 0 then exit animateDeath
  subtract 1 from gLives
  updateHud
  if gLives > 0 then
    startRound
  else
    put "over" into gState
    if gScore > gBest then put gScore into gBest
    showBanner "GAME OVER", "Score " & gScore & " - Space to play again"
    updateHud
  end if
end animateDeath

on nextLevel
  global gLevel
  add 1 to gLevel
  startLevel
end nextLevel

on showBanner title, subtitle
  set the text of label "banner" to title
  set the text of label "subBanner" to subtitle
end showBanner

on updateHud
  global gScore, gLives, gLevel, gBest
  put "SCORE " & gScore & "   LIVES " & max(0, gLives) & "   LEVEL " & max(1, gLevel) & "   BEST " & max(gBest, gScore) into hudText
  set the text of label "hud" to hudText
end updateHud
"""#
    #if canImport(AppKit)
    static func drawFallback(_ name: String, in rect: CGRect) {
        let s = rect.width
        switch name {
        case "lm_wisp_1", "lm_wisp_2":
            // A teal teardrop flame looking right, tail streaming left.
            ArcadeSampleStacks.glow(rect, "#5CF2E6")
            let flame = NSBezierPath()
            let tailY = name == "lm_wisp_1" ? s * 0.5 : s * 0.72
            flame.move(to: CGPoint(x: s * 0.02, y: tailY))
            flame.curve(to: CGPoint(x: s * 0.6, y: s * 0.9), controlPoint1: CGPoint(x: s * 0.25, y: tailY + s * 0.12), controlPoint2: CGPoint(x: s * 0.35, y: s * 0.92))
            flame.appendArc(withCenter: CGPoint(x: s * 0.6, y: s * 0.5), radius: s * 0.38, startAngle: 90, endAngle: -90, clockwise: true)
            flame.curve(to: CGPoint(x: s * 0.02, y: tailY), controlPoint1: CGPoint(x: s * 0.35, y: s * 0.08), controlPoint2: CGPoint(x: s * 0.25, y: tailY - s * 0.12))
            flame.close()
            ArcadeSampleStacks.color("#7FFFF0").setFill()
            flame.fill()
            ArcadeSampleStacks.fillOval(CGRect(x: s * 0.5, y: s * 0.46, width: s * 0.13, height: s * 0.2), "#0B2A3A")
            ArcadeSampleStacks.fillOval(CGRect(x: s * 0.7, y: s * 0.46, width: s * 0.13, height: s * 0.2), "#0B2A3A")
            ArcadeSampleStacks.fillOval(CGRect(x: s * 0.53, y: s * 0.58, width: s * 0.05, height: s * 0.06), "#FFFFFF")
            ArcadeSampleStacks.fillOval(CGRect(x: s * 0.73, y: s * 0.58, width: s * 0.05, height: s * 0.06), "#FFFFFF")
        case let shade where shade.hasPrefix("lm_shade_"):
            // A hooded cloak (pointed hood, flared robe) with glowing eyes.
            let palette = ["lm_shade_1": "#C8323A", "lm_shade_2": "#9A5BE0", "lm_shade_3": "#4FA84A",
                           "lm_shade_4": "#E08A1E", "lm_shade_scared": "#4D7CFF", "lm_shade_flash": "#F4F4FF"]
            if shade != "lm_shade_eyes" {
                let cloak = NSBezierPath()
                cloak.move(to: CGPoint(x: s * 0.5, y: s * 0.98))
                cloak.curve(to: CGPoint(x: s * 0.06, y: s * 0.04), controlPoint1: CGPoint(x: s * 0.16, y: s * 0.8), controlPoint2: CGPoint(x: s * 0.2, y: s * 0.3))
                cloak.line(to: CGPoint(x: s * 0.94, y: s * 0.04))
                cloak.curve(to: CGPoint(x: s * 0.5, y: s * 0.98), controlPoint1: CGPoint(x: s * 0.8, y: s * 0.3), controlPoint2: CGPoint(x: s * 0.84, y: s * 0.8))
                cloak.close()
                ArcadeSampleStacks.color(palette[shade] ?? "#FFFFFF").setFill()
                cloak.fill()
                // dark face opening under the hood
                ArcadeSampleStacks.fillOval(CGRect(x: s * 0.27, y: s * 0.4, width: s * 0.46, height: s * 0.34), "#120A1C")
            }
            let eyeColor = shade == "lm_shade_scared" || shade == "lm_shade_flash" ? "#FFD0D0" : "#F9F871"
            ArcadeSampleStacks.glow(CGRect(x: s * 0.28, y: s * 0.46, width: s * 0.22, height: s * 0.22), eyeColor)
            ArcadeSampleStacks.glow(CGRect(x: s * 0.5, y: s * 0.46, width: s * 0.22, height: s * 0.22), eyeColor)
            ArcadeSampleStacks.fillOval(CGRect(x: s * 0.34, y: s * 0.52, width: s * 0.1, height: s * 0.1), eyeColor)
            ArcadeSampleStacks.fillOval(CGRect(x: s * 0.56, y: s * 0.52, width: s * 0.1, height: s * 0.1), eyeColor)
        case "lm_seed":
            ArcadeSampleStacks.glow(rect, "#FFE27A")
            ArcadeSampleStacks.fillOval(rect.insetBy(dx: 2, dy: 2), "#FFF3B0")
        case "lm_lantern":
            ArcadeSampleStacks.glow(rect, "#FF9F43")
            ArcadeSampleStacks.fillRect(rect.insetBy(dx: 5, dy: 4), "#FFB347", radius: 4)
            ArcadeSampleStacks.fillRect(CGRect(x: rect.midX - 4, y: rect.maxY - 5, width: 8, height: 3), "#8C5A1E")
            ArcadeSampleStacks.fillRect(CGRect(x: rect.midX - 4, y: rect.minY + 2, width: 8, height: 3), "#8C5A1E")
        case "lm_maze_tiles":
            let wall = CGRect(x: 0, y: 0, width: 32, height: 32)
            ArcadeSampleStacks.fillRect(wall.insetBy(dx: 1, dy: 1), "#1A1F4A", radius: 6)
            ArcadeSampleStacks.color("#38D7FF").setStroke()
            let edge = NSBezierPath(roundedRect: wall.insetBy(dx: 3, dy: 3), xRadius: 5, yRadius: 5)
            edge.lineWidth = 2
            edge.stroke()
            ArcadeSampleStacks.fillRect(CGRect(x: 32, y: 13, width: 32, height: 6), "#FF7AC8", radius: 3)
        default:
            ArcadeSampleStacks.fillOval(rect, "#FFFFFF")
        }
    }
    #endif
}
