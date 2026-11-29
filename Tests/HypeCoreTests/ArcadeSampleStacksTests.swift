import Foundation
import Testing
@testable import HypeCore

/// The arcade sample stacks are reference games for people and for
/// Hype's AI. These tests build each stack, parse every script with the
/// real parser, and play the games headlessly with `SpriteSceneSimulator`
/// to check the actual game logic: movement, scoring, enemy AI, power-ups,
/// death, level progression and game over. Scenario setup uses small
/// helper handlers appended to the scene script, so the game code under
/// test is exactly what ships.
@Suite("Arcade sample stacks", .serialized)
struct ArcadeSampleStacksTests {

    // MARK: Helpers

    private func simulator(_ game: ArcadeSampleGame) throws -> SpriteSceneSimulator {
        let document = try ArcadeSampleStacks.makeDocument(game)
        return try #require(SpriteSceneSimulator(document: document, spriteAreaName: game.spriteAreaName))
    }

    /// Load, press start, and run until the READY pause is over.
    private func started(_ game: ArcadeSampleGame) async throws -> SpriteSceneSimulator {
        var sim = try simulator(game)
        await sim.send("sceneDidLoad")
        #expect(sim.global("gState") == "title")
        if game == .skyshield {
            await sim.send("mouseDown", mouseX: 320, mouseY: 200)
        } else {
            await sim.send("keyDown", params: ["space"])
        }
        #expect(sim.global("gState") == "ready")
        await sim.runFrames(110)
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        #expect(sim.global("gState") == "play")
        return sim
    }

    private func run(_ sim: inout SpriteSceneSimulator, handler body: String) async {
        let name = "testHook\(Int.random(in: 1000...9999))"
        sim.updateScene { $0.script += "\n\non \(name)\n\(body)\nend \(name)\n" }
        await sim.send(name)
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
    }

    private func int(_ sim: SpriteSceneSimulator, _ name: String) -> Int {
        Int(Double(sim.global(name) ?? "") ?? -1)
    }

    /// Hammer the game with changing held keys for `seconds` of play time
    /// and require that no handler ever raises a runtime error.
    private func soak(_ sim: inout SpriteSceneSimulator, keys: [String], seconds: Double) async {
        var generator = SystemRandomNumberGenerator()
        let frames = Int(seconds * 60)
        var frame = 0
        while frame < frames {
            let key = keys.randomElement(using: &generator) ?? "left"
            await sim.runFrames(20, holding: [key])
            frame += 20
            if !sim.errors.isEmpty { break }
        }
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
    }

    // MARK: All games

    @Test("every sample script parses with the real parser", arguments: ArcadeSampleGame.allCases)
    func scriptsParse(game: ArcadeSampleGame) throws {
        let script = ArcadeSampleStacks.sceneScript(for: game)
        var lexer = Lexer(source: script)
        var parser = Parser(tokens: lexer.tokenize())
        let parsed = try parser.parse()
        #expect(parsed.handlers.count >= 15)
        #expect(HypeTalkSyntaxChecker.check(script).isEmpty)
    }

    @Test("every sample stack builds with art, a sized scene and help text", arguments: ArcadeSampleGame.allCases)
    func stacksBuild(game: ArcadeSampleGame) throws {
        let document = try ArcadeSampleStacks.makeDocument(game)
        #expect(document.stack.name == game.stackName)
        let area = try #require(document.parts.first { $0.partType == .spriteArea })
        #expect(area.name == game.spriteAreaName)
        let scene = try #require(area.spriteAreaSpecModel?.activeScene)
        #expect(scene.size == ArcadeSampleStacks.sceneSize(for: game))
        for spec in ArcadeSampleStacks.artSpecs(for: game) {
            let asset = try #require(document.assetRepository.asset(byName: spec.name), "missing \(spec.name)")
            #expect(asset.width == spec.width && asset.height == spec.height)
            #expect(!asset.data.isEmpty)
        }
        // Every sprite node that names an asset resolves it.
        for node in scene.allNodes where node.nodeType == .sprite {
            #expect(node.assetRef != nil, "\(node.name) has no texture")
        }
        #expect(document.parts.contains { $0.name == "help" && !$0.textContent.isEmpty })
    }

    @Test("every sample survives 8 s of random play without a runtime error", arguments: ArcadeSampleGame.allCases)
    func soakTest(game: ArcadeSampleGame) async throws {
        var sim = try await started(game)
        switch game {
        case .lanternMaze:
            await soak(&sim, keys: ["left", "right", "up", "down"], seconds: 8)
        case .gearworksClimb:
            await soak(&sim, keys: ["left", "right", "up", "down"], seconds: 8)
        case .skyshield:
            for shot in 0..<6 {
                await sim.send("mouseDown", mouseX: Double(80 + shot * 60), mouseY: 180)
                await sim.runFrames(30)
            }
            await soak(&sim, keys: ["left", "right", "up", "down"], seconds: 6)
        }
    }

