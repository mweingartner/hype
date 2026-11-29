import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// "Gearworks Climb" — an original platform-climbing game.
///
/// Tinker climbs a clockwork tower of girders and ladders to reach the
/// spring key while a runaway Boilerbot at the top sends cogs rolling
/// down. Cogs roll along girders, drop to the girder below (reversing),
/// sometimes take a ladder, and burn up in the furnace at the bottom right.
/// Jump them for points or grab the wrench to smash them. Movement is
/// kinematic HypeTalk (gravity, jump arcs, fall damage, ladders), so it
/// is frame-rate independent and fully deterministic apart from the
/// cogs' ladder choices.
public enum GearworksClimbSample {
    public static let tileSize = 40
    public static let columns = 14
    public static let rows = 16

    /// Girders: (row, first column, last column). A girder in row r has
    /// its walking surface at y = r * 40.
    public static let girders: [(row: Int, from: Int, to: Int)] = [
        (14, 0, 13), (12, 1, 13), (10, 0, 12), (8, 1, 13), (6, 0, 12), (4, 1, 13), (2, 4, 9),
    ]

    /// Ladders: (column, top girder row, bottom girder row).
    public static let ladders: [(column: Int, top: Int, bottom: Int)] = [
        (12, 12, 14), (5, 12, 14), (2, 10, 12), (10, 8, 10), (7, 8, 10), (3, 6, 8), (11, 4, 6), (6, 2, 4),
    ]

    static let art: [ArcadeArtSpec] = [
        ArcadeArtSpec(name: "gc_tinker_walk_1", width: 26, height: 34,
                      prompt: "Small cheerful tinkerer kid in blue overalls, brass goggles and a red scarf, side view walking right, left foot forward, 2D platformer game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_tinker_walk_2", width: 26, height: 34,
                      prompt: "Same small tinkerer kid in blue overalls, brass goggles and red scarf, side view walking right, right foot forward, 2D platformer game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_tinker_jump", width: 26, height: 34,
                      prompt: "Same small tinkerer kid in blue overalls and brass goggles mid-jump facing right, knees tucked, arms up, 2D platformer game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_tinker_climb_1", width: 26, height: 34,
                      prompt: "Same small tinkerer kid in blue overalls seen from behind climbing a ladder, left hand up, 2D platformer game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_tinker_climb_2", width: 26, height: 34,
                      prompt: "Same small tinkerer kid in blue overalls seen from behind climbing a ladder, right hand up, 2D platformer game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_tinker_wrench", width: 26, height: 34,
                      prompt: "Same small tinkerer kid in blue overalls swinging a giant glowing wrench overhead, side view facing right, 2D platformer game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_bot_1", width: 48, height: 48,
                      prompt: "Grumpy steam-powered boiler robot with copper body, one glowing red eye and smoke puffs, arms down, 2D arcade game villain sprite, transparent background"),
        ArcadeArtSpec(name: "gc_bot_2", width: 48, height: 48,
                      prompt: "Same grumpy steam-powered boiler robot with copper body and one glowing red eye, arms raised throwing, 2D arcade game villain sprite, transparent background"),
        ArcadeArtSpec(name: "gc_cog", width: 26, height: 26,
                      prompt: "Heavy bronze gear cog with eight teeth and a dark hub, flat 2D game sprite, transparent background"),
        ArcadeArtSpec(name: "gc_key", width: 30, height: 30,
                      prompt: "Shiny golden wind-up key shaped like a spring, sparkling, 2D game goal item, transparent background"),
        ArcadeArtSpec(name: "gc_wrench", width: 28, height: 28,
                      prompt: "Large glowing silver wrench power-up, 2D game item icon, transparent background"),
        ArcadeArtSpec(name: "gc_furnace", width: 40, height: 40,
                      prompt: "Small iron furnace with glowing orange fire behind a grate, 2D platformer game prop, transparent background"),
        ArcadeArtSpec(name: "gc_level_tiles", width: 120, height: 40,
                      prompt: "Platformer tile sheet: girder, ladder, girder over ladder",
                      tilePrompts: [
                          "Single square 2D platformer tile: a red riveted steel girder beam filling only the TOP third of the image, the rest fully transparent, flat side-view game art",
                          "Single square 2D platformer tile: a vertical brass ladder segment with two rails and four rungs filling the image height, transparent background, flat side-view game art",
                          "Single square 2D platformer tile: a red riveted steel girder beam across the top third with a vertical brass ladder behind it running the full height, transparent background, flat side-view game art",
                      ]),
    ]

