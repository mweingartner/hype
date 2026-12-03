import Foundation
import Testing
@testable import HypeCore

/// Regression tests for the HypeTalk surface and interpreter fixes that
/// arcade games depend on: held-key polling, overlap tests, texture and
/// physics properties, idempotent sprite creation, `run action` parsing,
/// millisecond timing, scene scripts calling their own handlers, and
/// sprite edits made inside called handlers surviving the caller.
@Suite("Arcade HypeTalk surface", .serialized)
struct ArcadeHypeTalkTests {

    // MARK: Fixture

    /// A one-card stack with a sprite area whose scene script is `script`,
    /// two image assets ("hero_a" 20×30, "hero_b" 40×10) and a sprite
    /// "hero".
    private func simulator(script: String) throws -> SpriteSceneSimulator {
        var document = HypeDocument.newDocument(name: "arcade-test")
        let cardId = document.sortedCards[0].id
        document.assetRepository.assets.append(Asset(name: "hero_a", data: Data([1, 2, 3]), width: 20, height: 30))
        document.assetRepository.assets.append(Asset(name: "hero_b", data: Data([4, 5, 6]), width: 40, height: 10))
        var area = Part(partType: .spriteArea, cardId: cardId, name: "game", left: 0, top: 0, width: 400, height: 300)
        var spec = SpriteAreaSpec(defaultSceneNamed: "main", fallbackSize: SizeSpec(width: 400, height: 300))
        var scene = try #require(spec.activeScene)
        scene.script = script
        scene.nodes = [HypeNodeSpec(name: "hero", nodeType: .sprite, position: PointSpec(x: 100, y: 100), size: SizeSpec(width: 20, height: 20))]
        spec.setActiveScene(scene)
        area.setSpriteAreaSpec(spec)
        document.addPart(area)
        return try #require(SpriteSceneSimulator(document: document, spriteAreaName: "game"))
    }

    private func run(_ body: String, extra: String = "") async throws -> SpriteSceneSimulator {
        var sim = try simulator(script: "on test\n\(body)\nend test\n\(extra)")
        await sim.send("test")
        return sim
    }

    // MARK: Scene scripts call their own handlers and functions

    @Test("a scene script can call its own command handlers and functions")
    func sceneScriptCallsOwnHandlers() async throws {
        let sim = try await run("""
          global gA, gB
          helper 3
          put twice(21) into gB
        """, extra: """
        on helper n
          global gA
          put n * 10 into gA
        end helper
        function twice v
          return v * 2
        end twice
        """)
        #expect(sim.errors.isEmpty)
        #expect(sim.global("gA") == "30")
        #expect(sim.global("gB") == "42")
    }

    @Test("sprite changes made inside a called handler survive the caller")
    func calledHandlerSpriteChangesSurvive() async throws {
        let sim = try await run("""
          set the loc of sprite "hero" to "1,1"
          moveHero
          set the alpha of sprite "hero" to 0.5
        """, extra: """
        on moveHero
          set the loc of sprite "hero" to "250,40"
          set the rotation of sprite "hero" to 90
        end moveHero
        """)
        #expect(sim.errors.isEmpty)
        let hero = try #require(sim.node(named: "hero"))
        #expect(hero.position == PointSpec(x: 250, y: 40))
        #expect(hero.rotation == 90)
        #expect(hero.alpha == 0.5)
    }

    @Test("a called handler sees the caller's pending sprite changes")
    func calledHandlerSeesPendingChanges() async throws {
        let sim = try await run("""
          set the loc of sprite "hero" to "77,88"
          readHero
        """, extra: """
        on readHero
          global gSeen
          put the loc of sprite "hero" into gSeen
        end readHero
        """)
        #expect(sim.global("gSeen") == "77,88")
    }

    @Test("sprite changes made inside a sent message survive the sender")
    func sentMessageSpriteChangesSurvive() async throws {
        let sim = try await run("""
          set the alpha of sprite "hero" to 0.25
          send "shrink" to me
        """, extra: """
        on shrink
          set the xScale of sprite "hero" to 0.5
        end shrink
        """)
        let hero = try #require(sim.node(named: "hero"))
        #expect(hero.alpha == 0.25)
        #expect(hero.xScale == 0.5)
    }

    // MARK: Input

    @Test("keyIsDown and the keysDown read held-key state, with aliases")
    func heldKeys() async throws {
        SpriteKeyboardState.shared.releaseAll()
        SpriteKeyboardState.shared.press("left")
        SpriteKeyboardState.shared.press(" ")
        defer { SpriteKeyboardState.shared.releaseAll() }
        let sim = try await run("""
          global gL, gR, gSpace, gArrow, gAll
          put keyIsDown("left") into gL
          put keyIsDown("right") into gR
          put keyIsDown("space") into gSpace
          put keyIsDown("ArrowLeft") into gArrow
          put the keysDown into gAll
        """)
        #expect(sim.global("gL") == "true")
        #expect(sim.global("gR") == "false")
        #expect(sim.global("gSpace") == "true")
        #expect(sim.global("gArrow") == "true")
        #expect(sim.global("gAll") == "left,space")
    }

