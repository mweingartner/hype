import Foundation

/// Runs `HyperTalkConformanceCorpus` cases through the real message
/// dispatcher — the same path a button click takes — and builds the
/// interactive conformance deck.
public enum HyperTalkConformanceRunner {

    public struct Outcome: Sendable, Equatable {
        public let testCase: HyperTalkConformanceCase
        /// The text `runTest()` produced, or nil if the script failed.
        public let actual: String?
        /// Parse/runtime error, if any.
        public let error: String?

        /// CR, LF, and CRLF are all `return` in HypeTalk, so results are
        /// compared with line endings normalized.
        public var passed: Bool {
            guard error == nil, let actual else { return false }
            return HyperTalkConformanceRunner.normalizedLines(actual) == HyperTalkConformanceRunner.normalizedLines(testCase.expected)
        }
    }

    static func normalizedLines(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    /// Button handler that runs a case and writes the result into the card's
    /// "Out" field. In the deck it also grades the run against "Expected".
    static let runWrapper = """
        on mouseUp
          put empty into field "Out"
          put empty into field "Scratch"
          put runTest() into field "Out"
          if sameText(field "Out", field "Expected") then
            put "PASS" into field "Status"
          else
            put "FAIL" into field "Status"
          end if
        end mouseUp

        -- Exact comparison, line by line (CR and LF are both "return").
        function sameText a, b
          if the number of lines of a <> the number of lines of b then return false
          repeat with i = 1 to the number of lines of a
            put line i of a into x
            put line i of b into y
            if the length of x <> the length of y then return false
            repeat with c = 1 to the length of x
              if charToNum(char c of x) <> charToNum(char c of y) then return false
            end repeat
          end repeat
          return true
        end sameText
        """

    /// The complete script for a case's Run button.
    public static func buttonScript(for testCase: HyperTalkConformanceCase) -> String {
        testCase.script + "\n\n" + runWrapper
    }

    /// Run one case synchronously. Call on a thread with a large stack
    /// (deeply recursive cases); `runAll` takes care of that.
    public static func run(_ testCase: HyperTalkConformanceCase) -> Outcome {
        var document = HypeDocument.newDocument(name: "Conformance")
        let cardId = document.sortedCards[0].id
        addCaseParts(to: &document, cardId: cardId, testCase: testCase)
        // Two spare cards so navigation cases (`go card i`) have somewhere to go.
        _ = document.addCard()
        _ = document.addCard()
        guard let button = document.parts.first(where: { $0.cardId == cardId && $0.name == "Run" }) else {
            return Outcome(testCase: testCase, actual: nil, error: "Run button missing")
        }

        let diagnostics = HypeTalkSyntaxChecker.check(button.script)
        if let first = diagnostics.first {
            return Outcome(testCase: testCase, actual: nil, error: "Syntax: \(first.formatted)")
        }

        let result = MessageDispatcher().dispatch(
            message: "mouseUp",
            params: [],
            targetId: button.id,
            document: document,
            currentCardId: cardId
        )
        if result.status != .completed {
            let message = result.error.map { "\($0.message) (line \($0.line))" } ?? "status \(result.status)"
            return Outcome(testCase: testCase, actual: nil, error: message)
        }
        let out = result.modifiedDocument?.parts.first { $0.cardId == cardId && $0.name == "Out" }?.textContent
        return Outcome(testCase: testCase, actual: out ?? "", error: nil)
    }

    /// Run every case on an 8 MB-stack thread.
    public static func runAll(
        _ cases: [HyperTalkConformanceCase] = HyperTalkConformanceCorpus.cases
    ) async -> [Outcome] {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: cases.map(run))
            }
            thread.stackSize = 16 * 1024 * 1024
            thread.start()
        }
    }

    // MARK: - Deck

    /// Lay out one case's parts on `cardId`: title, script viewer, Run
    /// button, Expected / Out / Status fields, and a Scratch field.
    static func addCaseParts(to document: inout HypeDocument, cardId: UUID, testCase: HyperTalkConformanceCase) {
        func field(_ name: String, _ text: String, left: Double, top: Double, width: Double, height: Double, locked: Bool) -> Part {
            var part = Part(partType: .field, cardId: cardId, name: name, left: left, top: top, width: width, height: height)
            part.textContent = text
            part.lockText = locked
            return part
        }

        document.addPart(field("Title", "\(testCase.category): \(testCase.title)  [\(testCase.id)]",
                               left: 20, top: 12, width: 760, height: 28, locked: true))
        document.addPart(field("Source", testCase.script, left: 20, top: 48, width: 470, height: 470, locked: true))

        var run = Part(partType: .button, cardId: cardId, name: "Run", left: 510, top: 48, width: 120, height: 28)
        run.script = buttonScript(for: testCase)
        document.addPart(run)

        document.addPart(field("Status", "", left: 650, top: 48, width: 130, height: 28, locked: true))
        document.addPart(field("Expected", testCase.expected, left: 510, top: 100, width: 270, height: 130, locked: true))
        document.addPart(field("Out", "", left: 510, top: 250, width: 270, height: 130, locked: true))
        document.addPart(field("Scratch", "", left: 510, top: 400, width: 270, height: 118, locked: false))
    }

    /// The interactive deck: an index card with "Run All" and a summary,
    /// then one card per case.
    public static func makeDeck(
        _ cases: [HyperTalkConformanceCase] = HyperTalkConformanceCorpus.cases
    ) -> HypeDocument {
        var document = HypeDocument.newDocument(name: "HyperTalk Conformance Deck")
        let indexCard = document.sortedCards[0].id
        if let index = document.cards.firstIndex(where: { $0.id == indexCard }) {
            document.cards[index].name = "Index"
        }

        var intro = Part(partType: .field, cardId: indexCard, name: "Intro", left: 20, top: 12, width: 760, height: 90)
        intro.textContent = """
            HyperTalk Conformance Deck — \(cases.count) original test programs covering chunks, strings, \
            math and precedence, control flow, handlers and messages, sorting, and complete programs. \
            Each card has a Run button that executes the script and grades it against the expected result. \
            Run All visits every card and reports the totals below.
            """
        intro.lockText = true
        document.addPart(intro)

        var runAll = Part(partType: .button, cardId: indexCard, name: "Run All", left: 20, top: 112, width: 140, height: 30)
        runAll.script = """
            on mouseUp
              put 0 into passed
              put empty into failures
              put the number of cards into total
              lock screen
              repeat with i = 2 to total
                go to card i
                send "mouseUp" to button "Run"
                if field "Status" is "PASS" then
                  add 1 to passed
                else
                  put the short name of this card & return after failures
                end if
              end repeat
              go to card 1
              unlock screen
              put passed & " of " & (total - 1) & " passed" into field "Summary"
              put failures into field "Failures"
            end mouseUp
            """
        document.addPart(runAll)

        var summary = Part(partType: .field, cardId: indexCard, name: "Summary", left: 180, top: 112, width: 600, height: 30)
        summary.lockText = true
        document.addPart(summary)
        var failures = Part(partType: .field, cardId: indexCard, name: "Failures", left: 20, top: 156, width: 760, height: 360)
        failures.lockText = true
        document.addPart(failures)

        for testCase in cases {
            let card = document.addCard()
            if let index = document.cards.firstIndex(where: { $0.id == card.id }) {
                document.cards[index].name = testCase.id
            }
            addCaseParts(to: &document, cardId: card.id, testCase: testCase)
        }
        return document
    }
}
