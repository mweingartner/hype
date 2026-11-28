import Foundation
import Testing
@testable import HypeCore

/// Runs every case in `HyperTalkConformanceCorpus` through the real message
/// dispatcher and compares `runTest()`'s result exactly.
@Suite("HyperTalk conformance corpus", .serialized)
struct HyperTalkConformanceTests {

    @Test("corpus ids are unique and every case defines runTest")
    func corpusIsWellFormed() {
        let ids = HyperTalkConformanceCorpus.cases.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(HyperTalkConformanceCorpus.cases.count >= 60)
        for testCase in HyperTalkConformanceCorpus.cases {
            #expect(testCase.script.contains("function runTest"), "\(testCase.id) lacks runTest")
        }
    }

    @Test("every conformance case produces its expected result")
    func everyCasePasses() async {
        let outcomes = await HyperTalkConformanceRunner.runAll()
        for outcome in outcomes where !outcome.passed {
            Issue.record("""
                \(outcome.testCase.id) — \(outcome.testCase.title)
                  expected: \(outcome.testCase.expected.debugDescription)
                  actual:   \((outcome.actual ?? "nil").debugDescription)
                  error:    \(outcome.error ?? "none")
                """)
        }
        let passed = outcomes.filter(\.passed).count
        #expect(passed == outcomes.count, "\(passed) of \(outcomes.count) conformance cases passed")
    }

    @Test("Run All on the deck's index card visits every card and every case passes")
    func deckRunAllPasses() async {
        let deck = HyperTalkConformanceRunner.makeDeck()
        let indexCard = deck.sortedCards[0].id
        guard let runAll = deck.parts.first(where: { $0.name == "Run All" }) else {
            Issue.record("Run All button missing")
            return
        }
        let result = await runOnLargeStack {
            MessageDispatcher().dispatch(
                message: "mouseUp", params: [], targetId: runAll.id,
                document: deck, currentCardId: indexCard
            )
        }
        #expect(result.status == .completed, "Run All failed: \(result.error?.message ?? "nil")")
        let parts = result.modifiedDocument?.parts ?? []
        let count = HyperTalkConformanceCorpus.cases.count
        let summary = parts.first { $0.name == "Summary" }?.textContent
        #expect(summary == "\(count) of \(count) passed", "Summary: \(summary ?? "nil"); failures: \(parts.first { $0.name == "Failures" }?.textContent ?? "")")
        let statuses = parts.filter { $0.name == "Status" }.map(\.textContent)
        #expect(statuses.count == count)
        #expect(statuses.allSatisfy { $0 == "PASS" })
    }

    @Test("the conformance deck has an index card plus one card per case")
    func deckShape() {
        let deck = HyperTalkConformanceRunner.makeDeck()
        #expect(deck.cards.count == HyperTalkConformanceCorpus.cases.count + 1)
        let runButtons = deck.parts.filter { $0.partType == .button && $0.name == "Run" }
        #expect(runButtons.count == HyperTalkConformanceCorpus.cases.count)
        #expect(deck.parts.contains { $0.name == "Run All" })
        for button in runButtons + deck.parts.filter({ $0.name == "Run All" }) {
            #expect(HypeTalkSyntaxChecker.check(button.script).isEmpty, "\(button.name) script must parse")
        }
    }
}
