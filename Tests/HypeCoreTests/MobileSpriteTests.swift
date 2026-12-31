import Foundation
import Testing
@testable import HypeCore

@Suite("Mobile sprite areas")
struct MobileSpriteTests {
    @Test("A frame edits the loaded scene and touch uses the node, ancestor and scene path")
    func runtimeEvents() async throws {
        var doc = HypeDocument.newDocument(name: "Sprites")
        let card = doc.cards[0].id
        let field = Part(partType: .field, cardId: card, name: "log", left: 0, top: 0, width: 200, height: 30)
        doc.addPart(field)
        var ball = HypeNodeSpec(name: "ball", nodeType: .sprite, position: PointSpec(x: 50, y: 40))
        ball.script = "on mouseUp\n  put the mouseH after field \"log\"\n  pass mouseUp\nend mouseUp"
        var parent = HypeNodeSpec(name: "parent", nodeType: .group, position: PointSpec())
        parent.children = [ball]
        parent.script = "on mouseUp\n  put \"/\" after field \"log\"\n  pass mouseUp\nend mouseUp"
        let scene = SceneSpec(nodes: [parent], script: """
            on sceneDidLoad
              put "loaded" into field "log"
            end sceneDidLoad
            on openScene
              put ">" after field "log"
            end openScene
            on frameUpdate dt
              set the loc of sprite "ball" to "105,100"
            end frameUpdate
            on mouseUp
              put the mouseV after field "log"
            end mouseUp
            """)
        var area = Part(partType: .spriteArea, cardId: card, name: "game", left: 0, top: 30, width: 320, height: 200)
        let spec = SpriteAreaSpec(scene: scene, fallbackSize: scene.size)
        area.setSpriteAreaSpec(spec)
        doc.addPart(area)
        let runtime = StackRuntime(document: doc, configuration: .init())
        func send(_ message: String, sceneId: UUID, nodeId: UUID? = nil) async -> ExecutionResult? {
            await TargetSpriteEvent(cardId: card, partId: area.id, sceneId: sceneId, nodeId: nodeId,
                                    message: message, params: message == "frameUpdate" ? ["0.02"] : [],
                                    position: PointSpec(x: 73, y: 98)).dispatch(in: runtime)
        }
        for message in ["sceneDidLoad", "openScene", "frameUpdate"] {
            let result = await send(message, sceneId: spec.activeSceneID)
            #expect(result?.status == .completed)
        }
        let tap = await send("mouseUp", sceneId: spec.activeSceneID, nodeId: ball.id)
        #expect(tap?.status == .completed)
        let stale = await send("sceneDidLoad", sceneId: UUID())
        #expect(stale == nil)
        let updated = await runtime.currentDocument()
        #expect(updated.part(byId: field.id)?.textContent == "loaded>73/98")
        #expect(updated.part(byId: area.id)?.activeSceneSpec?.node(id: ball.id)?.position == PointSpec(x: 105, y: 100))
        await runtime.shutdown()
    }
}

#if os(macOS)
import SpriteKit

extension MobileSpriteTests {
    @MainActor @Test("Aspect Fit uses a single fitted viewport at fractional device sizes")
    func fitOnce() {
        let bounds = CGSize(width: 301.5, height: 180.9)
        for mode in SceneScaleMode.allCases {
            let scene = SceneSpec(size: SizeSpec(width: 480, height: 360), scaleMode: mode)
            let result = TargetSpriteAreaView.projection(scene, in: bounds)
            if mode == .aspectFit {
                #expect(abs(result.size.width - 241.2) < 0.0001)
                #expect(abs(result.size.height - 180.9) < 0.0001)
                #expect(result.scene.scaleMode == .fill)
                #expect(scene.scaleMode == .aspectFit)
            } else {
                #expect(result.size == bounds)
                #expect(result.scene.scaleMode == mode)
            }
        }
    }

    @MainActor @Test("Preview builds real nodes without scheduling actions, simulation or embedded playback")
    func previewIsInert() throws {
        let sound = Asset(name: "audio", kind: .audioClip, mimeType: "audio/wav", data: Data([1]))
        let clip = Asset(name: "clip", kind: .videoClip, mimeType: "video/mp4", data: Data([2]))
        let assets = AssetRepository(assets: [sound, clip])
        let sprite = HypeNodeSpec(position: PointSpec(x: 12, y: 31), actions: [ActionSpec(name: "slide")])
        let audio = HypeNodeSpec(nodeType: .audio, assetRef: assets.assetRef(for: sound))
        let video = HypeNodeSpec(nodeType: .video, assetRef: assets.assetRef(for: clip))
        let spec = SceneSpec(size: SizeSpec(width: 120, height: 90), nodes: [sprite, audio, video])
        let scene = SKScene(size: CGSize(width: 120, height: 90))
        let bridge = SceneBridge(sceneHeight: 90, preview: true)
        bridge.apply(spec: spec, to: scene, repository: assets)
        let node = try #require(bridge.registry.node(for: sprite.id) as? SKSpriteNode)
        #expect(scene.isPaused)
        #expect(scene.children.count == 3)
        #expect(node.position == CGPoint(x: 12, y: 59))
        #expect(!node.hasActions())
        #expect(!scene.children.contains { $0 is SKVideoNode || $0 is SKAudioNode })
        #expect(scene.scaleMode == .aspectFit)
    }
}
#endif
