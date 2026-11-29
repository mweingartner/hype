import Foundation
import SwiftUI
import Testing
@testable import Hype
@testable import HypeCore

/// Regression tests for the debug bridge's "active document" with several
/// stacks open. Any window that refreshed its state used to become the
/// automation registry's active stack, so a background stack could take
/// over the bridge from the focused one. `debug/openDocument` also
/// reported a headless copy while window-backed requests used another stack.
@MainActor
@Suite("Debug bridge active document")
struct DebugBridgeActiveDocumentTests {

    private func binding(for document: HypeDocument) -> Binding<HypeDocumentWrapper> {
        var wrapper = HypeDocumentWrapper()
        wrapper.document = document
        return .constant(wrapper)
    }

    private func upsert(_ registry: HypeAutomationRegistry, _ document: HypeDocument, makeActive: Bool) {
        registry.upsert(
            binding: binding(for: document),
            currentCardId: document.sortedCards.first?.id,
            selectedPartIds: [],
            currentTool: .browse,
            editingBackground: false,
            makeActive: makeActive
        )
    }

    @Test("a background stack refreshing its state does not become active")
    func backgroundUpsertDoesNotStealActive() {
        let registry = HypeAutomationRegistry()
        let focused = HypeDocument.newDocument(name: "Conformance")
        let background = HypeDocument.newDocument(name: "TesterStack")

        upsert(registry, focused, makeActive: true)
        upsert(registry, background, makeActive: false)

        #expect(registry.activeSessionStackId == focused.stack.id)
        #expect(registry.activeSession()?.document.stack.name == "Conformance")
        // The background stack is still registered for scoped requests.
        #expect(registry.session(stackId: background.stack.id)?.document.stack.name == "TesterStack")
    }

    @Test("focusing a stack makes it active")
    func markActiveFollowsFocus() {
        let registry = HypeAutomationRegistry()
        let first = HypeDocument.newDocument(name: "First")
        let second = HypeDocument.newDocument(name: "Second")
        upsert(registry, first, makeActive: true)
        upsert(registry, second, makeActive: false)

        registry.markActive(stackId: second.stack.id)

        #expect(registry.activeSession()?.document.stack.name == "Second")
    }

    @Test("the first registered stack becomes active even when not key")
    func firstRegistrationBecomesActive() {
        let registry = HypeAutomationRegistry()
        let only = HypeDocument.newDocument(name: "Only")
        upsert(registry, only, makeActive: false)
        #expect(registry.activeSessionStackId == only.stack.id)
    }

    @Test("closing the active stack hands active to a remaining one")
    func removingActiveFallsBack() {
        let registry = HypeAutomationRegistry()
        let a = HypeDocument.newDocument(name: "A")
        let b = HypeDocument.newDocument(name: "B")
        upsert(registry, a, makeActive: true)
        upsert(registry, b, makeActive: false)

        registry.remove(stackId: a.stack.id)

        #expect(registry.activeSessionStackId == b.stack.id)
    }

    @Test("package stack id is read from the manifest; flat files have none")
    func packageStackIdFromManifest() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DebugBridgeActiveDocumentTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let document = HypeDocument.newDocument(name: "Manifest Stack")
        let packageURL = directory.appendingPathComponent("Manifest.hype", isDirectory: true)
        try HypeSQLiteStackStore().save(document, toPackageAt: packageURL)
        #expect(HypeDebugServer.packageStackId(at: packageURL) == document.stack.id)

        let flatURL = directory.appendingPathComponent("Flat.hype")
        try Data("{}".utf8).write(to: flatURL)
        #expect(HypeDebugServer.packageStackId(at: flatURL) == nil)
    }
}