    // MARK: Lantern Maze

    @Test("Lantern Maze: the Wisp moves on the grid and eats glowseeds")
    func lanternMazeMovesAndEats() async throws {
        var sim = try await started(.lanternMaze)
        let seeds = int(sim, "gSeedsLeft")
        #expect(seeds > 100)
        let start = try #require(sim.position(of: "wisp"))
        await sim.runFrames(60, holding: ["left"])
        let moved = try #require(sim.position(of: "wisp"))
        #expect(moved.x < start.x - 60, "Wisp should travel left: \(start) -> \(moved)")
        #expect(moved.y == start.y, "grid movement keeps the Wisp on its row")
        #expect(int(sim, "gScore") >= 30)
        #expect(int(sim, "gSeedsLeft") < seeds)
        // Eaten seeds are removed from the scene.
        #expect(sim.node(named: "seed_8_13") == nil)
        #expect(sim.node(named: "seed_1_3") != nil)
    }

    @Test("Lantern Maze: walls stop the Wisp; tunnels wrap it around")
    func lanternMazeWallsAndTunnels() async throws {
        var sim = try await started(.lanternMaze)
        // Keep the Shades in their pen so nothing interrupts the Wisp.
        await run(&sim, handler: """
          global gSMode, gSRelease
          put "pen,pen,pen,pen" into gSMode
          put "99,99,99,99" into gSRelease
        """)
        // Row 13 runs from column 1 to 17: holding left ends against the wall.
        await sim.runFrames(240, holding: ["left"])
        let atWall = try #require(sim.position(of: "wisp"))
        #expect(atWall.x == 1 * 32 + 16 && atWall.y == 13 * 32 + 16)
        // Put the Wisp in the left tunnel heading left: it reappears on the right.
        await run(&sim, handler: """
          global gPX, gPY, gDir, gWant
          put 16 into gPX
          put 9 * 32 + 16 into gPY
          put "left" into gDir
          put "left" into gWant
        """)
        await sim.runFrames(20, holding: ["left"])
        let wrapped = try #require(sim.position(of: "wisp"))
        #expect(wrapped.x > 500, "tunnel should wrap to the right edge: \(wrapped) state=\(sim.global("gState") ?? "") px=\(sim.global("gPX") ?? "")")
    }

    @Test("Lantern Maze: Shades leave the pen and hunt")
    func lanternMazeShadesHunt() async throws {
        var sim = try await started(.lanternMaze)
        // Keep the Wisp parked at its start so it isn't caught mid-test.
        await run(&sim, handler: """
          global gWant, gDir
          put "none" into gWant
          put "none" into gDir
        """)
        let before = (1...4).compactMap { sim.position(of: "shade\($0)") }
        await sim.runFrames(170)
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        let modes = (sim.global("gSMode") ?? "").split(separator: ",").map(String.init)
        #expect(modes.filter { $0 != "pen" }.count >= 2, "Shades should be out of the pen: \(modes)")
        let after = (1...4).compactMap { sim.position(of: "shade\($0)") }
        #expect(zip(before, after).filter { $0 != $1 }.count >= 2)
        // Every out-of-pen Shade is centred on a row or column (grid motion).
        for p in after {
            let onColumn = abs((p.x - 16).truncatingRemainder(dividingBy: 32)) < 0.01
            let onRow = abs((p.y - 16).truncatingRemainder(dividingBy: 32)) < 0.01
            #expect(onColumn || onRow, "\(p) is off the grid")
        }
    }

    @Test("Lantern Maze: a lantern frightens Shades and eating one scores 200")
    func lanternMazeLantern() async throws {
        var sim = try await started(.lanternMaze)
        await run(&sim, handler: """
          global gPX, gPY
          put 1 * 32 + 16 into gPX
          put 2 * 32 + 16 into gPY
          eatAt 1, 2
        """)
        #expect(Double(sim.global("gScaredTime") ?? "0") ?? 0 > 0)
        let modes = (sim.global("gSMode") ?? "").split(separator: ",").map(String.init)
        #expect(modes[3] == "scared", "the hunting Shade turns scared: \(modes)")
        #expect(sim.node(named: "shade4")?.assetRef?.name == "lm_shade_scared")
        let score = int(sim, "gScore")
        await run(&sim, handler: """
          global gPX, gPY, gSX, gSY
          put gPX into item 4 of gSX
          put gPY into item 4 of gSY
          checkCollisions
        """)
        #expect(int(sim, "gScore") == score + 200)
        #expect((sim.global("gSMode") ?? "").split(separator: ",").map(String.init)[3] == "eaten")
        #expect(sim.node(named: "shade4")?.assetRef?.name == "lm_shade_eyes")
    }

