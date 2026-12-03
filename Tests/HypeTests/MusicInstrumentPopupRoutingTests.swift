import AppKit
import SwiftUI
import Testing
@testable import Hype
@testable import HypeCore

/// Regression coverage for the piano-keyboard / step-sequencer instrument
/// popup. The popup is a live `NSPopUpButton` hosted over a CG-rendered part,
/// so the canvas hit-test must hand clicks inside the popup's rect to AppKit
/// in browse mode — otherwise the menu never opens. Clicks on the keys, and
/// every click in edit mode, must keep routing to the canvas.
@MainActor
@Suite("Music instrument popup routing")
struct MusicInstrumentPopupRoutingTests {
    private final class CanvasState {
        var wrapper = HypeDocumentWrapper()
        var selectedPartIds: Set<UUID> = []

        init(document: HypeDocument) {
            wrapper.document = document
        }
    }

    private func keyboardFixture(
        tool: ToolName
    ) throws -> (CanvasState, UUID, CardCanvasView.Coordinator, CardCanvasNSView) {
        var document = HypeDocument.newDocument(name: "Instrument Popup")
        let cardId = try #require(document.sortedCards.first?.id)
        var keyboard = Part(
            partType: .pianoKeyboard,
            cardId: cardId,
            name: "Keys",
            left: 40,
            top: 60,
            width: 360,
            height: 160
        )
        keyboard.musicShowInstrument = true
        keyboard.musicInstrumentName = "Acoustic Grand Piano"
        document.addPart(keyboard)

        let state = CanvasState(document: document)
        let canvasView = CardCanvasView(
            document: Binding(
                get: { state.wrapper },
                set: { state.wrapper = $0 }
            ),
            currentCardId: cardId,
            currentTool: tool,
            selectedPartIds: Binding(
                get: { state.selectedPartIds },
                set: { state.selectedPartIds = $0 }
            ),
            editingBackground: false
        )
        let coordinator = CardCanvasView.Coordinator(parent: canvasView)
        let nsView = CardCanvasNSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        nsView.document = state.wrapper.document
        nsView.currentCardId = cardId
        nsView.currentTool = tool
        nsView.coordinator = coordinator
        coordinator.nsView = nsView
        nsView.updateMusicInstrumentPopupViews()
        return (state, keyboard.id, coordinator, nsView)
    }

    @Test("browse-mode click on the keyboard's instrument popup reaches the popup and changes the stored instrument")
    func browseModePopupReceivesClicksAndChangesInstrument() throws {
        let (state, keyboardId, coordinator, nsView) = try keyboardFixture(tool: .browse)
        let part = try #require(state.wrapper.document.parts.first { $0.id == keyboardId })
        let popupRect = MusicControlInteraction.musicInstrumentPopupRect(for: part)
        let popupCenter = NSPoint(x: popupRect.midX, y: popupRect.midY)

        let host = try #require(nsView.musicInstrumentPopupViews[keyboardId])
        #expect(host.frame == popupRect)

        let hit = nsView.hitTest(popupCenter)
        let popup = try #require(hit as? NSPopUpButton)
        #expect(popup.isDescendant(of: host))
        #expect(popup.titleOfSelectedItem == "Acoustic Grand Piano")
        let report = nsView.debugHitTestReport(at: popupCenter)
        #expect(report["canvasWillHandleEvent"] as? Bool == false)

        // Keys below the popup still belong to the canvas for note playback.
        let keyboardRect = MusicControlInteraction.keyboardRect(for: part)
        let keyHit = nsView.hitTest(NSPoint(x: keyboardRect.midX, y: keyboardRect.midY))
        #expect(keyHit === nsView)

        // Choosing an item the way AppKit does (select + send action) writes
        // the resolved instrument back to the part.
        let harpsichordIndex = popup.indexOfItem(withRepresentedObject: "Harpsichord")
        #expect(harpsichordIndex >= 0)
        popup.selectItem(at: harpsichordIndex)
        let sent = popup.sendAction(popup.action, to: popup.target)
        #expect(sent)

        let updated = try #require(state.wrapper.document.parts.first { $0.id == keyboardId })
        #expect(updated.musicInstrumentName == "Harpsichord")
        withExtendedLifetime(coordinator) {}
    }

    @Test("edit mode keeps instrument popup clicks on the canvas so the part is selected, not operated")
    func editModeDoesNotRouteToPopup() throws {
        let (state, keyboardId, coordinator, nsView) = try keyboardFixture(tool: .select)
        let part = try #require(state.wrapper.document.parts.first { $0.id == keyboardId })
        let popupRect = MusicControlInteraction.musicInstrumentPopupRect(for: part)

        #expect(nsView.musicInstrumentPopupViews.isEmpty)
        let hit = nsView.hitTest(NSPoint(x: popupRect.midX, y: popupRect.midY))
        #expect(hit === nsView)
        #expect(state.wrapper.document.parts.first { $0.id == keyboardId }?.musicInstrumentName == "Acoustic Grand Piano")
        withExtendedLifetime(coordinator) {}
    }
}
