import Foundation
#if canImport(SceneKit) && canImport(AppKit)
import SceneKit
import AppKit
#endif

/// Renders a repository 3D model (`AssetKind.model3D`, e.g. a Meshy
/// generation) off-screen into transparent PNG sprite images, so 3D
/// generation can produce 2D game art: a single view, or an N-frame
/// turntable for rotation/animation frames.
///
/// The model is framed with an orthographic camera fitted to its bounding
/// sphere, lit with SceneKit's default lighting plus a soft ambient light,
/// and rendered over a clear background.
public enum Scene3DSpriteRenderer {
    public static let maxSize = 1024
    public static let maxFrames = 16

    public enum RenderError: Error, CustomStringConvertible, Equatable {
        case notAModel(String)
        case unsupportedFormat(String)
        case loadFailed(String)
        case emptyModel(String)
        case renderFailed
        case unavailable

        public var description: String {
            switch self {
            case .notAModel(let name): return "Asset \"\(name)\" is not a 3D model."
            case .unsupportedFormat(let ext): return "3D format \"\(ext)\" can't be rendered (use USDZ, OBJ, DAE, SCN, PLY, FBX or STL; GLB needs its USDZ companion)."
            case .loadFailed(let reason): return "Couldn't load the 3D model: \(reason)"
            case .emptyModel(let name): return "3D model \"\(name)\" has no visible geometry."
            case .renderFailed: return "Off-screen 3D rendering failed (no Metal device?)."
            case .unavailable: return "3D-to-sprite rendering needs macOS (SceneKit)."
            }
        }
    }

    /// Render `frames` evenly spaced turntable views (yaw stepping by
    /// 360/frames from `yawDegrees`). Returns PNG data per frame.
    public static func render(
        model asset: Asset,
        repository: AssetRepository,
        size requestedSize: Int,
        yawDegrees: Double,
        pitchDegrees: Double,
        frames requestedFrames: Int = 1
    ) throws -> [Data] {
        #if canImport(SceneKit) && canImport(AppKit)
        guard asset.kind == .model3D else { throw RenderError.notAModel(asset.name) }
        let size = max(16, min(maxSize, requestedSize))
        let frames = max(1, min(maxFrames, requestedFrames))

        let ref = repository.assetRef(for: asset)
        let renderAsset = Scene3DRepositoryAssetResolver.resolvedAsset(for: ref, in: repository)?.renderAsset ?? asset
        let ext = fileExtension(for: renderAsset)
        guard Scene3DAssetLoader.strategy(forExtension: ext) != nil else {
            throw RenderError.unsupportedFormat(ext.isEmpty ? renderAsset.mimeType : ext)
        }

        // The loaders need a file; write the bytes to a private temp file.
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HypeModelRender-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("model.\(ext)")
        try renderAsset.data.write(to: fileURL, options: .atomic)

        let scene: SCNScene
        do {
            scene = try Scene3DAssetLoader().load(from: fileURL)
        } catch {
            throw RenderError.loadFailed(String(describing: error))
        }

        // Gather the model under one pivot so yaw/pitch rotate it in place.
        let pivot = SCNNode()
        for child in scene.rootNode.childNodes {
            child.removeFromParentNode()
            pivot.addChildNode(child)
        }
        scene.rootNode.addChildNode(pivot)
        let (minBound, maxBound) = pivot.boundingBox
        let extent = SCNVector3(maxBound.x - minBound.x, maxBound.y - minBound.y, maxBound.z - minBound.z)
        let radius = Double(sqrt(extent.x * extent.x + extent.y * extent.y + extent.z * extent.z)) / 2
        guard radius > 0, radius.isFinite else { throw RenderError.emptyModel(asset.name) }
        let center = SCNVector3(
            (minBound.x + maxBound.x) / 2,
            (minBound.y + maxBound.y) / 2,
            (minBound.z + maxBound.z) / 2
        )
        // Center the model on the origin inside the pivot.
        let content = SCNNode()
        for child in pivot.childNodes {
            child.removeFromParentNode()
            content.addChildNode(child)
        }
        content.position = SCNVector3(-center.x, -center.y, -center.z)
        pivot.addChildNode(content)

        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = radius * 1.05
        camera.zNear = 0.01
        camera.zFar = radius * 20
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, CGFloat(radius * 4))
        scene.rootNode.addChildNode(cameraNode)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        scene.rootNode.addChildNode(ambient)
        scene.background.contents = NSColor.clear

        guard let device = MTLCreateSystemDefaultDevice() else { throw RenderError.renderFailed }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = cameraNode
        renderer.autoenablesDefaultLighting = true

        var images: [Data] = []
        for frame in 0..<frames {
            let yaw = (yawDegrees + 360.0 * Double(frame) / Double(frames)) * .pi / 180
            let pitch = pitchDegrees * .pi / 180
            pivot.eulerAngles = SCNVector3(CGFloat(-pitch), CGFloat(yaw), 0)
            let image = renderer.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:]) else {
                throw RenderError.renderFailed
            }
            images.append(png)
        }
        return images
        #else
        throw RenderError.unavailable
        #endif
    }

    static func fileExtension(for asset: Asset) -> String {
        let nameExt = (asset.name as NSString).pathExtension.lowercased()
        if !nameExt.isEmpty { return nameExt }
        let mime = asset.mimeType.lowercased()
        if mime.contains("usdz") { return "usdz" }
        if mime.contains("gltf") { return "glb" }
        if mime.contains("obj") { return "obj" }
        if mime.contains("stl") { return "stl" }
        if mime.contains("ply") { return "ply" }
        if mime.contains("collada") || mime.contains("dae") { return "dae" }
        if mime.contains("fbx") { return "fbx" }
        return ""
    }
}
