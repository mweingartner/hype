import Testing
import AppKit
@testable import Hype
@testable import HypeCore

/// The per-sprite-area gameplay dispatch queue must run one dispatch at a
/// time, coalesce by key, and stay one-at-a-time when the queue is cleared
/// while a dispatch is still running (a scene rebuild or card change).
@MainActor
@Suite("Sprite dispatch queue")
struct SpriteDispatchQueueTests {

    private final class Recorder {
        var started: [String] = []
        var completions: [String: () -> Void] = [:]
    }

    private func enqueue(_ view: CardCanvasNSView, _ area: UUID, _ name: String, key: String? = nil, into recorder: Recorder) {
        view.enqueueSpriteDispatch(partId: area, coalesceKey: key) { done in
            recorder.started.append(name)
            recorder.completions[name] = { done() }
        }
    }

    @Test("dispatches run one at a time in order")
    func serial() {
        let view = CardCanvasNSView()
        let area = UUID()
        let recorder = Recorder()
        enqueue(view, area, "a", into: recorder)
        enqueue(view, area, "b", into: recorder)
        #expect(recorder.started == ["a"])
        recorder.completions["a"]?()
        #expect(recorder.started == ["a", "b"])
    }

    @Test("a waiting dispatch with the same coalesce key is dropped")
    func coalesces() {
        let view = CardCanvasNSView()
        let area = UUID()
        let recorder = Recorder()
        enqueue(view, area, "running", into: recorder)
        enqueue(view, area, "frame1", key: "frameUpdate", into: recorder)
        enqueue(view, area, "frame2", key: "frameUpdate", into: recorder)
        recorder.completions["running"]?()
        recorder.completions["frame1"]?()
        #expect(recorder.started == ["running", "frame1"])
    }

    @Test("completing twice is harmless")
    func completionIsIdempotent() {
        let view = CardCanvasNSView()
        let area = UUID()
        let recorder = Recorder()
        enqueue(view, area, "a", into: recorder)
        enqueue(view, area, "b", into: recorder)
        enqueue(view, area, "c", into: recorder)
        recorder.completions["a"]?()
        recorder.completions["a"]?()
        #expect(recorder.started == ["a", "b"])
    }

    @Test("clearing while a dispatch runs never lets two run at once")
    func clearWhileInFlight() {
        let view = CardCanvasNSView()
        let area = UUID()
        let recorder = Recorder()
        enqueue(view, area, "old", into: recorder)
        // Scene rebuilt / card changed while "old" is still running.
        view.clearSpriteDispatchQueue(partId: area)
        enqueue(view, area, "new", into: recorder)
        enqueue(view, area, "next", into: recorder)
        #expect(recorder.started == ["old", "new"])
        // The stale dispatch finishes: it must not release the queue that
        // "new" now owns, so "next" must keep waiting.
        recorder.completions["old"]?()
        #expect(recorder.started == ["old", "new"])
        recorder.completions["new"]?()
        #expect(recorder.started == ["old", "new", "next"])
    }
}
