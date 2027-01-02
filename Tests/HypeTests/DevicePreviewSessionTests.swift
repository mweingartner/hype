import AppKit
import HypeCore
import SpriteKit
import SwiftUI
import Testing
@testable import Hype

@MainActor
@Suite("Device preview playback", .serialized)
struct DevicePreviewSessionTests {
    @Test func openingAnEditableSpriteStackDoesNotStartTheDesktopScene() {
        var source = HypeDocument.newDocument()
        source.stack.userLevel = HypeUserLevel.authoring.rawValue
        #expect(MainContentView.initialTool(for: source) == .browse)
        source.addPart(Part(partType: .spriteArea, backgroundId: source.cards[0].backgroundId, name: "Arena"))
        let tool = MainContentView.initialTool(for: source)
        #expect(tool == .select)
        #expect(!CardCanvasNSView.allowsRuntimeInteraction(currentTool: tool, runtimeModeEnabled: false))
        source.stack.runtimeModeEnabled = true
        #expect(MainContentView.initialTool(for: source) == .browse)
        source.stack.runtimeModeEnabled = false
        source.stack.userLevel = HypeUserLevel.browsing.rawValue
        #expect(MainContentView.initialTool(for: source) == .browse)
    }

    @Test func returningToCanvasDoesNotRewriteResolvedCoordinates() {
        var wrapper = HypeDocumentWrapper()
        let card = wrapper.document.cards[0].id
        var map = Part(partType: .map, cardId: card, name: "Map")
        map.mapCenterLat = 10
        map.mapCenterLon = 20
        wrapper.document.addPart(map)
        var writes = 0
        let binding = Binding(get: { wrapper }, set: { wrapper = $0; writes += 1 })
        let coordinator = CardCanvasView(
            document: binding, currentCardId: card, currentTool: .select,
            selectedPartIds: .constant([]), editingBackground: false
        ).makeCoordinator()
        coordinator.setPartMapCoordinate(id: map.id, lat: 10, lon: 20)
        #expect(writes == 0)
        coordinator.setPartMapCoordinate(id: map.id, lat: 10, lon: 21)
        #expect(writes == 1)
        #expect(wrapper.document.part(byId: map.id)?.mapCenterLon == 21)
    }

    @Test func runFromCurrentCardAndDiscardChanges() async throws {
        var source = HypeDocument.newDocument()
        source.scriptGlobals = ["editor": "private"]
        let first = source.cards[0].id
        let second = source.addCard(backgroundId: source.cards[0].backgroundId).id
        let log = Part(partType: .field, backgroundId: source.cards[0].backgroundId, name: "Log")
        var button = Part(partType: .button, cardId: second, name: "Return")
        button.script = "on mouseUp\n put \" click\" after field \"Log\"\n go to previous card\nend mouseUp"
        source.addPart(log)
        source.addPart(button)
        source.stack.script = "on openStack\n put \"stack\" into field \"Log\"\nend openStack"
        source.cards[0].script = "on openCard\n put \" first\" after field \"Log\"\nend openCard"
        source.cards[1].script = """
        on openCard
          put " second" after field "Log"
        end openCard
        on closeCard
          put " close" after field "Log"
        end closeCard
        """
        let player = DevicePreviewSession(document: source, cardId: second, dialogs: StubDialogProvider())
        #expect(!player.ready)
        #expect(player.document.scriptGlobals.isEmpty)
        #expect(player.document.stack.runtimeModeEnabled)
        await player.start()
        await player.start()
        #expect(player.cardId == second)
        #expect(player.document.part(byId: log.id)?.textContent == "stack second")
        await player.interact(with: button, on: second, edit: false, message: "mouseUp")
        #expect(player.cardId == first)
        #expect(player.document.part(byId: log.id)?.textContent == "stack second click close first")
        var edited = log
        edited.textContent = "typed"
        await player.interact(with: edited, on: first, edit: true, message: nil)
        await player.navigate(.next)
        #expect(player.document.part(byId: log.id)?.textContent == "typed second")
        player.stop()
        await player.interact(with: button, on: second, edit: false, message: "mouseUp")
        #expect(!player.ready)
        #expect(player.cardId == second)
        #expect(source.part(byId: log.id)?.textContent == "")
        #expect(source.scriptGlobals["editor"] == "private")
        let fresh = DevicePreviewSession(document: source, cardId: first, dialogs: StubDialogProvider())
        await fresh.start()
        #expect(fresh.document.part(byId: log.id)?.textContent == "stack first")
        fresh.stop()
    }

