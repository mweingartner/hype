import Foundation

public typealias TargetSpriteEventHandler = @MainActor @Sendable (TargetSpriteEvent) async -> Bool

/// A device event carries IDs, never a captured document. Resolve the script
/// path against the runtime after any preceding handler has finished editing it.
public struct TargetSpriteEvent: Sendable {
    public let cardId: UUID
    let partId: UUID
    let sceneId: UUID
    let nodeId: UUID?
    let message: String
    let params: [String]
    let position: PointSpec
    var frameSteps: Int = 0
    var playback: SpritePlaybackState = .init()

    public func dispatch(in runtime: StackRuntime) async -> ExecutionResult? {
        let document = await runtime.currentDocument()
        guard !Task.isCancelled,
              let part = document.part(byId: partId), part.visible,
              let area = part.spriteAreaSpecModel, area.activeSceneEntry?.id == sceneId,
              let scene = area.activeScene else { return nil }
        if let nodeId, scene.node(id: nodeId) == nil { return ExecutionResult(status: .passed) }
        if frameSteps > 0 {
            return await runtime.dispatchSpriteFrames(
                frameSteps, partId: partId, sceneId: sceneId, cardId: cardId, position: position, playback: playback
            )
        }
        var route = ScriptDispatchContext.sprite(partId: partId, sceneId: sceneId, scene: scene, nodeId: nodeId)
        route.context.playback = playback
        route.context.presentedByScene = true
        return await runtime.dispatchAndWait(
            message, params: params, targetId: route.targetId, currentCardId: cardId,
            mouseX: position.x, mouseY: position.y, scriptContext: route.context
        )
    }
}
