#if os(iOS) || os(macOS)
import SpriteKit
import SwiftUI

/// Keyboard controls belong to a single presented scene. The touch pad
/// sends the same messages as a physical keyboard, including release.
@MainActor
private final class SpriteKeys {
    weak var scene: TargetLiveSpriteScene?
    private(set) var down: Set<String> = []

    func set(_ key: String, pressed: Bool) {
        if pressed {
            guard down.insert(key).inserted else { return }
        } else {
            guard down.remove(key) != nil else { return }
        }
        scene?.keyChanged(key, pressed: pressed)
    }

    func release() {
        for key in down.sorted() { set(key, pressed: false) }
    }
}

@MainActor
struct TargetSpritePlayer: View {
    let model: TargetLiveSpriteView
    let usesKeyboard: Bool
    let area: CGSize
    let viewport: CGSize
    @Environment(\.scenePhase) private var phase
    @FocusState private var focused: Bool
    @State private var keys = SpriteKeys()
    @State private var expanded = false

    var body: some View {
        var view = model
        view.keys = keys
        // Use the letterbox for controls if possible. Reserve a strip only
        // while expanded, keeping the HUD and touch targets unobstructed.
        let side = area.width - viewport.width >= 196 && area.height >= 182
        let reserve = usesKeyboard && expanded && !side && area.height - viewport.height < 100
        let height = max(0, area.height - (reserve ? 50 : 0))
        let scale = min(1, height / max(1, viewport.height))
        return view
            .frame(width: viewport.width * scale, height: viewport.height * scale)
            .frame(width: area.width, height: height)
            .padding(.bottom, reserve ? 50 : 0)
            .focusable(usesKeyboard)
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(phases: [.down, .up]) { press in
                guard usesKeyboard, press.modifiers.intersection([.command, .control, .option]).isEmpty else { return .ignored }
                let key: String
                switch press.key {
                case .leftArrow: key = "left"
                case .rightArrow: key = "right"
                case .upArrow: key = "up"
                case .downArrow: key = "down"
                case .space: key = "space"
                case .return: key = "return"
                case .escape: key = "escape"
                case .tab: return .ignored
                default: key = press.characters.lowercased()
                }
                guard !key.isEmpty else { return .ignored }
                keys.set(key, pressed: press.phase == .down)
                return .handled
            }
            .onAppear { if usesKeyboard { focused = true } }
            .onChange(of: focused) { if !focused { keys.release() } }
            .onChange(of: phase) { if phase != .active { keys.release() } }
            .onChange(of: usesKeyboard) { if !usesKeyboard { keys.release() } }
            .overlay(alignment: .bottomTrailing) {
                if usesKeyboard {
                    let count = expanded ? (side ? 2 : 7) : 1
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: count), spacing: 0) {
                        if expanded {
                            ForEach(["left", "up", "down", "right", "space", "p"], id: \.self) { key in
                                SpritePadKey(key: key, keys: keys).frame(height: 44)
                            }
                        }
                        Button {
                            keys.release()
                            expanded.toggle()
                            focused = true
                        } label: {
                            Image(systemName: expanded ? "chevron.right" : "gamecontroller.fill")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(expanded ? "Hide game controls" : "Show game controls")
                    }
                    .frame(width: max(0, min(area.width - 6, CGFloat(count) * 46)))
                    .foregroundStyle(.white)
                    .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 14))
                    .padding(3)
                }
            }
    }
}

#if os(iOS)
/// Use touch edges instead of waiting for a drag recognizer. A short
/// direction change must still span real simulation time on iPad.
private struct SpritePadKey: UIViewRepresentable {
    let key: String
    let keys: SpriteKeys

    final class KeyButton: UIButton {
        var change: ((Bool) -> Void)?

        override var isHighlighted: Bool {
            didSet { backgroundColor = isHighlighted ? .systemBlue : .clear }
        }

        override func accessibilityActivate() -> Bool {
            change?(true)
            change?(false)
            return true
        }
    }

