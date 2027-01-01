#if os(iOS) || os(macOS)
import SpriteKit
import SwiftUI

/// The representable is keyed by card and active scene. A resize or a
/// document edit updates this same SKView, including during rotation.
@MainActor
struct TargetLiveSpriteView {
    let cardId: UUID
    let part: Part
    let sceneId: UUID
    let spec: SceneSpec
    let repository: AssetRepository
    let hasFrameHandler: Bool
    let dispatch: TargetSpriteEventHandler

    private func update(_ view: SKView) {
        view.allowsTransparency = part.transparentBackground
        #if os(iOS)
        view.isOpaque = !part.transparentBackground
        #else
        view.setAccessibilityLabel(part.name)
        #endif
        view.showsFPS = spec.showsFPS
        view.showsNodeCount = spec.showsNodeCount
        view.showsPhysics = spec.showsPhysics
        if let scene = view.scene as? TargetLiveSpriteScene {
            scene.apply(self)
        } else {
            let scene = TargetLiveSpriteScene(size: CGSize(width: spec.size.width, height: spec.size.height))
            scene.apply(self)
            view.presentScene(scene)
            scene.start()
        }
    }

    private static func detach(_ view: SKView) {
        (view.scene as? TargetLiveSpriteScene)?.stop()
        view.presentScene(nil)
    }
}

#if os(macOS)
extension TargetLiveSpriteView: NSViewRepresentable {
    func makeNSView(context: Context) -> SKView {
        let view = SKView()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        return view
    }

    func updateNSView(_ view: SKView, context: Context) { update(view) }
    static func dismantleNSView(_ view: SKView, coordinator: ()) { detach(view) }
}
#else
extension TargetLiveSpriteView: UIViewRepresentable {
    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.isAccessibilityElement = true
        return view
    }

    func updateUIView(_ view: SKView, context: Context) { update(view) }
    static func dismantleUIView(_ view: SKView, coordinator: ()) { detach(view) }
}
#endif

@MainActor
private final class TargetLiveSpriteScene: SKScene, SKPhysicsContactDelegate {
    private var bridge: SceneBridge?
    private var model: TargetLiveSpriteView?
    private var pending: [TargetSpriteEvent] = []
    private var delivery: Task<Void, Never>?
    private var stopped = false
    private var pointer = PointSpec()
    private var lastUpdate: TimeInterval?

    func apply(_ next: TargetLiveSpriteView) {
        let previous = model
        model = next
        guard previous?.part.sceneSpec != next.part.sceneSpec ||
              previous?.part.transparentBackground != next.part.transparentBackground else { return }
        let spec = next.spec
        if let bridge, previous?.spec.size == spec.size, previous?.spec.scaleMode == spec.scaleMode {
            if bridge.applyLiveUpdates(spec: spec, previousSpec: previous?.spec, to: self, repository: next.repository) {
                bridge.apply(spec: spec, to: self, repository: next.repository)
            }
        } else {
            size = CGSize(width: spec.size.width, height: spec.size.height)
            let bridge = SceneBridge(sceneHeight: spec.size.height)
            self.bridge = bridge
            bridge.onActionFinished = { [weak self] _, nodeId, name in
                self?.enqueue("actionFinished", nodeId: nodeId, params: [name])
            }
            physicsWorld.contactDelegate = self
            bridge.apply(spec: spec, to: self, repository: next.repository)
        }
        if next.part.transparentBackground { backgroundColor = .clear }
        if spec.isPaused { lastUpdate = nil }
    }

    func start() {
        enqueue("sceneDidLoad")
        enqueue("openScene")
    }

    func stop() {
        stopped = true
        delivery?.cancel()
        pending.removeAll()
        model = nil
        physicsWorld.contactDelegate = nil
        isPaused = true
    }

    /// Serialize load, input and frame handlers. Skip busy display ticks
    /// instead of queuing a growing backlog behind slow scripts.
    override func update(_ currentTime: TimeInterval) {
        guard !isPaused, model?.hasFrameHandler == true, delivery == nil else { return }
        let dt = currentTime - (lastUpdate ?? currentTime)
        lastUpdate = currentTime
        enqueue("frameUpdate", params: [String(dt)])
    }

    private func enqueue(_ message: String, nodeId: UUID? = nil, params: [String] = []) {
        guard !stopped, let model else { return }
        let event = TargetSpriteEvent(cardId: model.cardId, partId: model.part.id, sceneId: model.sceneId,
                                      nodeId: nodeId, message: message, params: params, position: pointer)
        if message == "mouseDragged", pending.last?.message == message { pending.removeLast() }
        pending.append(event)
        guard delivery == nil else { return }
        let dispatch = model.dispatch
        delivery = Task { [weak self] in
            guard let self else { return }
            defer { self.delivery = nil }
            while !self.pending.isEmpty && !Task.isCancelled {
                let event = self.pending.removeFirst()
                guard await dispatch(event) else {
                    self.stop()
                    return
                }
            }
        }
    }

    private func handlePointer(at point: CGPoint, message: String) {
        guard let model, model.part.enabled else { return }
        pointer = CoordinateConverter(sceneHeight: model.spec.size.height).toHype(PointSpec(x: point.x, y: point.y))
        for hit in nodes(at: point) {
            var candidate: SKNode? = hit
            while let node = candidate {
                if let id = bridge?.registry.id(for: node) {
                    enqueue(message, nodeId: id)
                    return
                }
                candidate = node.parent
            }
        }
        enqueue(message)
    }

    #if os(macOS)
    override func mouseDown(with event: NSEvent) {
        handlePointer(at: event.location(in: self), message: "mouseDown")
    }

    override func mouseDragged(with event: NSEvent) {
        handlePointer(at: event.location(in: self), message: "mouseDragged")
    }

    override func mouseUp(with event: NSEvent) {
        handlePointer(at: event.location(in: self), message: "mouseUp")
    }
    #else
    private func touch(_ touches: Set<UITouch>, message: String) {
        guard let touch = touches.first else { return }
        handlePointer(at: touch.location(in: self), message: message)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touch(touches, message: "mouseDown")
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        touch(touches, message: "mouseDragged")
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        touch(touches, message: "mouseUp")
    }

    #endif

    nonisolated func didBegin(_ contact: SKPhysicsContact) { sendContact(contact, "beginContact") }
    nonisolated func didEnd(_ contact: SKPhysicsContact) { sendContact(contact, "endContact") }

    nonisolated private func sendContact(_ contact: SKPhysicsContact, _ message: String) {
        guard let a = contact.bodyA.node, let b = contact.bodyB.node else { return }
        Task { @MainActor [weak self] in
            guard let self, let registry = bridge?.registry,
                  let first = registry.id(for: a), let second = registry.id(for: b) else { return }
            enqueue(message, nodeId: first, params: [b.name ?? ""])
            if first != second { enqueue(message, nodeId: second, params: [a.name ?? ""]) }
        }
    }
}
#endif
