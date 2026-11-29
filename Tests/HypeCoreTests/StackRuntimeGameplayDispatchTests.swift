import Foundation
import Testing
@testable import HypeCore

/// Sprite gameplay dispatches run every frame. These tests pin the
/// runtime options that keep them cheap: no mid-handler progressive
/// publishes, no redundant end-of-dispatch re-publish, read-only runtime
/// lookups that never replace the running document, and the merge fast
/// path when nothing else touched the document.
@Suite("Stack runtime — gameplay dispatch options", .serialized)
struct StackRuntimeGameplayDispatchTests {

    private final class PublishCounter: @unchecked Sendable {
        private let stackId: UUID
        private let lock = NSLock()
        private var observer: NSObjectProtocol?
        private var count = 0

        init(stackId: UUID) {
            self.stackId = stackId
            observer = NotificationCenter.default.addObserver(
                forName: .stackRuntimeDocumentDidChange, object: nil, queue: nil
            ) { [weak self] note in
                guard let self, (note.userInfo?["stackId"] as? UUID) == self.stackId else { return }
                self.lock.lock(); self.count += 1; self.lock.unlock()
            }
        }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

        var value: Int { lock.lock(); defer { lock.unlock() }; return count }
    }

    /// A button that makes three visible changes (each one normally
    /// triggers a progressive publish).
    private func makeDocument() -> (HypeDocument, UUID, UUID, UUID) {
        var doc = HypeDocument.newDocument(name: "gameplay-dispatch")
        let cardId = doc.cards[0].id
        var button = Part(partType: .button, cardId: cardId, name: "Runner")
        button.script = """
        on mouseUp
          put "1" into field "out"
          put "2" into field "out"
          put "3" into field "out"
        end mouseUp
        """
        doc.addPart(button)
        let field = Part(partType: .field, cardId: cardId, name: "out")
        doc.addPart(field)
        return (doc, cardId, button.id, field.id)
    }

    private func configuration() -> StackRuntimeConfiguration {
        StackRuntimeConfiguration(
            permissionStore: UserDefaultsNetworkPermissionStore(
                defaults: UserDefaults(suiteName: "StackRuntimeGameplayDispatchTests.\(UUID().uuidString)")!
            )
        )
    }

    /// Let main-queue notification deliveries drain.
    private func drainMain() async {
        for _ in 0..<5 {
            await MainActor.run {}
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    @Test("default dispatches publish progressively and at the end")
    func defaultDispatchPublishes() async {
        let (doc, cardId, buttonId, fieldId) = makeDocument()
        let counter = PublishCounter(stackId: doc.stack.id)
        let runtime = await StackRuntimeRegistry.shared.runtime(for: doc, configuration: configuration())
        let result = await runtime.dispatchAndWait("mouseUp", params: [], targetId: buttonId, currentCardId: cardId)
        await drainMain()
        await StackRuntimeRegistry.shared.shutdown(stackID: doc.stack.id)
        #expect(result.modifiedDocument?.parts.first { $0.id == fieldId }?.textContent == "3")
        #expect(counter.value >= 2, "progressive + final publishes expected, got \(counter.value)")
    }

    @Test("gameplay dispatches publish nothing; the result still carries every change")
    func gameplayDispatchIsSilent() async {
        let (doc, cardId, buttonId, fieldId) = makeDocument()
        let counter = PublishCounter(stackId: doc.stack.id)
        let runtime = await StackRuntimeRegistry.shared.runtime(for: doc, configuration: configuration())
        let result = await runtime.dispatchAndWait(
            "mouseUp", params: [], targetId: buttonId, currentCardId: cardId,
            publishesDocumentChange: false, progressivePublish: false
        )
        await drainMain()
        let runtimeDocument = await runtime.currentDocument()
        await StackRuntimeRegistry.shared.shutdown(stackID: doc.stack.id)
        #expect(result.status == .completed)
        #expect(result.modifiedDocument?.parts.first { $0.id == fieldId }?.textContent == "3")
        #expect(runtimeDocument.parts.first { $0.id == fieldId }?.textContent == "3")
        #expect(counter.value == 0, "gameplay dispatch must not publish, got \(counter.value)")
    }

    @Test("progressive publishing resumes for the next default dispatch")
    func progressiveFlagIsPerDispatch() async {
        let (doc, cardId, buttonId, _) = makeDocument()
        let counter = PublishCounter(stackId: doc.stack.id)
        let runtime = await StackRuntimeRegistry.shared.runtime(for: doc, configuration: configuration())
        _ = await runtime.dispatchAndWait(
            "mouseUp", params: [], targetId: buttonId, currentCardId: cardId,
            publishesDocumentChange: false, progressivePublish: false
        )
        await drainMain()
        #expect(counter.value == 0)
        _ = await runtime.dispatchAndWait("mouseUp", params: [], targetId: buttonId, currentCardId: cardId)
        await drainMain()
        await StackRuntimeRegistry.shared.shutdown(stackID: doc.stack.id)
        #expect(counter.value >= 2)
    }

    @Test("existingRuntime never replaces the runtime's document")
    func existingRuntimeIsReadOnly() async {
        let (doc, cardId, buttonId, fieldId) = makeDocument()
        let runtime = await StackRuntimeRegistry.shared.runtime(for: doc, configuration: configuration())
        _ = await runtime.dispatchAndWait("mouseUp", params: [], targetId: buttonId, currentCardId: cardId)
        let found = await StackRuntimeRegistry.shared.existingRuntime(stackID: doc.stack.id)
        #expect(found === runtime)
        // The runtime still holds the dispatch result, not the stale input.
        let current = await runtime.currentDocument()
        #expect(current.parts.first { $0.id == fieldId }?.textContent == "3")
        #expect(await StackRuntimeRegistry.shared.existingRuntime(stackID: UUID()) == nil)
        await StackRuntimeRegistry.shared.shutdown(stackID: doc.stack.id)
    }

    @Test("an authoring sync during a gameplay dispatch is merged, not discarded")
    func concurrentSyncStillMerges() async {
        let (initialDoc, cardId, buttonId, fieldId) = makeDocument()
        var doc = initialDoc
        doc.updatePart(id: buttonId) {
            $0.script = """
            on mouseUp
              global gResult
              wait 0.2 seconds
              put "runtime" into gResult
            end mouseUp
            """
        }
        let runtime = await StackRuntimeRegistry.shared.runtime(for: doc, configuration: configuration())
        let dispatchCardId = cardId
        let dispatchButtonId = buttonId
        let pending = Task {
            await runtime.dispatchAndWait(
                "mouseUp", params: [], targetId: dispatchButtonId, currentCardId: dispatchCardId,
                publishesDocumentChange: false, progressivePublish: false
            )
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        // An authoring edit lands while the handler waits: a new part.
        var edited = doc
        let added = Part(partType: .field, cardId: cardId, name: "addedWhileRunning")
        edited.addPart(added)
        await runtime.syncDocument(edited)
        let final = await pending.value
        await StackRuntimeRegistry.shared.shutdown(stackID: doc.stack.id)
        let merged = final.modifiedDocument
        #expect(merged?.scriptGlobals["gresult"] == "runtime")
        #expect(merged?.parts.first { $0.id == fieldId } != nil)
        #expect(merged?.parts.contains { $0.id == added.id } == true, "the authoring-only part is preserved by the merge")
    }
}
