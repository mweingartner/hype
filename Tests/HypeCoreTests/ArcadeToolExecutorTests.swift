import Foundation
import Testing
@testable import HypeCore
#if canImport(AppKit)
import AppKit
#endif

/// The arcade authoring tools: `simulate_sprite_scene` lets the AI
/// play-test the game it wrote; `render_3d_model_to_sprite` turns a 3D
/// model asset into sprite art.
@Suite("Arcade AI tools", .serialized)
struct ArcadeToolExecutorTests {

    @Test("both tools are in the sprite-scene and general authoring catalogs, with deterministic schemas")
    func catalogs() {
        let sprite = Set(HypeToolDefinitions.spriteSceneAuthoringTools.map { $0.function.name })
        let authoring = Set(HypeToolDefinitions.authoringTools.map { $0.function.name })
        let assets = Set(HypeToolDefinitions.assetRepositoryAuthoringTools.map { $0.function.name })
        #expect(sprite.contains("simulate_sprite_scene") && sprite.contains("render_3d_model_to_sprite"))
        #expect(authoring.contains("simulate_sprite_scene") && authoring.contains("render_3d_model_to_sprite"))
        #expect(assets.contains("render_3d_model_to_sprite"))
        #expect(!assets.contains("simulate_sprite_scene"))
        #expect(!RuntimeAIToolCatalog.defaultTools.map(\.name).contains("render_3d_model_to_sprite"))
    }

    @Test("simulate_sprite_scene plays a sample game and never mutates the document")
    func simulateSampleGame() async throws {
        var document = try ArcadeSampleStacks.makeDocument(.lanternMaze)
        let before = document
        let output = await HypeToolExecutor().execute(
            toolName: "simulate_sprite_scene",
            arguments: [
                "sprite_area_name": "lanternMaze",
                "send_first": "sceneDidLoad,keyDown:space",
                "frames": "150",
                "hold_keys": "left",
                "watch_nodes": "wisp,seed_8_13",
            ],
            document: &document,
            currentCardId: document.sortedCards[0].id
        )
        #expect(output.contains("Runtime errors: none"), "\(output)")
        #expect(output.contains("wisp: 304,432 -> "), "\(output)")
        #expect(output.contains("seed_8_13: 272,432 -> (removed)"), "\(output)")
        #expect(output.contains("gstate = play"), "\(output)")
        #expect(document.persistedStateEquals(before))
    }

    @Test("simulate_sprite_scene reports runtime errors with handler and message")
    func simulateReportsErrors() async throws {
        var document = HypeDocument.newDocument(name: "sim-error")
        let cardId = document.sortedCards[0].id
        var area = Part(partType: .spriteArea, cardId: cardId, name: "g", left: 0, top: 0, width: 100, height: 100)
        var spec = SpriteAreaSpec(defaultSceneNamed: "main", fallbackSize: SizeSpec(width: 100, height: 100))
        var scene = try #require(spec.activeScene)
        scene.script = "on frameUpdate dt\n  put 1 into by\nend frameUpdate"
        spec.setActiveScene(scene)
        area.setSpriteAreaSpec(spec)
        document.addPart(area)
        let output = await HypeToolExecutor().execute(
            toolName: "simulate_sprite_scene",
            arguments: ["sprite_area_name": "g", "frames": "10"],
            document: &document,
            currentCardId: cardId
        )
        #expect(output.contains("frameUpdate line"), "\(output)")
        #expect(output.contains("Can't put into that container"), "\(output)")
        let missing = await HypeToolExecutor().execute(
            toolName: "simulate_sprite_scene",
            arguments: ["sprite_area_name": "nope"],
            document: &document,
            currentCardId: cardId
        )
        #expect(missing == "Sprite area 'nope' not found")
    }

    /// A unit cube as an OBJ model asset.
    private func cubeModel() -> Asset {
        let obj = """
        v -1 -1 -1
        v 1 -1 -1
        v 1 1 -1
        v -1 1 -1
        v -1 -1 1
        v 1 -1 1
        v 1 1 1
        v -1 1 1
        f 1 2 3 4
        f 5 8 7 6
        f 1 5 6 2
        f 2 6 7 3
        f 3 7 8 4
        f 5 1 4 8
        """
        return Asset(name: "crate.obj", kind: .model3D, mimeType: "model/obj", data: Data(obj.utf8))
    }

    @Test("render_3d_model_to_sprite renders a model to transparent PNG sprites")
    func renderModel() async throws {
        var document = HypeDocument.newDocument(name: "render")
        document.assetRepository.assets.append(cubeModel())
        let output = await HypeToolExecutor().execute(
            toolName: "render_3d_model_to_sprite",
            arguments: ["model_asset_name": "crate.obj", "asset_name": "crate_sprite", "size": "64", "frames": "3"],
            document: &document,
            currentCardId: document.sortedCards[0].id
        )
        if output.contains("no Metal device") { return }  // headless CI without a GPU
        #expect(output.hasPrefix("Rendered 'crate.obj' to 3 sprite image(s) at 64x64"), "\(output)")
        for index in 1...3 {
            let asset = try #require(document.assetRepository.asset(byName: "crate_sprite_\(index)"))
            #expect(asset.kind == .imageTexture)
            #expect(asset.width == 64 && asset.height == 64)
            #expect(asset.tags.contains("rendered-from-3d"))
            #if canImport(AppKit)
            let rep = try #require(NSBitmapImageRep(data: asset.data))
            #expect(rep.pixelsWide == 64 && rep.pixelsHigh == 64)
            // Corners are transparent background; the centre is the model.
            #expect((rep.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.05)
            #expect((rep.colorAt(x: 32, y: 32)?.alphaComponent ?? 0) > 0.9)
            #endif
        }
    }

    @Test("render_3d_model_to_sprite refuses non-models and missing names")
    func renderRefusals() async {
        var document = HypeDocument.newDocument(name: "render-refuse")
        document.assetRepository.assets.append(Asset(name: "flat", data: Data([1]), width: 1, height: 1))
        let cardId = document.sortedCards[0].id
        let notModel = await HypeToolExecutor().execute(
            toolName: "render_3d_model_to_sprite",
            arguments: ["model_asset_name": "flat", "asset_name": "x"],
            document: &document, currentCardId: cardId
        )
        #expect(notModel == "Error: no 3D model named 'flat' in the Asset Repository (see list_3d_models)")
        let missing = await HypeToolExecutor().execute(
            toolName: "render_3d_model_to_sprite",
            arguments: ["model_asset_name": "flat"],
            document: &document, currentCardId: cardId
        )
        #expect(missing == "Error: model_asset_name and asset_name are required")
    }
}