    @Test("Lantern Maze: touching a hunting Shade costs a life; the last life ends the game")
    func lanternMazeDeath() async throws {
        var sim = try await started(.lanternMaze)
        await run(&sim, handler: """
          global gPX, gPY, gSX, gSY
          put gPX into item 4 of gSX
          put gPY into item 4 of gSY
          checkCollisions
        """)
        #expect(sim.global("gState") == "dying")
        await sim.runFrames(100)
        #expect(int(sim, "gLives") == 2)
        #expect(sim.global("gState") == "ready")
        await run(&sim, handler: """
          global gLives
          put 1 into gLives
          loseLife
        """)
        await sim.runFrames(110)
        #expect(sim.global("gState") == "over")
        #expect(sim.node(named: "banner")?.text == "GAME OVER", "\(sim.node(named: "banner")?.text ?? "nil")")
    }

    @Test("Lantern Maze: eating the last seed clears the maze and starts a faster level")
    func lanternMazeLevelClear() async throws {
        var sim = try await started(.lanternMaze)
        let speed = Double(sim.global("gWispSpeed") ?? "0") ?? 0
        await run(&sim, handler: """
          global gSeedsLeft
          put 1 into gSeedsLeft
          eatAt 1, 1
        """)
        #expect(sim.global("gState") == "cleared")
        await sim.runFrames(150)
        #expect(int(sim, "gLevel") == 2)
        #expect(Double(sim.global("gWispSpeed") ?? "0") ?? 0 > speed)
        #expect(int(sim, "gSeedsLeft") > 100, "seeds are rebuilt for the new level")
        #expect(sim.node(named: "seed_1_1") != nil)
    }

    // MARK: Gearworks Climb

    @Test("Gearworks Climb: walking, jumping and landing")
    func gearworksWalkJump() async throws {
        var sim = try await started(.gearworksClimb)
        let start = try #require(sim.position(of: "tinker"))
        await sim.runFrames(30, holding: ["right"])
        let walked = try #require(sim.position(of: "tinker"))
        #expect(walked.x > start.x + 50 && walked.y == start.y, "\(start) -> \(walked)")
        #expect(sim.node(named: "tinker")?.assetRef?.name.hasPrefix("gc_tinker_walk") == true)
        await sim.send("keyDown", params: ["space"])
        await sim.runFrames(15)
        let midJump = try #require(sim.position(of: "tinker"))
        #expect(midJump.y < walked.y - 40, "Tinker rises: \(walked) -> \(midJump)")
        #expect(sim.global("gMove") == "air")
        #expect(sim.node(named: "tinker")?.assetRef?.name == "gc_tinker_jump")
        await sim.runFrames(60)
        let landed = try #require(sim.position(of: "tinker"))
        #expect(landed.y == start.y, "lands back on the floor")
        #expect(sim.global("gMove") == "ground")
    }

    @Test("Gearworks Climb: ladders lead up to the next girder")
    func gearworksLadder() async throws {
        var sim = try await started(.gearworksClimb)
        // Ladder at x = 220 joins the floor (560) and the girder at 480.
        await run(&sim, handler: """
          global gPX
          put 215 into gPX
          placeTinker
        """)
        await sim.runFrames(5, holding: ["up"])
        #expect(sim.global("gMove") == "climb")
        await sim.runFrames(70, holding: ["up"])
        #expect(sim.global("gMove") == "ground")
        #expect(Double(sim.global("gPY") ?? "0") == 480)
        // Walking off the end of a girder drops one level safely.
        await run(&sim, handler: """
          global gPX
          put 50 into gPX
        """)
        await sim.runFrames(40, holding: ["left"])
        await sim.runFrames(30)
        #expect(Double(sim.global("gPY") ?? "0") == 560)
        #expect(sim.global("gState") == "play")
    }

    @Test("Gearworks Climb: cogs spawn, roll and drop between girders")
    func gearworksCogs() async throws {
        var sim = try await started(.gearworksClimb)
        // Keep Tinker safely out of the way on the far left of the floor.
        await sim.runFrames(240)
        let cogs = (sim.global("gCogs") ?? "").split(separator: "\r").map(String.init).filter { !$0.isEmpty }
        #expect(!cogs.isEmpty, "the Boilerbot throws cogs")
        let lowest = cogs.map { Double($0.split(separator: ",")[2]) ?? 0 }.max() ?? 0
        #expect(lowest > 80, "cogs drop off the top girder")
        for line in cogs {
            let name = String(line.split(separator: ",")[0])
            #expect(sim.node(named: name) != nil, "\(name) has a sprite")
        }
    }