    /// Tile-map data: 0 girder, 1 ladder, 2 girder with ladder, -1 empty.
    static var tileData: [[Int]] {
        var data = Array(repeating: Array(repeating: -1, count: columns), count: rows)
        for girder in girders {
            for column in girder.from...girder.to { data[girder.row][column] = 0 }
        }
        for ladder in ladders {
            data[ladder.top][ladder.column] = data[ladder.top][ladder.column] == 0 ? 2 : 1
            if ladder.top + 1 < ladder.bottom {
                for row in (ladder.top + 1)..<ladder.bottom { data[row][ladder.column] = 1 }
            }
        }
        return data
    }

    static func nodes(repository: AssetRepository) -> [HypeNodeSpec] {
        [
            ArcadeSampleStacks.tileMapNode(
                "tower", sheet: "gc_level_tiles", repository: repository,
                tileData: tileData, tileSize: Double(tileSize), sheetColumns: 3
            ),
            ArcadeSampleStacks.spriteNode("furnace", asset: "gc_furnace", repository: repository,
                                          x: 540, y: 540, width: 40, height: 40, z: 3),
            ArcadeSampleStacks.spriteNode("boilerbot", asset: "gc_bot_1", repository: repository,
                                          x: 186, y: 56, width: 48, height: 48, z: 6),
            ArcadeSampleStacks.spriteNode("springKey", asset: "gc_key", repository: repository,
                                          x: 356, y: 62, width: 30, height: 30, z: 6),
            ArcadeSampleStacks.spriteNode("wrench", asset: "gc_wrench", repository: repository,
                                          x: 100, y: 382, width: 28, height: 28, z: 6),
            ArcadeSampleStacks.spriteNode("tinker", asset: "gc_tinker_walk_1", repository: repository,
                                          x: 80, y: 543, width: 26, height: 34, z: 10),
            ArcadeSampleStacks.labelNode("hud", text: "SCORE 0", x: 280, y: 616, size: 15, color: "#FFD27A"),
            ArcadeSampleStacks.labelNode("banner", text: "GEARWORKS CLIMB", x: 280, y: 268, size: 28, color: "#FFE9A8", z: 60),
            ArcadeSampleStacks.labelNode("subBanner", text: "Press Space to start", x: 280, y: 306, size: 15, color: "#FFFFFF", z: 60),
        ]
    }

    /// `function girderData` / `function ladderData`, generated from the
    /// same tables as the tile map so the level and its physics agree.
    static var levelFunctions: String {
        var lines = ["-- One line per girder: surface y, left x, right x.", "function girderData", "  put empty into g"]
        for girder in girders {
            lines.append("  put \"\(girder.row * tileSize),\(girder.from * tileSize),\((girder.to + 1) * tileSize)\" & return after g")
        }
        lines += ["  return g", "end girderData", "",
                  "-- One line per ladder: centre x, top surface y, bottom surface y.", "function ladderData", "  put empty into l"]
        for ladder in ladders {
            lines.append("  put \"\(ladder.column * tileSize + tileSize / 2),\(ladder.top * tileSize),\(ladder.bottom * tileSize)\" & return after l")
        }
        lines += ["  return l", "end ladderData"]
        return lines.joined(separator: "\n")
    }

    public static var script: String { header + "\n" + levelFunctions + "\n" + logic }

