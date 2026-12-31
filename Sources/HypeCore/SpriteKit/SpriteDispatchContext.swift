import Foundation

extension ScriptDispatchContext {
    package static func sprite(
        partId: UUID,
        sceneId: UUID,
        scene: SceneSpec,
        nodeId: UUID? = nil
    ) -> (targetId: UUID, context: ScriptDispatchContext) {
        var hierarchyPrefix: [UUID] = []
        var objectScripts: [UUID: String] = [:]
        var objectDescriptions: [UUID: String] = [:]

        if let nodeId {
            let path = scene.ancestorPath(for: nodeId)
            if !path.isEmpty {
                for node in path {
                    hierarchyPrefix.append(node.id)
                    objectScripts[node.id] = node.script
                    objectDescriptions[node.id] = "\(node.nodeType.rawValue) \"\(node.name)\""
                }
            }
        }

        hierarchyPrefix.append(sceneId)
        objectScripts[sceneId] = scene.script
        objectDescriptions[sceneId] = "scene \"\(scene.name)\""
        hierarchyPrefix.append(partId)

        let targetId = hierarchyPrefix.first ?? sceneId
        let context = ScriptDispatchContext(
            hierarchyPrefix: hierarchyPrefix,
            objectScripts: objectScripts,
            objectDescriptions: objectDescriptions
        )
        return (targetId, context)
    }
}
