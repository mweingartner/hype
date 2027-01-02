#if os(macOS) || os(iOS)
import SpriteKit

/// Maps Hype UUIDs to live SKNode instances. MainActor-isolated.
@MainActor
package final class NodeRegistry {
    package init() {}

    private var nodesByID: [UUID: SKNode] = [:]
    private var idsByNode: [ObjectIdentifier: UUID] = [:]

    package func register(id: UUID, node: SKNode) {
        nodesByID[id] = node
        idsByNode[ObjectIdentifier(node)] = id
    }

    package func unregister(id: UUID) {
        if let node = nodesByID.removeValue(forKey: id) {
            idsByNode.removeValue(forKey: ObjectIdentifier(node))
        }
    }

    package func node(for id: UUID) -> SKNode? { nodesByID[id] }
    package func id(for node: SKNode) -> UUID? { idsByNode[ObjectIdentifier(node)] }
    package func allIDs() -> [UUID] { Array(nodesByID.keys) }
    package func clear() { nodesByID.removeAll(); idsByNode.removeAll() }
}
#endif
