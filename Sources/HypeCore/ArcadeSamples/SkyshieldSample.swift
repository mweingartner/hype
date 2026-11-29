import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// "Skyshield" — an original missile-defense game.
///
/// Meteors streak down toward six domes and three interceptor batteries.
/// Click (or aim with the arrows and press Space) to fire the nearest
/// battery; interceptors burst into expanding blasts that destroy any
/// meteor inside them and set off chain reactions. Later waves are faster,
/// denser, and some meteors split. Ammo and surviving domes score a bonus
/// between waves. Everything — spawning, trails, blasts, scoring — is
/// HypeTalk creating, updating and removing sprite nodes.
public enum SkyshieldSample {
    public static let domeX: [Double] = [110, 170, 230, 410, 470, 530]
    public static let batteryX: [Double] = [40, 320, 600]

    static let art: [ArcadeArtSpec] = [
        ArcadeArtSpec(name: "ss_dome", width: 44, height: 26,
                      prompt: "Small glowing glass habitat dome with tiny lit windows on a metal base, side view, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "ss_dome_ruin", width: 44, height: 26,
                      prompt: "Shattered smoking glass habitat dome ruins on a metal base, side view, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "ss_battery", width: 44, height: 32,
                      prompt: "Compact interceptor missile battery turret pointing up, teal and white sci-fi armor, side view, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "ss_battery_ruin", width: 44, height: 32,
                      prompt: "Wrecked smoking interceptor turret, broken teal armor, side view, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "ss_meteor", width: 14, height: 14,
                      prompt: "Small fiery meteor rock glowing orange and red, 2D arcade game sprite, transparent background"),
        ArcadeArtSpec(name: "ss_interceptor", width: 8, height: 8,
                      prompt: "Tiny bright cyan energy bolt, 2D arcade game projectile sprite, transparent background"),
        ArcadeArtSpec(name: "ss_crosshair", width: 26, height: 26,
                      prompt: "Thin glowing green targeting crosshair reticle, 2D game UI sprite, transparent background"),
        ArcadeArtSpec(name: "ss_marker", width: 12, height: 12,
                      prompt: "Tiny white X target marker, 2D game UI sprite, transparent background"),
        ArcadeArtSpec(name: "ss_ground", width: 640, height: 48,
                      prompt: "Wide strip of dark alien rocky ground with purple and teal crystals, side view, 2D arcade game terrain, flat colors"),
        ArcadeArtSpec(name: "ss_sky", width: 640, height: 480,
                      prompt: "Night sky over an alien planet with a large ringed moon and stars, deep blue and violet, 2D arcade game background, no ground"),
    ]

    static func nodes(repository: AssetRepository) -> [HypeNodeSpec] {
        var nodes: [HypeNodeSpec] = [
            ArcadeSampleStacks.spriteNode("sky", asset: "ss_sky", repository: repository,
                                          x: 320, y: 240, width: 640, height: 480, z: -10),
            ArcadeSampleStacks.spriteNode("ground", asset: "ss_ground", repository: repository,
                                          x: 320, y: 456, width: 640, height: 48, z: 1),
        ]
        for (index, x) in domeX.enumerated() {
            nodes.append(ArcadeSampleStacks.spriteNode("dome\(index + 1)", asset: "ss_dome", repository: repository,
                                                       x: x, y: 427, width: 44, height: 26, z: 4))
        }
        for (index, x) in batteryX.enumerated() {
            nodes.append(ArcadeSampleStacks.spriteNode("battery\(index + 1)", asset: "ss_battery", repository: repository,
                                                       x: x, y: 424, width: 44, height: 32, z: 4))
            nodes.append(ArcadeSampleStacks.labelNode("ammo\(index + 1)", text: "10", x: x, y: 466, size: 12, color: "#9FFFE0", z: 20))
        }
        nodes.append(ArcadeSampleStacks.spriteNode("crosshair", asset: "ss_crosshair", repository: repository,
                                                   x: 320, y: 220, width: 26, height: 26, z: 30))
        nodes.append(ArcadeSampleStacks.labelNode("hud", text: "SCORE 0", x: 320, y: 18, size: 15, color: "#C9F7FF"))
        nodes.append(ArcadeSampleStacks.labelNode("banner", text: "SKYSHIELD", x: 320, y: 190, size: 32, color: "#FFE9A8", z: 60))
        nodes.append(ArcadeSampleStacks.labelNode("subBanner", text: "Click or press Space to start", x: 320, y: 232, size: 15, color: "#FFFFFF", z: 60))
        return nodes
    }