    @Test("a user function named keyIsDown still wins over the built-in")
    func userKeyIsDownWins() async throws {
        let sim = try await run("""
          global gK
          put keyIsDown("left") into gK
        """, extra: """
        function keyIsDown k
          return "mine:" & k
        end keyIsDown
        """)
        #expect(sim.global("gK") == "mine:left")
    }

    @Test("SpriteKeyboardState release and releaseAll clear keys")
    func keyboardStateRelease() {
        let state = SpriteKeyboardState.shared
        state.releaseAll()
        state.press("Up Arrow")
        #expect(state.isDown("up"))
        state.release("up")
        #expect(!state.isDown("up"))
        state.press("a")
        state.press("esc")
        #expect(state.keysDown == "a,escape")
        state.releaseAll()
        #expect(state.keysDown == "")
    }

    // MARK: intersect

    @Test("intersect() tests sprite bounds by reference or by name, and parts by rect")
    func intersectSpritesAndParts() async throws {
        let sim = try await run("""
          global gHit, gMiss, gByName, gPart
          create sprite "rock"
          set the size of sprite "rock" to "20,20"
          set the loc of sprite "rock" to "115,110"
          put intersect(sprite "hero", sprite "rock") into gHit
          set the loc of sprite "rock" to "200,200"
          put intersect(sprite "hero", sprite "rock") into gMiss
          set the loc of sprite "rock" to "100,119"
          put intersect("hero", "rock") into gByName
          put intersect(spritearea "game", sprite "rock") into gPart
        """)
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        #expect(sim.global("gHit") == "true")
        #expect(sim.global("gMiss") == "false")
        #expect(sim.global("gByName") == "true")
        #expect(sim.global("gPart") == "true")
    }

    @Test("intersect() applies scale and treats touching edges as not overlapping")
    func intersectScaleAndEdges() async throws {
        let sim = try await run("""
          global gEdge, gScaled
          create sprite "rock"
          set the size of sprite "rock" to "20,20"
          set the loc of sprite "rock" to "120,100"
          put intersect(sprite "hero", sprite "rock") into gEdge
          set the xScale of sprite "rock" to 2
          put intersect(sprite "hero", sprite "rock") into gScaled
        """)
        #expect(sim.global("gEdge") == "false")
        #expect(sim.global("gScaled") == "true")
    }

    @Test("intersect() with an unknown object is false, not an error")
    func intersectUnknown() async throws {
        let sim = try await run("""
          global gX
          put intersect(sprite "hero", sprite "ghost") into gX
        """)
        #expect(sim.errors.isEmpty)
        #expect(sim.global("gX") == "false")
    }

    // MARK: image / texture

    @Test("set the image of a sprite swaps its texture asset; the getter reads it back")
    func spriteImageProperty() async throws {
        let sim = try await run("""
          global gName, gTex
          set the image of sprite "hero" to "hero_a"
          put the image of sprite "hero" into gName
          set the texture of sprite "hero" to "HERO_B"
          put the texture of sprite "hero" into gTex
        """)
        #expect(sim.errors.isEmpty, "\(sim.errors.map(\.message))")
        #expect(sim.global("gName") == "hero_a")
        #expect(sim.global("gTex") == "hero_b")
        let hero = try #require(sim.node(named: "hero"))
        #expect(hero.assetRef?.name == "hero_b")
        #expect(hero.size == SizeSpec(width: 20, height: 20), "an explicit size is kept")
    }

    @Test("a sprite without a size adopts the asset's size")
    func spriteImageAdoptsSize() async throws {
        let sim = try await run("""
          create sprite "plain"
          set the image of sprite "plain" to "hero_b"
        """)
        let node = try #require(sim.node(named: "plain"))
        #expect(node.size == SizeSpec(width: 40, height: 10))
    }

    @Test("set the image to an unknown asset is a reported runtime error")
    func spriteImageUnknownAssetErrors() async throws {
        let sim = try await run("""
          set the image of sprite "hero" to "no_such_art"
        """)
        let error = try #require(sim.errors.first)
        #expect(error.message == "No image asset named \"no_such_art\" in the Asset Repository")
    }

    // MARK: physics shape

    @Test("set the physics of a sprite creates, reshapes and removes its body")
    func spritePhysicsProperty() async throws {
        let sim = try await run("""
          global gShape, gGravity, gNone
          set the physics of sprite "hero" to "circle"
          put the physics of sprite "hero" into gShape
          put the affectedByGravity of sprite "hero" into gGravity
          set the physics of sprite "hero" to "rect"
        """)
        #expect(sim.errors.isEmpty)
        #expect(sim.global("gShape") == "circle")
        #expect(sim.global("gGravity") == "false", "arcade default: no gravity")
        let body = try #require(sim.node(named: "hero")?.physicsBody)
        #expect(body.bodyType == .rect)
        #expect(body.collisionBitmask == 0)
        #expect(body.contactTestBitmask == 0xFFFFFFFF)

        let removed = try await run("""
          global gNone
          set the physics of sprite "hero" to "circle"
          set the physics of sprite "hero" to "none"
          put the physics of sprite "hero" into gNone
        """)
        #expect(removed.node(named: "hero")?.physicsBody == nil)
        #expect(removed.global("gNone") == "none")
    }