    @Test func scriptErrorsStopOnlyThePlayingCopy() async throws {
        var source = HypeDocument.newDocument()
        let card = source.cards[0].id
        source.addPart(Part(partType: .button, cardId: card, name: "Tap"))
        source.cards[0].script = "on openCard\n set the nosuchproperty of button 1 to 42\nend openCard"
        let player = DevicePreviewSession(document: source, cardId: card, dialogs: StubDialogProvider())
        await player.start()
        #expect(!player.ready)
        #expect(player.failure?.localizedCaseInsensitiveContains("nosuchproperty") == true)
        player.stop()
    }
}

extension DevicePreviewSessionTests {
    @Test func liveSceneSurvivesRotationAndHitTestsAtZoom() async throws {
        var source = HypeDocument.newDocument()
        let card = source.cards[0].id
        let log = Part(partType: .field, cardId: card, name: "log", left: 0, top: 0, width: 200, height: 30)
        source.addPart(log)
        var ball = HypeNodeSpec(name: "ball", nodeType: .sprite, position: PointSpec(x: 160, y: 100))
        ball.script = """
        on mouseUp
          put "/" & round(the mouseH) & "," & round(the mouseV) after field "log"
        end mouseUp
        """
        let scene = SceneSpec(size: SizeSpec(width: 320, height: 200), nodes: [ball], script: """
        on sceneDidLoad
          put "loaded" after field "log"
        end sceneDidLoad
        on openScene
          put "!" after field "log"
        end openScene
        """)
        var area = Part(partType: .spriteArea, cardId: card, name: "game", left: 40, top: 40, width: 320, height: 200)
        area.setSpriteAreaSpec(SpriteAreaSpec(scene: scene, fallbackSize: scene.size))
        source.addPart(area)
        let player = DevicePreviewSession(document: source, cardId: card, dialogs: StubDialogProvider())
        let portrait = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        let landscape = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-landscape"))
        let host = NSHostingView(rootView: DevicePlaybackViewport(session: player, profile: portrait, zoom: 1))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 500),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.orderBack(nil)
        defer { window.orderOut(nil); player.stop() }
        func findSpriteView(_ view: NSView) -> SKView? {
            if let sk = view as? SKView { return sk }
            for child in view.subviews {
                if let sk = findSpriteView(child) { return sk }
            }
            return nil
        }
        func text() -> String? { player.document.part(byId: log.id)?.textContent }
        for _ in 0..<100 where text() != "loaded!" { try await Task.sleep(for: .milliseconds(20)) }
        #expect(text() == "loaded!")
        let initial = try #require(findSpriteView(host)?.scene)
        host.rootView = DevicePlaybackViewport(session: player, profile: landscape, zoom: 0.5)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        let sk = try #require(findSpriteView(host))
        #expect(sk.scene === initial)
        let scroll = try #require(sk.enclosingScrollView)
        let target = try #require(scroll.documentView)
        let midpoint = target.convert(NSPoint(x: target.bounds.midX, y: target.bounds.midY), to: host)
        #expect(abs(midpoint.x - host.bounds.midX) < 1)
        #expect(abs(midpoint.y - host.bounds.midY) < 1)
        let center = sk.convert(NSPoint(x: sk.bounds.midX, y: sk.bounds.midY), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: center, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        for _ in 0..<100 where text() == "loaded!" { try await Task.sleep(for: .milliseconds(20)) }
        #expect(text() == "loaded!/160,100")
    }
}