    static let header = #"""
-- GEARWORKS CLIMB (Hype arcade sample)
-- Kinematic platformer: positions are Hype top-left scene points,
-- y grows downward, so gravity ADDS to the vertical speed gVY. Tinker's
-- position (gPX, gPY) is the point between its feet. Speeds are px/s
-- and accelerations px/s^2, scaled by dt every frame.
"""#

    static let logic = #"""
on sceneDidLoad
  global gState, gBest, gGirders, gLadders
  if gBest is empty then put 0 into gBest
  put girderData() into gGirders
  put ladderData() into gLadders
  put "title" into gState
  resetActors
  showBanner "GEARWORKS CLIMB", "Press Space to start"
  updateHud
end sceneDidLoad

on keyDown k
  global gState, gJumpQueued
  if k is "space" or k is "return" or k is "enter" then
    if gState is "title" or gState is "over" then
      startGame
      exit keyDown
    end if
  end if
  -- Jumps are edge-triggered (one per press), unlike walking which
  -- polls the held keys every frame.
  if k is "space" or k is "x" then put true into gJumpQueued
  if k is "p" then
    if gState is "play" then
      put "paused" into gState
      showBanner "PAUSED", "Press P to continue"
    else if gState is "paused" then
      put "play" into gState
      showBanner "", ""
    end if
  end if
end keyDown

on startGame
  global gScore, gLives, gLevel
  put 0 into gScore
  put 3 into gLives
  put 1 into gLevel
  startLevel
end startGame

on startLevel
  global gState, gStateTime, gBonus, gBonusTick, gSpawnTime, gCogSpeed, gLevel
  removeAllCogs
  resetActors
  put 5000 into gBonus
  put 0 into gBonusTick
  put 1.2 into gSpawnTime
  put 115 + 12 * gLevel into gCogSpeed
  put "ready" into gState
  put 1.3 into gStateTime
  showBanner "LEVEL " & gLevel, "Climb to the spring key!"
  updateHud
end startLevel

on resetActors
  global gPX, gPY, gVY, gMove, gFacing, gAnim, gWrench, gJumpQueued, gFallFrom, gCogs, gCogSerial
  put 80 into gPX
  put 560 into gPY
  put 0 into gVY
  put "ground" into gMove
  put 1 into gFacing
  put 0 into gAnim
  put 0 into gWrench
  put false into gJumpQueued
  put 560 into gFallFrom
  put empty into gCogs
  if gCogSerial is empty then put 0 into gCogSerial
  set the hidden of sprite "wrench" to false
  set the rotation of sprite "tinker" to 0
  set the xScale of sprite "tinker" to 1
  set the image of sprite "tinker" to "gc_tinker_walk_1"
  placeTinker
end resetActors

on frameUpdate dt
  global gState, gStateTime
  put min(dt, 0.05) into dt
  if gState is "play" then
    updateTinker dt
    updateBoilerbot dt
    updateCogs dt
    updateTimers dt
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

-- ---------- level geometry ----------

-- The surface y of the girder under (x, y), allowing a 1 px slop, or -1.
function girderSurfaceAt x, y
  global gGirders
  repeat for each line g in gGirders
    if abs(item 1 of g - y) <= 1 and x >= item 2 of g and x <= item 3 of g then return item 1 of g
  end repeat
  return -1
end girderSurfaceAt

-- The first girder surface crossed when falling from y0 down to y1, or -1.
function landingSurface x, y0, y1
  global gGirders
  put -1 into best
  repeat for each line g in gGirders
    put item 1 of g into gy
    if gy > y0 and gy <= y1 and x >= item 2 of g and x <= item 3 of g then
      if best = -1 or gy < best then put gy into best
    end if
  end repeat
  return best
end landingSurface

-- The ladder line ("x,top,bottom") Tinker can use at (x, y), or empty.
-- y must be on the ladder's span; `wantUp` prefers ladders going up.
function ladderAt x, y, wantUp
  global gLadders
  repeat for each line l in gLadders
    if abs(item 1 of l - x) > 12 then next repeat
    if wantUp and y > item 2 of l and y <= item 3 of l then return l
    if not wantUp and y >= item 2 of l and y < item 3 of l then return l
  end repeat
  return empty
end ladderAt

-- ---------- Tinker ----------

on updateTinker dt
  global gPX, gPY, gVY, gMove, gFacing, gAnim, gWrench, gJumpQueued, gFallFrom, gClimbLadder
  put 0 into ax
  if keyIsDown("left") or keyIsDown("a") then subtract 1 from ax
  if keyIsDown("right") or keyIsDown("d") then add 1 to ax
  put 0 into ay
  if keyIsDown("up") or keyIsDown("w") then subtract 1 from ay
  if keyIsDown("down") or keyIsDown("s") then add 1 to ay

