#if os(macOS)
import SpriteKit
import Metal

/// SwiftUI ImageRenderer cannot capture an embedded SKView. Draw one
/// stationary frame with SpriteKit at the target's pixel density instead.
@MainActor
final class SpritePreviewRenderer {
    static let shared = SpritePreviewRenderer()
    private let queue: MTLCommandQueue

    private init?() {
        guard let queue = MTLCreateSystemDefaultDevice()?.makeCommandQueue() else { return nil }
        self.queue = queue
    }

    func image(_ spec: SceneSpec, repository: AssetRepository, transparent: Bool,
               size: CGSize, scale: Double) -> CGImage? {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite,
              spec.size.width > 0, spec.size.height > 0 else { return nil }
        let density = min(scale, 4096 / max(size.width, size.height))
        let width = max(1, Int((size.width * density).rounded()))
        let height = max(1, Int((size.height * density).rounded()))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let texture = queue.device.makeTexture(descriptor: descriptor),
              let command = queue.makeCommandBuffer() else { return nil }

        let scene = SKScene(size: CGSize(width: spec.size.width, height: spec.size.height))
        let bridge = SceneBridge(sceneHeight: spec.size.height, preview: true)
        bridge.apply(spec: spec, to: scene, repository: repository)
        if spec.scaleMode == .resizeFill {
            // An SKView resizes its scene in points. Our viewport is in pixels.
            scene.size = size
            scene.scaleMode = .fill
        }
        if transparent { scene.backgroundColor = .clear }
        let renderer = SKRenderer(device: queue.device)
        renderer.scene = scene
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        renderer.update(atTime: 0)
        renderer.render(withViewport: CGRect(x: 0, y: 0, width: width, height: height),
                        commandBuffer: command, renderPassDescriptor: pass)
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else { return nil }
        var bytes = Data(count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            texture.getBytes(raw.baseAddress!, bytesPerRow: width * 4,
                             from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
#endif