    func makeUIView(context: Context) -> KeyButton {
        let button = KeyButton(type: .custom)
        button.layer.cornerRadius = 10
        button.setTitleColor(.white, for: .normal)
        button.tintColor = .white
        button.accessibilityLabel = key.capitalized
        if key == "space" || key == "p" {
            button.setTitle(key.capitalized, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: key == "space" ? 12 : 16, weight: .semibold)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
        } else {
            button.setImage(UIImage(systemName: "arrow." + key), for: .normal)
        }
        button.change = { [weak keys, key] pressed in keys?.set(key, pressed: pressed) }
        button.addAction(UIAction { [weak button] _ in button?.change?(true) }, for: .touchDown)
        button.addAction(UIAction { [weak button] _ in button?.change?(false) },
                         for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return button
    }

    func updateUIView(_ button: KeyButton, context: Context) {}

    static func dismantleUIView(_ button: KeyButton, coordinator: ()) {
        button.change?(false)
    }
}
#else
private struct SpritePadKey: View {
    let key: String
    let keys: SpriteKeys
    @GestureState private var pressed = false

    var body: some View {
        Group {
            if key == "space" { Text("Space").font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65) }
            else if key == "p" { Text("P").bold() }
            else { Image(systemName: "arrow." + key) }
        }
        .frame(maxWidth: .infinity).frame(height: 44)
        .background(pressed ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        // A short touch can begin and end between SwiftUI redraws. Dispatch
        // both edges from gesture callbacks. State drives the highlight and
        // releases a cancelled gesture that received no onEnded callback.
        .gesture(DragGesture(minimumDistance: 0)
            .updating($pressed) { _, state, _ in state = true }
            .onChanged { _ in keys.set(key, pressed: true) }
            .onEnded { _ in keys.set(key, pressed: false) })
        .onChange(of: pressed) { if !pressed { keys.set(key, pressed: false) } }
        .onDisappear { keys.set(key, pressed: false) }
        .accessibilityElement()
        .accessibilityLabel(key.capitalized)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            keys.set(key, pressed: true)
            keys.set(key, pressed: false)
        }
    }
}

#endif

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
    fileprivate var keys: SpriteKeys? = nil

    private func update(_ view: SKView) {
        view.allowsTransparency = part.transparentBackground
        #if os(iOS)
        view.isOpaque = !part.transparentBackground
        view.accessibilityLabel = part.name.isEmpty ? "Sprite area" : part.name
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
    private var frameClock = SpriteFrameClock()

    func apply(_ next: TargetLiveSpriteView) {
        next.keys?.scene = self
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
        if spec.isPaused || !next.hasFrameHandler { frameClock = SpriteFrameClock() }
    }

    func start() {
        enqueue("sceneDidLoad")
        enqueue("openScene")
    }

    func stop() {
        stopped = true
        delivery?.cancel()
        pending.removeAll()
        model?.keys?.scene = nil
        model = nil
        physicsWorld.contactDelegate = nil
        isPaused = true
    }

    override func update(_ currentTime: TimeInterval) {
        guard !isPaused, model?.hasFrameHandler == true else { return }
        let steps = frameClock.advance(to: currentTime, busy: delivery != nil)
        if steps > 0 { enqueue("frameUpdate", steps: steps) }
    }

    func keyChanged(_ key: String, pressed: Bool) {
        guard model?.part.enabled == true else { return }
        enqueue(pressed ? "keyDown" : "keyUp", params: [key])
    }

    private func enqueue(_ message: String, nodeId: UUID? = nil, params: [String] = [], steps: Int = 0) {
        guard !stopped, let model else { return }
        var playback = SpritePlaybackState(heldKeys: model.keys?.down ?? [])
        if let registry = bridge?.registry { playback.capture(model.spec, registry: registry) }
        let event = TargetSpriteEvent(cardId: model.cardId, partId: model.part.id, sceneId: model.sceneId,
                                      nodeId: nodeId, message: message, params: params, position: pointer, frameSteps: steps, playback: playback)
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