  if gMove is "climb" then
    put item 2 of gClimbLadder into topY
    put item 3 of gClimbLadder into bottomY
    if ay <> 0 then
      add ay * 95 * dt to gPY
      add dt to gAnim
    end if
    if gPY <= topY then
      put topY into gPY
      if ay < 0 or ax <> 0 then
        put "ground" into gMove
      end if
    else if gPY >= bottomY then
      put bottomY into gPY
      if ay > 0 or ax <> 0 then put "ground" into gMove
    end if
    if gMove is "climb" then
      if trunc(gAnim * 6) mod 2 = 0 then
        set the image of sprite "tinker" to "gc_tinker_climb_1"
      else
        set the image of sprite "tinker" to "gc_tinker_climb_2"
      end if
      placeTinker
      exit updateTinker
    end if
  end if

  -- Walking (also steers a little in the air).
  if ax <> 0 then
    put ax into gFacing
    add ax * 130 * dt to gPX
    put max(13, min(547, gPX)) into gPX
  end if

  if gMove is "ground" then
    -- Ladders: up at the bottom of one, down at the top of one.
    if gWrench <= 0 and ay <> 0 then
      put ladderAt(gPX, gPY, ay < 0) into lad
      if lad is not empty then
        put lad into gClimbLadder
        put item 1 of lad into gPX
        put "climb" into gMove
        placeTinker
        exit updateTinker
      end if
    end if
    if gJumpQueued then
      put -470 into gVY
      put "air" into gMove
      put gPY into gFallFrom
      play "boing" tempo 600 "e5s"
    else if girderSurfaceAt(gPX, gPY) = -1 then
      -- Walked off the end of a girder.
      put 0 into gVY
      put "air" into gMove
      put gPY into gFallFrom
    end if
  end if
  put false into gJumpQueued

  if gMove is "air" then
    put min(700, gVY + 1500 * dt) into gVY
    put gPY + gVY * dt into newY
    put -1 into landY
    if gVY > 0 then put landingSurface(gPX, gPY, newY) into landY
    if landY <> -1 then
      put landY into gPY
      put 0 into gVY
      put "ground" into gMove
      -- Falls of more than one girder level are fatal.
      if landY - gFallFrom > 100 then
        loseLife
        exit updateTinker
      end if
    else
      put newY into gPY
      if gVY < 0 then put min(gFallFrom, gPY) into gFallFrom
    end if
    if gPY > 700 then
      loseLife
      exit updateTinker
    end if
  end if