    @Test("Gearworks Climb: a cog hit costs a life unless Tinker holds the wrench")
    func gearworksCogHits() async throws {
        var sim = try await started(.gearworksClimb)
        await run(&sim, handler: """
          global gWrench
          put 8 into gWrench
          spawnCog
          global gCogs, gPX, gPY
          put item 1 of line 1 of gCogs & "," & gPX & "," & gPY & ",0,0,roll,0,-1" into line 1 of gCogs
        """)
        let score = int(sim, "gScore")
        await sim.runFrames(1)
        #expect(int(sim, "gScore") == score + 300, "the wrench smashes the cog")
        #expect(sim.global("gState") == "play")
        await run(&sim, handler: """
          global gWrench
          put 0 into gWrench
          spawnCog
          global gCogs, gPX, gPY
          put item 1 of line 1 of gCogs & "," & gPX & "," & gPY & ",0,0,roll,0,-1" into line 1 of gCogs
        """)
        await sim.runFrames(1)
        #expect(sim.global("gState") == "dying")
        await sim.runFrames(100)
        #expect(int(sim, "gLives") == 2)
        #expect((sim.global("gCogs") ?? "").isEmpty, "a new life clears the cogs")
    }

    @Test("Gearworks Climb: reaching the spring key clears the level with the bonus")
    func gearworksWin() async throws {
        var sim = try await started(.gearworksClimb)
        let score = int(sim, "gScore")
        await run(&sim, handler: """
          global gPX, gPY
          put 356 into gPX
          put 80 into gPY
          placeTinker
          checkPickups
        """)
        #expect(sim.global("gState") == "cleared")
        #expect(int(sim, "gScore") >= score + 4000)
        await sim.runFrames(170)
        #expect(int(sim, "gLevel") == 2)
        #expect(sim.global("gState") == "ready")
    }

    // MARK: Skyshield

    @Test("Skyshield: clicking fires the nearest battery and the blast expands")
    func skyshieldFire() async throws {
        var sim = try await started(.skyshield)
        await sim.send("mouseDown", mouseX: 330, mouseY: 200)
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        #expect(sim.global("gAmmo") == "10,9,10", "the middle battery fires")
        #expect(sim.node(named: "ammo2")?.text == "9")
        let shots = (sim.global("gShots") ?? "").split(separator: "\r")
        #expect(shots.count == 1)
        let shotName = String(try #require(shots.first).split(separator: ",")[0])
        #expect(sim.node(named: shotName) != nil)
        await sim.runFrames(40)  // ~0.5 s of flight
        #expect(sim.node(named: shotName) == nil, "the interceptor detonates at the target")
        let blasts = (sim.global("gBlasts") ?? "").split(separator: "\r")
        #expect(blasts.count >= 1)
        await sim.runFrames(70)
        #expect((sim.global("gBlasts") ?? "").isEmpty, "blasts burn out after a second")
    }

    @Test("Skyshield: blasts destroy meteors and chain")
    func skyshieldBlastKills() async throws {
        var sim = try await started(.skyshield)
        await run(&sim, handler: """
          global gToSpawn, gMeteors
          put 0 into gToSpawn
          clearAll
          launchMeteor 300, 200, false
          launchMeteor 330, 205, false
          startBlast 300, 200
        """)
        let score = int(sim, "gScore")
        await sim.runFrames(40)
        #expect((sim.global("gMeteors") ?? "").isEmpty, "both meteors destroyed (second by chain)")
        #expect(int(sim, "gScore") >= score + 50)
    }

    @Test("Skyshield: meteors that land wreck domes; losing every dome ends the game")
    func skyshieldImpacts() async throws {
        var sim = try await started(.skyshield)
        await run(&sim, handler: """
          global gToSpawn
          put 0 into gToSpawn
          impactAt 110
        """)
        #expect(sim.global("gDomes") == "0,1,1,1,1,1")
        #expect(sim.node(named: "dome1")?.assetRef?.name == "ss_dome_ruin")
        await run(&sim, handler: """
          global gDomes
          put "0,0,0,0,0,1" into gDomes
          impactAt 530
        """)
        #expect(sim.global("gState") == "over")
        #expect(sim.node(named: "banner")?.text == "THE SKY HAS FALLEN")
    }

    @Test("Skyshield: clearing a wave pays a bonus and starts a harder wave")
    func skyshieldWaves() async throws {
        var sim = try await started(.skyshield)
        let score = int(sim, "gScore")
        await run(&sim, handler: """
          global gToSpawn
          put 0 into gToSpawn
          clearAll
          checkWaveEnd
        """)
        #expect(sim.global("gState") == "waveEnd")
        #expect(int(sim, "gScore") == score + 30 * 5 + 6 * 100)
        await sim.runFrames(200)
        #expect(int(sim, "gWave") == 2)
        #expect(int(sim, "gToSpawn") == 10)
        #expect(sim.global("gAmmo") == "10,10,10")
    }
}
