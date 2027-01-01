import Foundation
import Testing
@testable import HypeCore

@Suite("Scripted sprite timing")
struct SpriteFrameTests {
    @Test("Same elapsed time at different refresh rates", arguments: [24, 30, 50, 60, 90, 120, 144])
    func refreshRate(hz: Int) {
        var clock = SpriteFrameClock()
        var ticks = 0
        for frame in 0...(hz * 10) {
            let time = 125_000 + Double(frame) / Double(hz)
            ticks += clock.advance(to: time, busy: false)
        }
        #expect(ticks == 600)
        #expect(Double(ticks) * SpriteFrameClock.interval == 10)
    }

    @Test func jitterAndBusyDelivery() {
        var clock = SpriteFrameClock()
        var total = 0
        for frame in 0...600 {
            let time = (Double(frame) + (frame.isMultiple(of: 2) ? 0 : 0.3)) / 60
            let busy = !frame.isMultiple(of: 5)
            let count = clock.advance(to: time, busy: busy)
            if busy { #expect(count == 0) }
            total += count
        }
        #expect(total == 600)
    }

    @Test func suspensionAndBoundedWork() {
        var clock = SpriteFrameClock()
        #expect(clock.advance(to: 1, busy: false) == 0)
        #expect(clock.advance(to: 1.4, busy: true) == 0)
        #expect(clock.advance(to: 1.45, busy: false) == SpriteFrameClock.maxSteps)
        #expect(clock.advance(to: 1.45, busy: false) == 0)
        #expect(clock.advance(to: 1.5, busy: true) == 0)
        #expect(clock.advance(to: 5, busy: false) == 0)
        #expect(clock.advance(to: 5.05, busy: false) == 3)
        #expect(clock.advance(to: 0, busy: false) == 0)
        #expect(clock.advance(to: .nan, busy: false) == 0)
        #expect(clock.advance(to: 10, busy: false) == 0)
    }

    private func fixture(_ script: String) -> (HypeDocument, TargetSpriteEvent) {
        var doc = HypeDocument.newDocument()
        let card = doc.cards[0].id
        let ball = HypeNodeSpec(name: "ball", nodeType: .shape, position: PointSpec(x: 10, y: 20))
        let scene = SceneSpec(name: "main", nodes: [ball], script: script)
        var area = Part(partType: .spriteArea, cardId: card, name: "game")
        let spec = SpriteAreaSpec(scene: scene, fallbackSize: scene.size)
        area.setSpriteAreaSpec(spec)
        doc.addPart(area)
        doc.addPart(Part(partType: .field, cardId: card, name: "log"))
        let event = TargetSpriteEvent(
            cardId: card, partId: area.id, sceneId: spec.activeSceneID, nodeId: nil,
            message: "frameUpdate", params: [], position: PointSpec(x: 3, y: 4), frameSteps: 4
        )
        return (doc, event)
    }

    @Test func existingScriptsAndElapsedSeconds() async throws {
        let (doc, event) = fixture("""
            on frameUpdate dt
              global elapsed
              add dt to elapsed
              put the loc of shape "ball" into p
              set the loc of shape "ball" to (item 1 of p + 1) & "," & the mouseV
              pass frameUpdate
            end frameUpdate
            """)
        var source = doc
        // Card shapes and scene shapes share the same object keyword.
        source.parts.insert(Part(partType: .shape, cardId: event.cardId, name: "ball", left: 101, top: 102), at: 0)
        source.cards[0].script = "on frameUpdate\n put \".\" after field \"log\"\nend frameUpdate"
        let runtime = StackRuntime(document: source, configuration: .init(), notificationCenter: NotificationCenter())
        for _ in 0..<15 {
            let result = await event.dispatch(in: runtime)
            #expect(result?.status == .completed)
        }
        let result = await runtime.currentDocument()
        let scene = try #require(result.part(byId: event.partId)?.activeSceneSpec)
        #expect(scene.node(named: "ball")?.position == PointSpec(x: 70, y: 4))
        #expect(result.parts.first?.left == 101)
        #expect(result.parts.last?.textContent == String(repeating: ".", count: 60))
        let elapsed = try #require(Double(result.scriptGlobals["elapsed"] ?? ""))
        #expect(abs(1 - elapsed) < 0.00001)
        #expect(doc.parts[0].activeSceneSpec?.nodes.first?.position == PointSpec(x: 10, y: 20))
        await runtime.shutdown()
    }

    @Test func pauseStopsRemainingSteps() async throws {
        let (doc, event) = fixture("""
            on frameUpdate
              put "!" after field "log"
              set the paused of scene "main" to true
            end frameUpdate
            """)
        let runtime = StackRuntime(document: doc, configuration: .init(), notificationCenter: NotificationCenter())
        _ = await event.dispatch(in: runtime)
        _ = await event.dispatch(in: runtime)
        let result = await runtime.currentDocument()
        #expect(result.parts.last?.textContent == "!")
        #expect(result.parts[0].activeSceneSpec?.isPaused == true)
        await runtime.shutdown()
    }

    @Test func explicitSendKeepsItsArguments() async throws {
        let (doc, event) = fixture("on frameUpdate dt\n put dt after field \"log\"\nend frameUpdate")
        let runtime = StackRuntime(document: doc, configuration: .init(), notificationCenter: NotificationCenter())
        let message = TargetSpriteEvent(
            cardId: event.cardId, partId: event.partId, sceneId: event.sceneId, nodeId: nil,
            message: "frameUpdate", params: ["0.4"], position: PointSpec()
        )
        let result = await message.dispatch(in: runtime)
        #expect(result?.modifiedDocument?.parts.last?.textContent == "0.4")
        await runtime.shutdown()
    }

    @Test func navigationEndsBatch() async throws {
        var (doc, event) = fixture("on frameUpdate\n put \"!\" after field \"log\"\n go next card\nend frameUpdate")
        let next = doc.addCard(backgroundId: doc.cards[0].backgroundId)
        let runtime = StackRuntime(document: doc, configuration: .init(), notificationCenter: NotificationCenter())
        let result = await event.dispatch(in: runtime)
        #expect(result?.navigationTarget == next.id)
        #expect(result?.modifiedDocument?.parts.last?.textContent == "!")
        await runtime.shutdown()
    }
}
