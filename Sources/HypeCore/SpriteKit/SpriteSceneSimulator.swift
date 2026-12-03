import Foundation

/// Builds the script dispatch context for a sprite-scene message the way
/// the live canvas does: optional node ancestry, then the scene, then the
/// sprite-area part, then the normal card → background → stack path.
public enum SpriteScriptDispatch {
    public static func context(
        partId: UUID,
        sceneId: UUID,
        scene: SceneSpec,
        nodeId: UUID? = nil
    ) -> (targetId: UUID, context: ScriptDispatchContext) {
        var hierarchyPrefix: [UUID] = []
        var objectScripts: [UUID: String] = [:]
        var objectDescriptions: [UUID: String] = [:]
        if let nodeId {
            for node in scene.ancestorPath(for: nodeId) {
                hierarchyPrefix.append(node.id)
                objectScripts[node.id] = node.script
                objectDescriptions[node.id] = "\(node.nodeType.rawValue) \"\(node.name)\""
            }
        }
        hierarchyPrefix.append(sceneId)
        objectScripts[sceneId] = scene.script
        objectDescriptions[sceneId] = "scene \"\(scene.name)\""
        hierarchyPrefix.append(partId)
        let context = ScriptDispatchContext(
            hierarchyPrefix: hierarchyPrefix,
            objectScripts: objectScripts,
            objectDescriptions: objectDescriptions
        )
        return (hierarchyPrefix.first ?? sceneId, context)
    }
}

/// Runs a sprite scene's HypeTalk headlessly: lifecycle and input
/// messages and fixed-step `frameUpdate`s, against the document only (no
/// SpriteKit). Scenes whose motion is scripted (grid movement, kinematic
/// platforming, projectiles) behave exactly as in the app, which makes
/// this the tool for testing game logic — by unit tests and by the AI's
/// `simulate_sprite_scene` tool. SpriteKit physics (gravity, collisions,
/// contacts) is **not** simulated.
public struct SpriteSceneSimulator: Sendable {
    public private(set) var document: HypeDocument
    public let spriteAreaId: UUID
    public let cardId: UUID
    /// Runtime errors raised by handlers, in order.
    public private(set) var errors: [ScriptError] = []
    /// Total simulated seconds.
    public private(set) var elapsed: Double = 0

    public init?(document: HypeDocument, spriteAreaName: String) {
        guard let part = document.parts.first(where: {
            $0.partType == .spriteArea && $0.name.caseInsensitiveCompare(spriteAreaName) == .orderedSame
        }), let cardId = part.cardId ?? document.sortedCards.first?.id else {
            return nil
        }
        self.document = document
        self.spriteAreaId = part.id
        self.cardId = cardId
    }

    public var areaSpec: SpriteAreaSpec? {
        document.parts.first(where: { $0.id == spriteAreaId })?.spriteAreaSpecModel
    }

    public var scene: SceneSpec? { areaSpec?.activeScene }

    public func node(named name: String) -> HypeNodeSpec? {
        scene?.node(named: name)
    }

    /// `x,y` of a node, or nil.
    public func position(of name: String) -> PointSpec? {
        node(named: name)?.position
    }

    public func global(_ name: String) -> String? {
        let key = name.lowercased()
        return document.scriptGlobals.first(where: { $0.key.lowercased() == key })?.value
    }

    /// Edit the active scene in place (tests use this to add helper
    /// handlers to the scene script).
    public mutating func updateScene(_ transform: (inout SceneSpec) -> Void) {
        guard let index = document.parts.firstIndex(where: { $0.id == spriteAreaId }),
              var areaSpec = document.parts[index].spriteAreaSpecModel,
              var scene = areaSpec.activeScene else { return }
        transform(&scene)
        areaSpec.setActiveScene(scene)
        document.parts[index].setSpriteAreaSpec(areaSpec)
    }

    /// Send one message to the active scene (or to a node in it).
    @discardableResult
    public mutating func send(
        _ message: String,
        params: [Value] = [],
        toNode nodeName: String? = nil,
        mouseX: Double = 0,
        mouseY: Double = 0
    ) async -> ExecutionResult? {
        guard let areaSpec, let entry = areaSpec.activeSceneEntry else { return nil }
        let nodeId = nodeName.flatMap { entry.scene.node(named: $0)?.id }
        let payload = SpriteScriptDispatch.context(
            partId: spriteAreaId,
            sceneId: entry.id,
            scene: entry.scene,
            nodeId: nodeId
        )
        let result = await MessageDispatcher().dispatchAsync(
            message: message,
            params: params,
            targetId: payload.targetId,
            document: document,
            currentCardId: cardId,
            mouseX: mouseX,
            mouseY: mouseY,
            scriptContext: payload.context
        )
        if let modified = result.modifiedDocument {
            document = modified
        }
        if let error = result.error {
            errors.append(error)
        }
        return result
    }

    /// Run `count` frameUpdates of `dt` seconds each. Stops early after a
    /// runtime error (like the app, which disables dispatch on error).
    /// Wall-clock budget for `runFrames`; nil = unlimited. The AI tool sets
    /// one so a pathological script can't stall the assistant.
    public var wallClockBudget: TimeInterval?
    /// True when the last `runFrames` stopped early on the wall-clock budget.
    public private(set) var stoppedOnBudget = false

    public mutating func runFrames(_ count: Int, dt: Double = 1.0 / 60) async {
        let started = Date()
        stoppedOnBudget = false
        for _ in 0..<max(0, count) {
            if let wallClockBudget, Date().timeIntervalSince(started) > wallClockBudget {
                stoppedOnBudget = true
                return
            }
            let before = errors.count
            await send("frameUpdate", params: [String(dt)])
            elapsed += dt
            if errors.count > before { return }
        }
    }

    /// Run frames while `keys` are held (via `SpriteKeyboardState`), then
    /// release them. Held-key state is process-global, so callers that
    /// run concurrently must serialize.
    public mutating func runFrames(_ count: Int, holding keys: [String], dt: Double = 1.0 / 60) async {
        for key in keys { SpriteKeyboardState.shared.press(key) }
        await runFrames(count, dt: dt)
        for key in keys { SpriteKeyboardState.shared.release(key) }
    }
}