    public static let script = #"""
-- SKYSHIELD (Hype arcade sample)
-- Missile defense. Coordinates are Hype top-left scene points (y grows
-- downward). Every moving thing is a sprite or shape node created at
-- runtime and removed when done; its state is one line in a global list:
--   gMeteors  name,x,y,vx,vy,originX,originY,canSplit
--   gShots    name,x,y,vx,vy,targetX,targetY
--   gBlasts   name,x,y,age
-- Speeds are px/s scaled by dt, so the game runs the same at any frame rate.

on sceneDidLoad
  global gState, gBest
  if gBest is empty then put 0 into gBest
  put "title" into gState
  resetBoard
  showBanner "SKYSHIELD", "Click or press Space to start"
  updateHud
end sceneDidLoad

on startGame
  global gScore, gWave, gDomes, gNextDomeAt
  put 0 into gScore
  put 0 into gWave
  put "1,1,1,1,1,1" into gDomes
  put 10000 into gNextDomeAt
  resetBoard
  nextWave
end startGame

on resetBoard
  global gMeteors, gShots, gBlasts, gDomes, gSerial, gCrossX, gCrossY, gLastMouse
  clearAll
  if gDomes is empty then put "1,1,1,1,1,1" into gDomes
  if gSerial is empty then put 0 into gSerial
  repeat with i = 1 to 6
    if item i of gDomes = 1 then
      set the image of sprite ("dome" & i) to "ss_dome"
    else
      set the image of sprite ("dome" & i) to "ss_dome_ruin"
    end if
  end repeat
  put 320 into gCrossX
  put 220 into gCrossY
  put the mouseLoc into gLastMouse
end resetBoard

on nextWave
  global gState, gStateTime, gWave, gToSpawn, gSpawnTime, gAmmo, gBatteries
  add 1 to gWave
  put 6 + 2 * gWave into gToSpawn
  put 1 into gSpawnTime
  put "10,10,10" into gAmmo
  put "1,1,1" into gBatteries
  repeat with i = 1 to 3
    set the image of sprite ("battery" & i) to "ss_battery"
  end repeat
  updateAmmo
  put "ready" into gState
  put 1.6 into gStateTime
  showBanner "WAVE " & gWave, "Protect the domes!"
  updateHud
end nextWave

-- ---------- input ----------

on mouseDown
  global gState
  if gState is "title" or gState is "over" then
    startGame
    exit mouseDown
  end if
  if gState is "play" then fireAt item 1 of the mouseLoc, item 2 of the mouseLoc, 0
end mouseDown

on keyDown k
  global gState, gCrossX, gCrossY
  if gState is "title" or gState is "over" then
    if k is "space" or k is "return" or k is "enter" then startGame
    exit keyDown
  end if
  if gState is not "play" then exit keyDown
  if k is "space" then fireAt gCrossX, gCrossY, 0
  if k is "1" or k is "2" or k is "3" then fireAt gCrossX, gCrossY, k
end keyDown

-- Fire battery `which` (1-3), or the nearest battery that can fire (0).
on fireAt tx, ty, which
  global gAmmo, gBatteries, gShots, gSerial
  put min(ty, 395) into ty
  put 0 into chosen
  if which > 0 then
    if item which of gBatteries = 1 and item which of gAmmo > 0 then
      put which into chosen
    end if
  else
    put 99999 into bestDistance
    repeat with i = 1 to 3
      if item i of gBatteries = 1 and item i of gAmmo > 0 then
        put abs(batteryX(i) - tx) into dist
        if dist < bestDistance then
          put dist into bestDistance
          put i into chosen
        end if
      end if
    end repeat
  end if
  if chosen = 0 then
    play "boing" tempo 600 "c3s"
    exit fireAt
  end if
  subtract 1 from item chosen of gAmmo
  updateAmmo
  put batteryX(chosen) into sx
  put 408 into sy
  put sqrt((tx - sx) * (tx - sx) + (ty - sy) * (ty - sy)) into dist
  if dist < 1 then put 1 into dist
  put 430 into speedPx
  add 1 to gSerial
  put "shot_" & gSerial into nm
  create sprite nm with asset "ss_interceptor"
  set the size of sprite nm to "8,8"
  set the zPosition of sprite nm to 12
  set the loc of sprite nm to sx & "," & sy
  makeTrail "trail_" & nm, "#7FF7FF"
  create sprite ("mark_" & nm) with asset "ss_marker"
  set the size of sprite ("mark_" & nm) to "12,12"
  set the loc of sprite ("mark_" & nm) to tx & "," & ty
  put nm & "," & sx & "," & sy & "," & ((tx - sx) / dist * speedPx) & "," & ((ty - sy) / dist * speedPx) & "," & tx & "," & ty & return after gShots
  play "flute" tempo 600 "a5s"
end fireAt

function batteryX i
  return item i of "40,320,600"
end batteryX

function domeX i
  return item i of "110,170,230,410,470,530"
end domeX

-- ---------- frame loop ----------

on frameUpdate dt
  global gState, gStateTime
  put min(dt, 0.05) into dt
  updateCrosshair dt
  if gState is "play" then
    spawnMeteors dt
    updateShots dt
    updateMeteors dt
    updateBlasts dt
    checkWaveEnd
  else if gState is "ready" then
    subtract dt from gStateTime
    if gStateTime <= 0 then
      put "play" into gState
      showBanner "", ""
    end if
  else if gState is "waveEnd" or gState is "over" then
    -- Let the last blasts finish.
    updateBlasts dt
    if gState is "waveEnd" then
      subtract dt from gStateTime
      if gStateTime <= 0 then nextWave
    end if
  end if
end frameUpdate

-- The crosshair follows the mouse; arrow keys steer it too.
on updateCrosshair dt
  global gCrossX, gCrossY, gLastMouse
  put the mouseLoc into m
  if m is not gLastMouse and m is not "0,0" then
    put m into gLastMouse
    put item 1 of m into gCrossX
    put item 2 of m into gCrossY
  end if
  if keyIsDown("left") then subtract 320 * dt from gCrossX
  if keyIsDown("right") then add 320 * dt to gCrossX
  if keyIsDown("up") then subtract 320 * dt from gCrossY
  if keyIsDown("down") then add 320 * dt to gCrossY
  put max(8, min(632, gCrossX)) into gCrossX
  put max(30, min(395, gCrossY)) into gCrossY
  set the loc of sprite "crosshair" to gCrossX & "," & gCrossY
end updateCrosshair

on spawnMeteors dt
  global gToSpawn, gSpawnTime, gWave
  if gToSpawn <= 0 then exit spawnMeteors
  subtract dt from gSpawnTime
  if gSpawnTime > 0 then exit spawnMeteors
  put min(gToSpawn, random(min(4, 1 + trunc(gWave / 2)))) into burst
  repeat with i = 1 to burst
    launchMeteor random(600) + 20, 0, gWave >= 3
    subtract 1 from gToSpawn
  end repeat
  put max(0.5, (90 + random(110)) / 100 - gWave * 0.06) into gSpawnTime
end spawnMeteors

-- Launch a meteor from (fromX, fromY) at a random surviving target.
on launchMeteor fromX, fromY, canSplit
  global gMeteors, gSerial, gWave
  put pickTarget() into tx
  put 440 into ty
  put sqrt((tx - fromX) * (tx - fromX) + (ty - fromY) * (ty - fromY)) into dist
  if dist < 1 then put 1 into dist
  put (28 + 5 * gWave) * (80 + random(40)) / 100 into speedPx
  add 1 to gSerial
  put "meteor_" & gSerial into nm
  create sprite nm with asset "ss_meteor"
  set the size of sprite nm to "14,14"
  set the zPosition of sprite nm to 10
  set the loc of sprite nm to fromX & "," & fromY
  makeTrail "trail_" & nm, "#FF8A3D"
  if canSplit then
    put 1 into splitFlag
  else
    put 0 into splitFlag
  end if
  put nm & "," & fromX & "," & fromY & "," & ((tx - fromX) / dist * speedPx) & "," & ((ty - fromY) / dist * speedPx) & "," & fromX & "," & fromY & "," & splitFlag & return after gMeteors
end launchMeteor

-- Aim at a living dome or battery (any x if everything is gone).
function pickTarget
  global gDomes, gBatteries
  put empty into targets
  repeat with i = 1 to 6
    if item i of gDomes = 1 then put domeX(i) & "," after targets
  end repeat
  repeat with i = 1 to 3
    if item i of gBatteries = 1 then put batteryX(i) & "," after targets
  end repeat
  if targets is empty then return random(600) + 20
  return item random(the number of items in targets) of targets
end pickTarget

-- A trail is a thin rectangle stretched (xScale) and rotated every frame
-- from where its owner started to where it is now.
on makeTrail nm, hexColor
  create shape nm with type rect
  set the size of shape nm to "1,2"
  set the fillColor of shape nm to hexColor
  set the strokeColor of shape nm to hexColor
  set the zPosition of shape nm to 9
  set the alpha of shape nm to 0.75
end makeTrail

on stretchTrail nm, x0, y0, x1, y1
  put x1 - x0 into dx
  put y1 - y0 into dy
  set the loc of shape nm to ((x0 + x1) / 2) & "," & ((y0 + y1) / 2)
  set the xScale of shape nm to max(1, sqrt(dx * dx + dy * dy))
  set the rotation of shape nm to atan2(dy, dx) * 180 / pi
end stretchTrail

on updateShots dt
  global gShots
  put empty into kept
  repeat for each line s in gShots
    if s is empty then next repeat
    put item 1 of s into nm
    put item 2 of s + item 4 of s * dt into sx
    put item 3 of s + item 5 of s * dt into sy
    put item 6 of s into tx
    put item 7 of s into ty
    -- Arrived when we have passed the target along our direction.
    if (tx - sx) * item 4 of s + (ty - sy) * item 5 of s <= 0 then
      remove sprite nm
      remove sprite ("trail_" & nm)
      remove sprite ("mark_" & nm)
      startBlast tx, ty
      next repeat
    end if
    set the loc of sprite nm to sx & "," & sy
    stretchTrail "trail_" & nm, batteryOrigin(s), 408, sx, sy
    put nm & "," & sx & "," & sy & "," & item 4 of s & "," & item 5 of s & "," & tx & "," & ty & return after kept
  end repeat
  put kept into gShots
end updateShots

-- The battery x a shot came from (recovered from its heading).
function batteryOrigin s
  put item 2 of s into sx
  put item 3 of s into sy
  put item 4 of s into vx
  put item 5 of s into vy
  if vy = 0 then return sx
  return sx - vx * (sy - 408) / vy
end batteryOrigin

on updateMeteors dt
  global gMeteors, gWave
  put empty into kept
  put empty into spawned
  repeat for each line mt in gMeteors
    if mt is empty then next repeat
    put item 1 of mt into nm
    put item 2 of mt + item 4 of mt * dt into mx
    put item 3 of mt + item 5 of mt * dt into my
    put item 8 of mt into splitFlag
    if my >= 440 then
      impactAt mx
      remove sprite nm
      remove sprite ("trail_" & nm)
      next repeat
    end if
    -- Late waves: some meteors split in two above the city.
    if splitFlag = 1 and my > 170 and my < 260 and random(100) <= 2 then
      put 0 into splitFlag
      put mx & "," & my & return after spawned
    end if
    set the loc of sprite nm to mx & "," & my
    stretchTrail "trail_" & nm, item 6 of mt, item 7 of mt, mx, my
    put nm & "," & mx & "," & my & "," & item 4 of mt & "," & item 5 of mt & "," & item 6 of mt & "," & item 7 of mt & "," & splitFlag & return after kept
  end repeat
  put kept into gMeteors
  repeat for each line p in spawned
    if p is empty then next repeat
    launchMeteor item 1 of p, item 2 of p, false
    launchMeteor item 1 of p, item 2 of p, false
  end repeat
end updateMeteors

-- A meteor hit the ground at x: blast, and wreck what it hit.
on impactAt mx
  global gDomes, gBatteries, gAmmo, gState
  startBlast mx, 432
  repeat with i = 1 to 6
    if item i of gDomes = 1 and abs(domeX(i) - mx) < 28 then
      put 0 into item i of gDomes
      set the image of sprite ("dome" & i) to "ss_dome_ruin"
      play "harpsichord" tempo 300 "c3e g2e"
    end if
  end repeat
  repeat with i = 1 to 3
    if item i of gBatteries = 1 and abs(batteryX(i) - mx) < 28 then
      put 0 into item i of gBatteries
      put 0 into item i of gAmmo
      set the image of sprite ("battery" & i) to "ss_battery_ruin"
      updateAmmo
    end if
  end repeat
  if domesLeft() = 0 then gameOver
end impactAt

function domesLeft
  global gDomes
  put 0 into n
  repeat for each item d in gDomes
    if d = 1 then add 1 to n
  end repeat
  return n
end domesLeft

on startBlast blastX, blastY
  global gBlasts, gSerial
  add 1 to gSerial
  put "blast_" & gSerial into nm
  create shape nm with type circle
  set the size of shape nm to "80,80"
  set the fillColor of shape nm to "#FFE6A3"
  set the strokeColor of shape nm to "#FF9E3D"
  set the zPosition of shape nm to 11
  set the loc of shape nm to blastX & "," & blastY
  set the xScale of shape nm to 0.05
  set the yScale of shape nm to 0.05
  put nm & "," & blastX & "," & blastY & ",0" & return after gBlasts
  play "boing" tempo 500 "c3s"
end startBlast

-- Blasts grow for 0.45 s, then shrink; anything inside is destroyed,
-- and destroyed meteors start blasts of their own (chain reactions).
on updateBlasts dt
  global gBlasts, gMeteors, gScore, gWave
  put empty into kept
  put empty into chained
  repeat for each line b in gBlasts
    if b is empty then next repeat
    put item 1 of b into nm
    put item 2 of b into blastX
    put item 3 of b into blastY
    put item 4 of b + dt into age
    if age >= 1 then
      remove sprite nm
      next repeat
    end if
    if age < 0.45 then
      put 40 * age / 0.45 into radius
    else
      put 40 * (1 - (age - 0.45) / 0.55) into radius
    end if
    set the xScale of shape nm to max(0.05, radius / 40)
    set the yScale of shape nm to max(0.05, radius / 40)
    set the alpha of shape nm to 0.9 - age * 0.5
    put empty into survivors
    repeat for each line mt in gMeteors
      if mt is empty then next repeat
      put item 2 of mt - blastX into dx
      put item 3 of mt - blastY into dy
      if dx * dx + dy * dy <= radius * radius then
        remove sprite (item 1 of mt)
        remove sprite ("trail_" & item 1 of mt)
        add 25 * gWave to gScore
        put item 2 of mt & "," & item 3 of mt & return after chained
      else
        put mt & return after survivors
      end if
    end repeat
    put survivors into gMeteors
    put nm & "," & blastX & "," & blastY & "," & age & return after kept
  end repeat
  put kept into gBlasts
  repeat for each line p in chained
    if p is not empty then startBlast item 1 of p, item 2 of p
  end repeat
  if chained is not empty then updateHud
end updateBlasts

on checkWaveEnd
  global gToSpawn, gMeteors, gBlasts, gShots, gState, gStateTime, gAmmo, gScore, gDomes, gNextDomeAt
  if gToSpawn > 0 or gMeteors is not empty or gBlasts is not empty or gShots is not empty then exit checkWaveEnd
  put 0 into ammoLeft
  repeat for each item a in gAmmo
    add a to ammoLeft
  end repeat
  put domesLeft() into domes
  put ammoLeft * 5 + domes * 100 into bonus
  add bonus to gScore
  -- A rebuilt dome every 10,000 points.
  put empty into rebuilt
  if gScore >= gNextDomeAt then
    add 10000 to gNextDomeAt
    repeat with i = 1 to 6
      if item i of gDomes = 0 then
        put 1 into item i of gDomes
        set the image of sprite ("dome" & i) to "ss_dome"
        put " + a dome rebuilt" into rebuilt
        exit repeat
      end if
    end repeat
  end if
  put "waveEnd" into gState
  put 3 into gStateTime
  showBanner "WAVE CLEAR", "Bonus " & bonus & rebuilt
  play "harpsichord" tempo 360 "e5e g5e c6q"
  updateHud
end checkWaveEnd

on gameOver
  global gState, gScore, gBest
  put "over" into gState
  if gScore > gBest then put gScore into gBest
  showBanner "THE SKY HAS FALLEN", "Score " & gScore & " - click or press Space"
  updateHud
end gameOver

on clearAll
  global gMeteors, gShots, gBlasts
  repeat for each line mt in gMeteors
    if mt is not empty then
      remove sprite (item 1 of mt)
      remove sprite ("trail_" & item 1 of mt)
    end if
  end repeat
  repeat for each line s in gShots
    if s is not empty then
      remove sprite (item 1 of s)
      remove sprite ("trail_" & item 1 of s)
      remove sprite ("mark_" & item 1 of s)
    end if
  end repeat
  repeat for each line b in gBlasts
    if b is not empty then remove sprite (item 1 of b)
  end repeat
  put empty into gMeteors
  put empty into gShots
  put empty into gBlasts
end clearAll

on updateAmmo
  global gAmmo
  repeat with i = 1 to 3
    set the text of label ("ammo" & i) to item i of gAmmo
  end repeat
end updateAmmo

on showBanner title, subtitle
  set the text of label "banner" to title
  set the text of label "subBanner" to subtitle
end showBanner

on updateHud
  global gScore, gWave, gBest
  set the text of label "hud" to "SCORE " & gScore & "   WAVE " & max(1, gWave) & "   BEST " & max(gBest, gScore)
end updateHud
"""#

    #if canImport(AppKit)
    static func drawFallback(_ name: String, in rect: CGRect) {
        let w = rect.width, h = rect.height
        switch name {
        case "ss_dome", "ss_dome_ruin":
            ArcadeSampleStacks.fillRect(CGRect(x: 0, y: 0, width: w, height: h * 0.25), "#5A6478", radius: 2)
            if name == "ss_dome" {
                ArcadeSampleStacks.glow(CGRect(x: 0, y: -h * 0.2, width: w, height: h * 1.6), "#7FE3FF")
                let dome = NSBezierPath()
                dome.appendArc(withCenter: CGPoint(x: w / 2, y: h * 0.25), radius: w * 0.42, startAngle: 0, endAngle: 180)
                dome.close()
                ArcadeSampleStacks.color("#9FEFFF", alpha: 0.85).setFill()
                dome.fill()
                for window in 0..<4 {
                    ArcadeSampleStacks.fillRect(CGRect(x: w * 0.24 + CGFloat(window) * w * 0.14, y: h * 0.32, width: 3, height: 4), "#FFF3B0")
                }
            } else {
                ArcadeSampleStacks.color("#3A3F4C").setFill()
                let rubble = NSBezierPath()
                rubble.move(to: CGPoint(x: w * 0.1, y: h * 0.25))
                rubble.line(to: CGPoint(x: w * 0.3, y: h * 0.55))
                rubble.line(to: CGPoint(x: w * 0.45, y: h * 0.35))
                rubble.line(to: CGPoint(x: w * 0.65, y: h * 0.6))
                rubble.line(to: CGPoint(x: w * 0.9, y: h * 0.25))
                rubble.close()
                rubble.fill()
            }
        case "ss_battery", "ss_battery_ruin":
            let ruined = name == "ss_battery_ruin"
            ArcadeSampleStacks.fillRect(CGRect(x: w * 0.1, y: 0, width: w * 0.8, height: h * 0.45), ruined ? "#3B4A4A" : "#1FB5A8", radius: 4)
            if !ruined {
                ArcadeSampleStacks.fillRect(CGRect(x: w * 0.42, y: h * 0.4, width: w * 0.16, height: h * 0.55), "#E8F7F5", radius: 2)
            }
        case "ss_meteor":
            ArcadeSampleStacks.glow(rect, "#FF6A1F")
            ArcadeSampleStacks.fillOval(rect.insetBy(dx: w * 0.22, dy: h * 0.22), "#FFB36B")
        case "ss_interceptor":
            ArcadeSampleStacks.glow(rect, "#7FF7FF")
            ArcadeSampleStacks.fillOval(rect.insetBy(dx: 2, dy: 2), "#E0FFFF")
        case "ss_crosshair":
            ArcadeSampleStacks.color("#7CFF8A").setStroke()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 5, dy: 5))
            ring.lineWidth = 2
            ring.stroke()
            for (from, to) in [(CGPoint(x: w / 2, y: 0), CGPoint(x: w / 2, y: h * 0.3)),
                               (CGPoint(x: w / 2, y: h * 0.7), CGPoint(x: w / 2, y: h)),
                               (CGPoint(x: 0, y: h / 2), CGPoint(x: w * 0.3, y: h / 2)),
                               (CGPoint(x: w * 0.7, y: h / 2), CGPoint(x: w, y: h / 2))] {
                let line = NSBezierPath()
                line.move(to: from)
                line.line(to: to)
                line.lineWidth = 2
                line.stroke()
            }
        case "ss_marker":
            ArcadeSampleStacks.color("#FFFFFF").setStroke()
            let cross = NSBezierPath()
            cross.move(to: CGPoint(x: 2, y: 2)); cross.line(to: CGPoint(x: w - 2, y: h - 2))
            cross.move(to: CGPoint(x: w - 2, y: 2)); cross.line(to: CGPoint(x: 2, y: h - 2))
            cross.lineWidth = 2
            cross.stroke()
        case "ss_ground":
            ArcadeSampleStacks.fillRect(rect, "#231A33")
            ArcadeSampleStacks.fillRect(CGRect(x: 0, y: h - 6, width: w, height: 6), "#4B3A6B")
            for crystal in stride(from: CGFloat(20), to: w, by: 70) {
                ArcadeSampleStacks.fillRect(CGRect(x: crystal, y: h * 0.3, width: 6, height: h * 0.4), "#36D6C3", radius: 2)
            }
        case "ss_sky":
            let gradient = NSGradient(colors: [ArcadeSampleStacks.color("#120C2E"), ArcadeSampleStacks.color("#03040F")])
            gradient?.draw(in: rect, angle: 90)
            ArcadeSampleStacks.fillOval(CGRect(x: w * 0.72, y: h * 0.62, width: 90, height: 90), "#B9A6E8", alpha: 0.8)
            var seed: UInt64 = 12345
            for _ in 0..<120 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = CGFloat(seed % 640)
                let y = CGFloat((seed >> 20) % 480)
                ArcadeSampleStacks.fillRect(CGRect(x: x, y: y, width: 1.5, height: 1.5), "#FFFFFF", alpha: 0.7)
            }
        default:
            ArcadeSampleStacks.fillOval(rect, "#FFFFFF")
        }
    }
    #endif
}