  -- Animation: wrench pose, jump pose, or a two-frame walk cycle.
  set the xScale of sprite "tinker" to gFacing
  if gWrench > 0 then
    set the image of sprite "tinker" to "gc_tinker_wrench"
  else if gMove is "air" then
    set the image of sprite "tinker" to "gc_tinker_jump"
  else if ax <> 0 then
    add dt to gAnim
    if trunc(gAnim * 8) mod 2 = 0 then
      set the image of sprite "tinker" to "gc_tinker_walk_1"
    else
      set the image of sprite "tinker" to "gc_tinker_walk_2"
    end if
  else
    set the image of sprite "tinker" to "gc_tinker_walk_1"
  end if
  placeTinker
  checkPickups
end updateTinker

on placeTinker
  global gPX, gPY
  set the loc of sprite "tinker" to gPX & "," & (gPY - 17)
end placeTinker

on checkPickups
  global gPX, gPY, gWrench, gState, gStateTime, gScore, gBonus, gLevel
  if intersect(sprite "tinker", sprite "springKey") then
    add gBonus to gScore
    put "cleared" into gState
    put 2.5 into gStateTime
    showBanner "LEVEL CLEAR!", "Bonus " & gBonus
    play "harpsichord" tempo 320 "c5e e5e g5e c6e e6q"
    updateHud
    exit checkPickups
  end if
  if the hidden of sprite "wrench" is false and intersect(sprite "tinker", sprite "wrench") then
    set the hidden of sprite "wrench" to true
    put 8 into gWrench
    play "flute" tempo 480 "g5s b5s d6s"
  end if
end checkPickups

-- ---------- Boilerbot and cogs ----------

on updateBoilerbot dt
  global gSpawnTime, gLevel, gThrowAnim
  subtract dt from gSpawnTime
  if gThrowAnim > 0 then
    subtract dt from gThrowAnim
    if gThrowAnim <= 0 then set the image of sprite "boilerbot" to "gc_bot_1"
  end if
  if gSpawnTime > 0 then exit updateBoilerbot
  spawnCog
  set the image of sprite "boilerbot" to "gc_bot_2"
  put 0.35 into gThrowAnim
  -- Throws get faster each level, with some randomness.
  put max(0.9, (150 + random(130)) / 100 - gLevel * 0.15) into gSpawnTime
end updateBoilerbot

-- A cog is one line of gCogs: name,x,y,vx,vy,mode,jumped,lastLadderX
-- mode is roll, fall or ladder. y is the cog's bottom (where it rests).
on spawnCog
  global gCogs, gCogSerial, gCogSpeed
  add 1 to gCogSerial
  put "cog_" & gCogSerial into nm
  create sprite nm with asset "gc_cog"
  set the size of sprite nm to "26,26"
  set the zPosition of sprite nm to 8
  set the loc of sprite nm to "214,67"
  put nm & ",214,80," & gCogSpeed & ",0,roll,0,-1" & return after gCogs
end spawnCog

on updateCogs dt
  global gCogs, gPX, gPY, gMove, gWrench, gScore
  put empty into kept
  repeat for each line cg in gCogs
    if cg is empty then next repeat
    put item 1 of cg into nm
    put item 2 of cg into cx
    put item 3 of cg into cy
    put item 4 of cg into vx
    put item 5 of cg into vy
    put item 6 of cg into md
    put item 7 of cg into jumped
    put item 8 of cg into lastLadder
    put false into gone
    if md is "roll" then
      add vx * dt to cx
      if girderSurfaceAt(cx, cy) = -1 then
        put "fall" into md
        put 0 into vy
      else
        -- Sometimes a cog takes a ladder it rolls over.
        put cogLadderBelow(cx, cy) into lad
        if lad is not empty and item 1 of lad is not lastLadder then
          put item 1 of lad into lastLadder
          if random(100) <= 30 then
            put "ladder" into md
            put item 1 of lad into cx
            put item 3 of lad into vy
          end if
        end if
      end if
      if cy >= 560 and (cx < 15 or cx > 530) then
        put true into gone
      end if
    else if md is "fall" then
      add 1500 * dt to vy
      put cy + vy * dt into ny
      put landingSurface(cx, cy, ny) into landY
      if landY <> -1 then
        put landY into cy
        put "roll" into md
        put -vx into vx
        put -1 into lastLadder
      else
        put ny into cy
      end if
      if cy > 700 then
        put true into gone
      end if
    else if md is "ladder" then
      add 110 * dt to cy
      if cy >= vy then
        put vy into cy
        put "roll" into md
        if random(2) = 1 then put -vx into vx
      end if
    end if
    if gone then
      remove sprite nm
      next repeat
    end if
    set the loc of sprite nm to cx & "," & (cy - 13)
    if md is "roll" then set the rotation of sprite nm to (the rotation of sprite nm) + vx * dt * 4.4
    -- Hit Tinker?
    if intersect(sprite nm, sprite "tinker") and abs(cx - gPX) < 18 and abs((cy - 13) - (gPY - 17)) < 26 then
      if gWrench > 0 then
        add 300 to gScore
        remove sprite nm
        play "boing" tempo 600 "c4s g3s"
        updateHud
        next repeat
      end if
      loseLife
      exit updateCogs
    end if
    -- Jumped over it?
    if jumped is 0 and gMove is "air" and abs(cx - gPX) < 14 and cy - gPY > 0 and cy - gPY < 60 then
      put 1 into jumped
      add 100 to gScore
      play "flute" tempo 600 "c6s"
      updateHud
    end if
    put nm & "," & cx & "," & cy & "," & vx & "," & vy & "," & md & "," & jumped & "," & lastLadder & return after kept
  end repeat
  put kept into gCogs
end updateCogs

-- A ladder whose top is the girder the cog rolls on, under the cog.
function cogLadderBelow x, y
  global gLadders
  repeat for each line l in gLadders
    if abs(item 2 of l - y) <= 1 and abs(item 1 of l - x) < 3 then return l
  end repeat
  return empty
end cogLadderBelow

on removeAllCogs
  global gCogs
  repeat for each line cg in gCogs
    if cg is not empty then remove sprite (item 1 of cg)
  end repeat
  put empty into gCogs
end removeAllCogs

-- ---------- timers, death, levels ----------

on updateTimers dt
  global gWrench, gBonus, gBonusTick
  if gWrench > 0 then
    subtract dt from gWrench
    if gWrench <= 0 then put 0 into gWrench
  end if
  add dt to gBonusTick
  if gBonusTick >= 1.2 then
    put 0 into gBonusTick
    subtract 100 from gBonus
    updateHud
    if gBonus <= 0 then loseLife
  end if
end updateTimers

on loseLife
  global gState, gStateTime
  put "dying" into gState
  put 1.5 into gStateTime
  play "harpsichord" tempo 220 "e4e c4e a3e e3q"
end loseLife

on animateDeath dt
  global gState, gStateTime, gLives, gScore, gBest
  subtract dt from gStateTime
  set the rotation of sprite "tinker" to (1.5 - gStateTime) * 360
  if gStateTime > 0 then exit animateDeath
  subtract 1 from gLives
  if gLives > 0 then
    startLevel
  else
    removeAllCogs
    put "over" into gState
    if gScore > gBest then put gScore into gBest
    showBanner "GAME OVER", "Score " & gScore & " - Space to play again"
  end if
  updateHud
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
  global gScore, gLives, gLevel, gBonus, gBest
  put "SCORE " & gScore & "  LIVES " & max(0, gLives) & "  LEVEL " & max(1, gLevel) & "  BONUS " & max(0, gBonus) & "  BEST " & max(gBest, gScore) into hudText
  set the text of label "hud" to hudText
end updateHud
"""#

    #if canImport(AppKit)
    static func drawFallback(_ name: String, in rect: CGRect) {
        let w = rect.width, h = rect.height
        switch name {
        case let tinker where tinker.hasPrefix("gc_tinker"):
            // body
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.25, y: h * 0.18, width: w * 0.5, height: h * 0.42), "#3D6FD8", radius: 4)
            // head + goggles
            ArcadeSampleStacks.fillOval(CGRect(x: w * 0.22, y: h * 0.56, width: w * 0.56, height: h * 0.36), "#F2C49B")
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.2, y: h * 0.7, width: w * 0.6, height: h * 0.08), "#B8860B", radius: 2)
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.2, y: h * 0.52, width: w * 0.6, height: h * 0.07), "#D83A3A", radius: 2)
            // legs
            let stride: CGFloat = tinker.hasSuffix("_2") ? 0.12 : (tinker.hasSuffix("_1") ? -0.12 : 0)
            ArcadeSampleStacks.fillRect(CGRect(x: w * (0.28 + stride), y: 0, width: w * 0.16, height: h * 0.2), "#2A2A2A", radius: 2)
            ArcadeSampleStacks.fillRect(CGRect(x: w * (0.56 - stride), y: 0, width: w * 0.16, height: h * 0.2), "#2A2A2A", radius: 2)
            if tinker == "gc_tinker_wrench" {
                ArcadeSampleStacks.fillRect(CGRect(x: w * 0.7, y: h * 0.45, width: w * 0.12, height: h * 0.5), "#D9DEE8", radius: 2)
            }
        case "gc_bot_1", "gc_bot_2":
            ArcadeSampleStacks.fillRect(rect.insetBy(dx: w * 0.18, dy: h * 0.1), "#B8733A", radius: 8)
            ArcadeSampleStacks.fillOval(CGRect(x: w * 0.4, y: h * 0.55, width: w * 0.2, height: w * 0.2), "#FF3B30")
            let armY = name == "gc_bot_2" ? h * 0.7 : h * 0.3
            ArcadeSampleStacks.fillRect(CGRect(x: 0, y: armY, width: w * 0.2, height: h * 0.1), "#8C5A2B", radius: 3)
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.8, y: armY, width: w * 0.2, height: h * 0.1), "#8C5A2B", radius: 3)
        case "gc_cog":
            ArcadeSampleStacks.color("#C08A3E").setFill()
            let center = CGPoint(x: rect.midX, y: rect.midY)
            for tooth in 0..<8 {
                let angle = CGFloat(tooth) * .pi / 4
                let path = NSBezierPath(roundedRect: CGRect(x: -2.5, y: w * 0.28, width: 5, height: w * 0.2), xRadius: 1, yRadius: 1)
                var transform = AffineTransform(translationByX: center.x, byY: center.y)
                transform.rotate(byRadians: angle)
                path.transform(using: transform)
                path.fill()
            }
            ArcadeSampleStacks.fillOval(rect.insetBy(dx: w * 0.16, dy: h * 0.16), "#C08A3E")
            ArcadeSampleStacks.fillOval(rect.insetBy(dx: w * 0.38, dy: h * 0.38), "#3A2A1A")
        case "gc_key":
            ArcadeSampleStacks.glow(rect, "#FFE066")
            ArcadeSampleStacks.fillOval(CGRect(x: w * 0.12, y: h * 0.3, width: w * 0.4, height: h * 0.4), "#FFC93C")
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.45, y: h * 0.44, width: w * 0.45, height: h * 0.12), "#FFC93C", radius: 2)
        case "gc_wrench":
            ArcadeSampleStacks.glow(rect, "#B8F0FF")
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.42, y: h * 0.1, width: w * 0.16, height: h * 0.65), "#D9DEE8", radius: 3)
            ArcadeSampleStacks.fillOval(CGRect(x: w * 0.25, y: h * 0.6, width: w * 0.5, height: h * 0.35), "#D9DEE8")
        case "gc_furnace":
            ArcadeSampleStacks.fillRect(rect.insetBy(dx: 2, dy: 2), "#3B3B44", radius: 4)
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.2, y: h * 0.15, width: w * 0.6, height: h * 0.45), "#FF7A1A", radius: 3)
        case "gc_level_tiles":
            let tile: CGFloat = 40
            for index in [0, 2] {
                let x = CGFloat(index) * tile
                if index == 2 { drawLadder(at: x) }
                ArcadeSampleStacks.fillRect(CGRect(x: x, y: tile - 14, width: tile, height: 14), "#C2412D")
                ArcadeSampleStacks.color("#7A2418").setFill()
                for rivet in 0..<3 {
                    NSBezierPath(ovalIn: CGRect(x: x + 6 + CGFloat(rivet) * 12, y: tile - 9, width: 4, height: 4)).fill()
                }
            }
            drawLadder(at: tile)
        default:
            ArcadeSampleStacks.fillOval(rect, "#FFFFFF")
        }
    }

    private static func drawLadder(at x: CGFloat) {
        ArcadeSampleStacks.fillRect(CGRect(x: x + 9, y: 0, width: 4, height: 40), "#D4A94A")
        ArcadeSampleStacks.fillRect(CGRect(x: x + 27, y: 0, width: 4, height: 40), "#D4A94A")
        for rung in 0..<4 {
            ArcadeSampleStacks.fillRect(CGRect(x: x + 9, y: CGFloat(rung) * 10 + 4, width: 22, height: 3), "#D4A94A")
        }
    }
    #endif
}