    @Test("an invalid physics shape is a reported runtime error")
    func spritePhysicsInvalid() async throws {
        let sim = try await run("""
          set the physics of sprite "hero" to "blob"
        """)
        #expect(sim.errors.first?.message == "physics must be none, rect, circle, texture, or edge (got \"blob\")")
    }

    // MARK: create replaces

    @Test("re-creating a sprite or shape by name replaces it instead of duplicating")
    func createReplaces() async throws {
        let sim = try await run("""
          create sprite "bullet"
          set the loc of sprite "bullet" to "10,10"
          create sprite "bullet" with asset "hero_a"
          create shape "wall"
          create shape "WALL" with type circle
        """)
        let scene = try #require(sim.scene)
        #expect(scene.allNodes.filter { $0.name.lowercased() == "bullet" }.count == 1)
        #expect(scene.allNodes.filter { $0.name.lowercased() == "wall" }.count == 1)
        let bullet = try #require(sim.node(named: "bullet"))
        #expect(bullet.assetRef?.name == "hero_a")
        #expect(bullet.position == PointSpec(x: 0, y: 0), "the replacement is a fresh node")
        #expect(sim.node(named: "wall")?.shapeSpec?.shapeType == .circle)
    }

    // MARK: run action

    @Test("run action parses the type and keys case-insensitively and keeps value case")
    func runActionParsing() throws {
        let texture = try #require(Interpreter.parseRunActionDescription("setTexture assetName Hero_Walk_2"))
        #expect(texture.type == .setTexture)
        #expect(texture.parameters["assetName"] == "Hero_Walk_2")
        let move = try #require(Interpreter.parseRunActionDescription("MOVEBY dx:20 dy:-10 duration 0.4"))
        #expect(move.type == .moveBy)
        #expect(move.parameters["dx"] == "20")
        #expect(move.parameters["dy"] == "-10")
        #expect(move.duration == 0.4)
        let animate = try #require(Interpreter.parseRunActionDescription("animate frames a1,a2,A3 timePerFrame 0.1"))
        #expect(animate.type == .animate)
        #expect(animate.parameters["frames"] == "a1,a2,A3")
        #expect(animate.parameters["timePerFrame"] == "0.1")
        #expect(Interpreter.parseRunActionDescription("spin") == nil)
    }

    @Test("run action appends a correctly parsed action to the node")
    func runActionAppends() async throws {
        let sim = try await run("""
          run action "setTexture assetName Hero_A" on sprite "hero"
        """)
        let action = try #require(sim.node(named: "hero")?.actions.last)
        #expect(action.actionType == .setTexture)
        #expect(action.parameters["assetName"] == "Hero_A")
    }

    // MARK: timing

    @Test("the milliseconds is a millisecond wall clock")
    func milliseconds() async throws {
        let before = Int64(Date().timeIntervalSince1970 * 1000)
        let sim = try await run("""
          global gMs, gMs2
          put the milliseconds into gMs
          put milliseconds() into gMs2
        """)
        let after = Int64(Date().timeIntervalSince1970 * 1000)
        let value = try #require(Int64(sim.global("gMs") ?? ""))
        #expect(value >= before && value <= after)
        #expect(Int64(sim.global("gMs2") ?? "") != nil)
    }

    // MARK: Document equality used by play sessions

    @Test("persistedStateEquals ignores globals but sees persisted edits")
    func persistedStateEquals() throws {
        var document = HypeDocument.newDocument(name: "eq")
        var copy = document
        copy.scriptGlobals["score"] = "100"
        #expect(document.persistedStateEquals(copy))
        copy.stack.name = "renamed"
        #expect(!document.persistedStateEquals(copy))
        copy = document
        document.assetRepository.assets.append(Asset(name: "a", data: Data([1])))
        #expect(!document.persistedStateEquals(copy))
    }

    @Test("PaintLayerBytes.allZero agrees with a byte scan for odd lengths")
    func paintLayerAllZero() {
        for length in [0, 1, 7, 8, 9, 63, 64, 65] {
            var data = Data(count: length)
            #expect(PaintLayerBytes.allZero(data))
            if length > 0 {
                data[length - 1] = 1
                #expect(!PaintLayerBytes.allZero(data), "length \(length)")
                data[length - 1] = 0
                data[0] = 9
                #expect(!PaintLayerBytes.allZero(data), "length \(length)")
            }
        }
    }
}
