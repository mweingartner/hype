import Foundation
#if os(iOS) || os(macOS)
import SpriteKit
#endif

/// Input and simulation state for one message, scoped to its live scene.
/// A script reads the simulation without committing it to the scene model.
/// A write earlier in the handler or batch takes precedence on the next read.
package struct SpritePlaybackState: Sendable {
    package var heldKeys: Set<String>
    private var nodes: [UUID: (model: HypeNodeSpec, live: HypeNodeSpec)] = [:]

    package init(heldKeys: Set<String> = []) {
        self.heldKeys = heldKeys
    }

    #if os(iOS) || os(macOS)
    @MainActor
    package mutating func capture(_ scene: SceneSpec, registry: NodeRegistry) {
        let converter = CoordinateConverter(sceneHeight: scene.size.height)
        for node in scene.allNodes {
            guard let live = registry.node(for: node.id),
                  live.physicsBody?.isDynamic == true || live.hasActions() || !node.actions.isEmpty else { continue }
            var value = node
            value.position = converter.toHype(PointSpec(x: live.position.x, y: live.position.y))
            value.rotation = converter.toHypeRotation(live.zRotation)
            value.alpha = live.alpha
            value.isHidden = live.isHidden
            if let body = live.physicsBody {
                value.physicsBody?.velocityX = body.velocity.dx
                value.physicsBody?.velocityY = body.velocity.dy
                value.physicsBody?.angularVelocity = body.angularVelocity
            }
            nodes[node.id] = (node, value)
        }
    }
    #endif

    func reading(_ node: HypeNodeSpec) -> HypeNodeSpec {
        guard let (model, live) = nodes[node.id] else { return node }
        var result = node
        if model.position == node.position { result.position = live.position }
        if model.rotation == node.rotation { result.rotation = live.rotation }
        if model.alpha == node.alpha { result.alpha = live.alpha }
        if model.isHidden == node.isHidden { result.isHidden = live.isHidden }
        if model.physicsBody?.velocityX == node.physicsBody?.velocityX {
            result.physicsBody?.velocityX = live.physicsBody?.velocityX
        }
        if model.physicsBody?.velocityY == node.physicsBody?.velocityY {
            result.physicsBody?.velocityY = live.physicsBody?.velocityY
        }
        if model.physicsBody?.angularVelocity == node.physicsBody?.angularVelocity {
            result.physicsBody?.angularVelocity = live.physicsBody?.angularVelocity
        }
        return result
    }
}
