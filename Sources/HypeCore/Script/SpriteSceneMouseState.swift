import Foundation

/// Shared state tracking the sprite currently under the mouse cursor
/// in the active sprite-area scene. Written by the view layer
/// (`CardCanvasView.spriteScene(_:didReceiveEvent:)` on every
/// `.mouseWithin`) and read by the interpreter's `the hoveredSprite`
/// / `the spriteUnderMouse` property evaluator.
///
/// Exists so AI-generated scripts asking "is the cursor over sprite
/// X?" can be answered with a single property read — without making
/// the AI invent unparseable grammar like `the name of node at
/// mouse location`. The property update path is:
///
///   HypeSKScene.mouseMoved
///     → CardCanvasView.spriteScene(... .mouseWithin(nodeId, pos))
///       → resolve nodeId → Hype node name
///       → SpriteSceneMouseState.shared.hoveredSprite = name
///
///   HypeTalk evaluate `the hoveredSprite`
///     → MainActor.run { SpriteSceneMouseState.shared.hoveredSprite }
///     → returns the sprite's name (or "" when no sprite is under the
///       cursor)
///
/// The state is global (one value per process), which is a simplification
/// that matches current usage — only one sprite-area scene is typically
/// under the cursor at a time. If that assumption ever breaks (multiple
/// overlapping sprite areas), this should be keyed by the owning
/// sprite-area part ID.
public final class SpriteSceneMouseState: @unchecked Sendable {

    public static let shared = SpriteSceneMouseState()

    private var _hoveredSprite: String = ""
    private let lock = NSLock()

    /// Name of the sprite currently under the mouse cursor in the
    /// active scene, or empty string when the cursor is over the
    /// scene background / outside any sprite. Reads and writes are
    /// serialised by an `NSLock` so cross-thread access (view-layer
    /// writes on main, interpreter reads from a background Task) is
    /// safe even without `@MainActor` isolation.
    public var hoveredSprite: String {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _hoveredSprite
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            _hoveredSprite = newValue
        }
    }

    private init() {}
}

/// Held-key state for arcade-style input polling.
///
/// SpriteKit scenes deliver `keyDown` / `keyUp` events (with OS
/// auto-repeat), which is the wrong primitive for continuous movement:
/// a game loop wants to ask "is the left arrow held right now?" every
/// frame. The view layer records browse-mode key presses here using the
/// same normalized names `the key` reports (`left`, `right`, `up`,
/// `down`, `space`, `return`, `escape`, `a`…); the interpreter answers
/// `keyIsDown("left")` and `the keysDown` from it.
///
/// Like `SpriteSceneMouseState` this is process-global (one key window
/// receives keys at a time) and lock-guarded so the interpreter can read
/// it off the main actor. The view layer clears it when the window
/// resigns key or leaves browse mode so keys can never stick.
public final class SpriteKeyboardState: @unchecked Sendable {

    public static let shared = SpriteKeyboardState()

    private var pressed: Set<String> = []
    private let lock = NSLock()

    /// Normalize a script- or event-supplied key name to the canonical
    /// form `the key` uses. Accepts common aliases so both humans and AI
    /// models land on the same key (`arrowleft`, `leftarrow`, `left
    /// arrow` → `left`; `spacebar`/" " → `space`; `esc` → `escape`).
    public static func canonicalName(_ raw: String) -> String {
        let trimmed = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if raw == " " { return "space" }
        let squashed = trimmed.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
        switch squashed {
        case "arrowleft", "leftarrow", "leftkey": return "left"
        case "arrowright", "rightarrow", "rightkey": return "right"
        case "arrowup", "uparrow", "upkey": return "up"
        case "arrowdown", "downarrow", "downkey": return "down"
        case "spacebar", "spacekey": return "space"
        case "esc": return "escape"
        case "enterkey": return "enter"
        case "returnkey": return "return"
        default: return squashed.isEmpty ? trimmed : squashed
        }
    }

    public func press(_ key: String) {
        let name = Self.canonicalName(key)
        guard !name.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        pressed.insert(name)
    }

    public func release(_ key: String) {
        let name = Self.canonicalName(key)
        lock.lock(); defer { lock.unlock() }
        pressed.remove(name)
    }

    public func releaseAll() {
        lock.lock(); defer { lock.unlock() }
        pressed.removeAll()
    }

    public func isDown(_ key: String) -> Bool {
        let name = Self.canonicalName(key)
        lock.lock(); defer { lock.unlock() }
        return pressed.contains(name)
    }

    /// Sorted, comma-separated list of held keys ("" when none).
    public var keysDown: String {
        lock.lock(); defer { lock.unlock() }
        return pressed.sorted().joined(separator: ",")
    }

    private init() {}
}
