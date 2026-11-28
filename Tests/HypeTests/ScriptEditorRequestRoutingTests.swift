import Foundation
import Testing
@testable import Hype
@testable import HypeCore

/// Regression tests for the multi-stack script editor mis-binding: every
/// open stack window observes `.openPartScriptEditor`, and before routing
/// the first observer to run opened the editor bound to *its* document —
/// with two stacks open, often not the stack that owns the part, so the
/// editor showed an empty script and a bare "Part" jump bar.
@Suite("ScriptEditorRequestRouting")
struct ScriptEditorRequestRoutingTests {

    private struct TwoStacks {
        var owner: HypeDocument
        var other: HypeDocument
        var partId: UUID
        var cardId: UUID
    }

    private func twoStacks() -> TwoStacks {
        var owner = HypeDocument.newDocument(name: "Conformance")
        let cardId = owner.sortedCards[0].id
        let part = Part(partType: .button, cardId: cardId, name: "Run All", left: 10, top: 10, width: 80, height: 24)
        owner.addPart(part)
        let other = HypeDocument.newDocument(name: "TesterStack")
        return TwoStacks(owner: owner, other: other, partId: part.id, cardId: cardId)
    }

    @Test("scoped part request is handled only by the named stack, even when another stack is key")
    func scopedRequestGoesToNamedStack() {
        let s = twoStacks()
        let info = ScriptEditorRequestRouting.userInfo(target: .part(s.partId), stackId: s.owner.stack.id)
        #expect(info[MenuCommandScoping.stackIdKey] as? UUID == s.owner.stack.id)
        #expect(info["partId"] as? UUID == s.partId)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.owner, isKeyDocument: false) == true)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.other, isKeyDocument: true) == false)
    }

    @Test("scoped stack-script request opens only the named stack's script")
    func scopedStackTargetGoesToNamedStack() {
        let s = twoStacks()
        let info = ScriptEditorRequestRouting.userInfo(target: .stack, stackId: s.other.stack.id)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.owner, isKeyDocument: true) == false)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.other, isKeyDocument: false) == true)
    }

    @Test("legacy unscoped part request goes to the stack that owns the part, not the key stack")
    func unscopedPartRequestGoesToOwner() {
        let s = twoStacks()
        let info: [AnyHashable: Any] = ["partId": s.partId, "target": ScriptTarget.part(s.partId)]
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.owner, isKeyDocument: false) == true)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.other, isKeyDocument: true) == false)
    }

    @Test("legacy unscoped card-id request goes to the owning stack")
    func unscopedCardRequestGoesToOwner() {
        let s = twoStacks()
        let info: [AnyHashable: Any] = ["cardId": s.cardId]
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.owner, isKeyDocument: false) == true)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.other, isKeyDocument: true) == false)
    }

    @Test("legacy unscoped request without an object target falls back to the key stack")
    func unscopedNonObjectRequestGoesToKeyStack() {
        let s = twoStacks()
        let info: [AnyHashable: Any] = ["target": ScriptTarget.stack]
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.owner, isKeyDocument: true) == true)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.other, isKeyDocument: false) == false)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: [:], document: s.other, isKeyDocument: false) == false)
    }

    @Test("sprite scene and node targets route by their container part")
    func spriteTargetsRouteByContainerPart() {
        let s = twoStacks()
        let scene = ScriptTarget.scene(partId: s.partId, sceneId: UUID())
        let node = ScriptTarget.node(partId: s.partId, nodeId: UUID())
        #expect(scene.isOwned(by: s.owner) == true)
        #expect(node.isOwned(by: s.other) == false)
        let info = ScriptEditorRequestRouting.userInfo(target: node, stackId: nil)
        #expect(info["partId"] as? UUID == s.partId)
        #expect(ScriptEditorRequestRouting.shouldHandle(userInfo: info, document: s.owner, isKeyDocument: false) == true)
    }

    @Test("editor window keys are per stack, except the app-global Hype script")
    func windowKeysArePerStack() {
        let a = UUID()
        let b = UUID()
        let partId = UUID()
        #expect(ScriptTarget.stack.windowKey(stackId: a) == "\(a.uuidString)/stack")
        #expect(ScriptTarget.stack.windowKey(stackId: a) != ScriptTarget.stack.windowKey(stackId: b))
        #expect(ScriptTarget.part(partId).windowKey(stackId: a) != ScriptTarget.part(partId).windowKey(stackId: b))
        #expect(ScriptTarget.hype.windowKey(stackId: a) == "hype")
        #expect(ScriptTarget.hype.windowKey(stackId: b) == "hype")
    }
}
