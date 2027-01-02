import Foundation
import Testing
@testable import HypeCore
#if os(macOS)
import SpriteKit
#endif

@Suite("Sprite gameplay")
struct SpriteGameplayTests {
    @Test func sceneCallsAndHeldKeys() async throws {
        var doc = HypeDocument.newDocument()
        let card = doc.cards[0].id
        let scene = SceneSpec(name: "main", script: """
            on frameUpdate dt
              create sprite "runner"
              set the size of sprite "runner" to "12,12"
              set the loc of sprite "runner" to "20,20"
              placeTarget
              send "report" to button "status"
              if intersect(sprite "runner", sprite "goal") then put "hit" after field "log"
              if keyIsDown("Right") then put "held" after field "log"
              set the zPosition of sprite "runner" to 3
            end frameUpdate

            on report
              put "wrong" after field "log"
            end report

            on placeTarget
              create sprite "goal"
              set the size of sprite "goal" to "10,10"
              set the loc of sprite "goal" to targetPosition()
            end placeTarget

            function targetPosition
              return the loc of sprite "runner"
            end targetPosition
            """)
        var part = Part(partType: .spriteArea, cardId: card, name: "playfield")
        let spec = SpriteAreaSpec(scene: scene, fallbackSize: scene.size)
        part.setSpriteAreaSpec(spec)
        doc.addPart(part)
        doc.addPart(Part(partType: .field, cardId: card, name: "log"))
        var button = Part(partType: .button, cardId: card, name: "status")
        button.script = "on report\n  put \"sent\" after field \"log\"\nend report"
        doc.addPart(button)
        let runtime = StackRuntime(document: doc, configuration: .init(), notificationCenter: NotificationCenter())
        for keys: Set<String> in [["right"], []] {
            let result = await runtime.dispatchSpriteFrames(
                1, partId: part.id, sceneId: spec.activeSceneID, cardId: card,
                position: .init(), playback: SpritePlaybackState(heldKeys: keys)
            )
            #expect(result.status == .completed)
        }
        let result = await runtime.currentDocument()
        let current = try #require(result.parts[0].activeSceneSpec)
        #expect(current.nodes.map(\.name) == ["runner", "goal"])
        #expect(current.node(named: "goal")?.position == PointSpec(x: 20, y: 20))
        #expect(current.node(named: "runner")?.zPosition == 3)
        #expect(result.parts[1].textContent == "senthitheldsenthit")
        await runtime.shutdown()
    }

    #if os(macOS)
    @MainActor @Test func frameAppliesForceToLiveVelocityAndSwitchesImage() async throws {
        var doc = HypeDocument.newDocument()
        let card = doc.cards[0].id
        let image = Asset(name: "moving", kind: .imageTexture, mimeType: "image/png", data: Data([1]))
        doc.assetRepository.assets.append(image)
        var ball = HypeNodeSpec(name: "ball", nodeType: .sprite)
        ball.size = SizeSpec(width: 20, height: 20)
        ball.physicsBody = PhysicsBodySpec(velocityX: 5, velocityY: 2)
        let spec = SceneSpec(nodes: [ball], script: """
            on frameUpdate dt
              apply force "2,3" to sprite "ball"
              set the image of sprite "ball" to "moving"
            end frameUpdate
            """)
        var part = Part(partType: .spriteArea, cardId: card)
        let area = SpriteAreaSpec(scene: spec, fallbackSize: spec.size)
        part.setSpriteAreaSpec(area)
        doc.addPart(part)
        let bridge = SceneBridge(sceneHeight: spec.size.height)
        let scene = SKScene(size: CGSize(width: spec.size.width, height: spec.size.height))
        bridge.apply(spec: spec, to: scene, repository: doc.assetRepository)
        let body = try #require(bridge.registry.node(for: ball.id)?.physicsBody)
        body.velocity = CGVector(dx: 20, dy: 10)
        var playback = SpritePlaybackState()
        playback.capture(spec, registry: bridge.registry)
        let runtime = StackRuntime(document: doc, configuration: .init(), notificationCenter: NotificationCenter())
        let result = await runtime.dispatchSpriteFrames(
            2, partId: part.id, sceneId: area.activeSceneID, cardId: card, position: .init(), playback: playback
        )
        #expect(result.status == .completed)
        let output = await runtime.currentDocument()
        let updated = try #require(output.parts.first?.activeSceneSpec?.node(id: ball.id))
        let vx = try #require(updated.physicsBody?.velocityX)
        let vy = try #require(updated.physicsBody?.velocityY)
        #expect(abs(vx - 24) < 0.0001 && abs(vy - 16) < 0.0001)
        #expect(updated.assetRef == doc.assetRepository.assetRef(for: image))
        #expect(updated.size == SizeSpec(width: 20, height: 20))
        #expect(ball.physicsBody?.velocityX == 5)
        await runtime.shutdown()
    }

    @MainActor @Test func livePhysicsSurvivesSpawnsAndScoring() throws {
        var ball = HypeNodeSpec(name: "ball", nodeType: .sprite, position: .init(x: 12, y: 34))
        ball.size = SizeSpec(width: 16, height: 16)
        ball.physicsBody = PhysicsBodySpec(velocityX: 15, velocityY: 0)
        let hud = HypeNodeSpec(name: "score", nodeType: .label)
        let spec = SceneSpec(nodes: [ball, hud])
        let bridge = SceneBridge(sceneHeight: spec.size.height)
        let scene = SKScene(size: CGSize(width: spec.size.width, height: spec.size.height))
        let assets = HypeDocument.newDocument().assetRepository
        bridge.apply(spec: spec, to: scene, repository: assets)
        let node = try #require(bridge.registry.node(for: ball.id))
        let body = try #require(node.physicsBody)
        node.position = CGPoint(x: 81, y: spec.size.height - 53)
        body.velocity = CGVector(dx: -27, dy: 31)
        let initialVelocity = body.velocity
        #expect(abs(initialVelocity.dx + 27) < 0.0001)
        node.run(.wait(forDuration: 5), withKey: "inflight")
        var playback = SpritePlaybackState()
        playback.capture(spec, registry: bridge.registry)
        #expect(playback.reading(ball).position == PointSpec(x: 81, y: 53))
        let capturedX = try #require(playback.reading(ball).physicsBody?.velocityX)
        #expect(abs(capturedX - Double(initialVelocity.dx)) < 0.0001)
        #expect(ball.position.x == 12)
        var next = spec
        next.nodes[0].alpha = 0.5
        next.nodes[1].text = "10"
        next.nodes.append(HypeNodeSpec(name: "pickup", nodeType: .sprite))
        #expect(!bridge.applyLiveUpdates(spec: next, previousSpec: spec, to: scene, repository: assets))
        #expect(bridge.registry.node(for: ball.id) === node)
        #expect(node.physicsBody === body)
        #expect(node.position.x == 81 && node.alpha == 0.5)
        #expect(body.velocity == initialVelocity)
        #expect(node.action(forKey: "inflight")?.duration == 5)
        #expect(scene.children.count == 3)
        var stopped = next
        stopped.nodes.removeLast()
        stopped.nodes[0].physicsBody?.velocityX = 0
        stopped.nodes[0].position = .init(x: 90, y: 45)
        #expect(playback.reading(stopped.nodes[0]).position.x == 90)
        #expect(!bridge.applyLiveUpdates(spec: stopped, previousSpec: next, to: scene, repository: assets))
        #expect(scene.children.count == 2)
        #expect(node.position.x == 90 && body.velocity == .zero)
    }
    #endif
}
