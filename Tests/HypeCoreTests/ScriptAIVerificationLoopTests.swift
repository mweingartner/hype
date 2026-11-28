import Testing
import Foundation
@testable import HypeCore

/// A scripted stand-in for the model: returns canned replies in order and
/// records every conversation it was sent.
private actor ScriptedModel {
    private var replies: [String]
    private(set) var conversations: [[OllamaMessage]] = []

    init(_ replies: [String]) { self.replies = replies }

    func respond(_ messages: [OllamaMessage]) throws -> String {
        conversations.append(messages)
        guard !replies.isEmpty else { return "" }
        return replies.removeFirst()
    }

    var callCount: Int { conversations.count }
}

private actor EventLog {
    private(set) var events: [ScriptAIVerificationEvent] = []
    func append(_ event: ScriptAIVerificationEvent) { events.append(event) }
}

private func fenced(_ script: String, tag: String = ScriptAIReplyParser.scriptFenceTag) -> String {
    "Here you go.\n\n```\(tag)\n\(script)\n```\n"
}

private let start: [OllamaMessage] = [
    OllamaMessage(role: "system", content: "sys"),
    OllamaMessage(role: "user", content: "request"),
]

private let brokenScript = """
    on mouseUp
      put 1 + into x
      beep
    end mouseUp
    """

private let goodScript = """
    on mouseUp
      put 1 into x
      beep
    end mouseUp
    """

@Suite("Script Editor AI — verify and fix loop")
struct ScriptAIVerificationLoopTests {

    // MARK: - Loop behavior

    @Test("a clean first draft is verified without asking for fixes")
    func cleanFirstDraft() async throws {
        let model = ScriptedModel([fenced(goodScript)])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "add a mouseUp handler",
            currentScript: "",
            respond: { try await model.respond($0) }
        )
        guard case .verified(let result) = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
        #expect(result.attempts == 1)
        #expect(result.script == goodScript)
        #expect(result.explanation == "Here you go.")
        #expect(await model.callCount == 1)
    }

    @Test("errors are sent back with line numbers and the next draft is re-checked")
    func errorsAreKickedBackUntilClean() async throws {
        let model = ScriptedModel([fenced(brokenScript), fenced(goodScript)])
        let log = EventLog()
        let outcome = try await ScriptAIVerificationLoop(maxAttempts: 5).run(
            conversation: start,
            request: "write a mouseUp handler",
            currentScript: "",
            respond: { try await model.respond($0) },
            progress: { await log.append($0) }
        )
        guard case .verified(let result) = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
        #expect(result.attempts == 2)
        #expect(result.script == goodScript)

        let conversations = await model.conversations
        #expect(conversations.count == 2)
        let second = conversations[1]
        // system, user, assistant (bad draft), user (feedback)
        #expect(second.map(\.role) == ["system", "user", "assistant", "user"])
        let feedback = second.last?.content ?? ""
        #expect(feedback.contains("Line 2:"))
        #expect(feedback.contains("2 | put 1 + into x"))
        #expect(feedback.contains("```\(ScriptAIReplyParser.scriptFenceTag)"))
        #expect(feedback.contains("COMPLETE corrected script"))

        let events = await log.events
        #expect(events.count == 1)
        if case .requestingFix(let attempt, let max, let problems)? = events.first {
            #expect(attempt == 1)
            #expect(max == 5)
            #expect(problems.count == 1)
            #expect(problems.first?.hasPrefix("Line 2:") == true)
        }
    }

    @Test("gives up after maxAttempts drafts and returns the last draft unverified")
    func givesUpAfterBudget() async throws {
        let model = ScriptedModel(Array(repeating: fenced(brokenScript), count: 10))
        let outcome = try await ScriptAIVerificationLoop(maxAttempts: 3).run(
            conversation: start,
            request: "write a mouseUp handler",
            currentScript: "",
            respond: { try await model.respond($0) }
        )
        guard case .unverified(let result) = outcome else {
            Issue.record("Expected unverified, got \(outcome)")
            return
        }
        #expect(result.attempts == 3)
        #expect(result.lastCheck.diagnostics.map(\.line) == [2])
        #expect(await model.callCount == 3)
    }

    @Test("a question's answer is not treated as a script")
    func questionIsAnswer() async throws {
        let reply = "Use `on mouseUp`.\n\n```hypetalk\non mouseUp\n  beep\nend mouseUp\n```"
        let model = ScriptedModel([reply])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "How do I make a button beep?",
            currentScript: "on openCard\nend openCard",
            respond: { try await model.respond($0) }
        )
        guard case .answer(let parsed) = outcome else {
            Issue.record("Expected answer, got \(outcome)")
            return
        }
        #expect(parsed.codeBlocks == ["on mouseUp\n  beep\nend mouseUp"])
        #expect(parsed.text.hasPrefix("Use `on mouseUp`."))
    }

    @Test("an imperative request accepts a plain ```hypetalk block as the script")
    func imperativeAcceptsPlainFence() async throws {
        let model = ScriptedModel([fenced(goodScript, tag: "hypetalk")])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "make the button beep",
            currentScript: "",
            respond: { try await model.respond($0) }
        )
        guard case .verified = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
    }

    @Test("handlers the reply omitted are kept, and the result is still verified")
    func omittedHandlersArePreserved() async throws {
        let current = """
            on openCard
              put empty into field "Score"
            end openCard

            on mouseUp
              beep
            end mouseUp
            """
        let reply = fenced("on mouseUp\n  put 2 into x\nend mouseUp")
        let model = ScriptedModel([reply])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "make mouseUp beep twice",
            currentScript: current,
            respond: { try await model.respond($0) }
        )
        guard case .verified(let result) = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
        #expect(result.preservedHandlers == ["openCard"])
        #expect(result.script.contains("put 2 into x"))
        #expect(result.script.contains("on openCard"))
        #expect(ScriptHandlerMerge.handlerNames(in: result.script) == ["mouseUp", "openCard"])
    }

    @Test("a removal request does not re-add the handler the user asked to delete")
    func removalRequestDropsHandler() async throws {
        let current = "on openCard\n  beep\nend openCard\n\non mouseUp\n  beep\nend mouseUp"
        let model = ScriptedModel([fenced("on mouseUp\n  beep\nend mouseUp")])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "remove the openCard handler",
            currentScript: current,
            respond: { try await model.respond($0) }
        )
        guard case .verified(let result) = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
        #expect(result.preservedHandlers.isEmpty)
        #expect(ScriptHandlerMerge.handlerNames(in: result.script) == ["mouseUp"])
    }

    @Test("bare-end mistakes are auto-repaired instead of costing a round trip")
    func autoFixRepairsBareEnd() async throws {
        let model = ScriptedModel([fenced("on mouseUp\n  beep\nend")])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "write mouseUp",
            currentScript: "",
            respond: { try await model.respond($0) }
        )
        guard case .verified(let result) = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
        #expect(result.attempts == 1)
        #expect(result.script.hasSuffix("end mouseUp"))
        #expect(result.appliedFixes == ["bare-end-named"])
    }

    @Test("the user's tree script request: parenthesized commands verify; a truncated handler is sent back")
    func treeScriptLoop() async throws {
        let truncated = HypeTalkSyntaxCheckerTests.treeScript
        let model = ScriptedModel([fenced(truncated), fenced(truncated + "\nend drawStar")])
        let outcome = try await ScriptAIVerificationLoop().run(
            conversation: start,
            request: "fix all errors in the script in place",
            currentScript: truncated,
            respond: { try await model.respond($0) }
        )
        guard case .verified(let result) = outcome else {
            Issue.record("Expected verified, got \(outcome)")
            return
        }
        #expect(result.attempts == 2)
        let feedback = await model.conversations[1].last?.content ?? ""
        #expect(feedback.contains("end drawStar"))
    }

    // MARK: - Reply parsing

    @Test("reply parser extracts the hypetalk-script block and the prose around it")
    func parsesScriptFence() {
        let reply = ScriptAIReplyParser.parse("Fixed it.\n```hypetalk-script\non mouseUp\n  beep\nend mouseUp\n```\nEnjoy.")
        #expect(reply.script == "on mouseUp\n  beep\nend mouseUp")
        #expect(reply.explanation.contains("Fixed it."))
        #expect(reply.explanation.contains("Enjoy."))
        #expect(!reply.explanation.contains("```"))
    }

    @Test("reply parser accepts a bare, prose-free script")
    func parsesBareScript() {
        let reply = ScriptAIReplyParser.parse("on mouseUp\n  beep\nend mouseUp")
        #expect(reply.script == "on mouseUp\n  beep\nend mouseUp")
    }

    @Test("reply parser treats prose as an answer and strips reasoning blocks")
    func parsesProse() {
        let reply = ScriptAIReplyParser.parse("<think>hmm</think>Use the beep command.")
        #expect(reply.script == nil)
        #expect(reply.candidateScript == nil)
        #expect(reply.text == "Use the beep command.")
    }

    // MARK: - Intent

    @Test("intent: imperatives and polite requests change the script; questions do not")
    func requestIntent() {
        #expect(ScriptAIRequestIntent.wantsScriptChange("draw a christmas tree"))
        #expect(ScriptAIRequestIntent.wantsScriptChange("fix all errors in the script in place"))
        #expect(ScriptAIRequestIntent.wantsScriptChange("Can you add sound?"))
        #expect(!ScriptAIRequestIntent.wantsScriptChange("How do I play a sound?"))
        #expect(!ScriptAIRequestIntent.wantsScriptChange("what does pass do"))
        #expect(ScriptAIRequestIntent.allowsHandlerRemoval("delete the idle handler"))
        #expect(!ScriptAIRequestIntent.allowsHandlerRemoval("make it faster"))
    }

    // MARK: - Draft checker

    @Test("draft checker flags non-HypeTalk code as a general issue")
    func draftCheckerFlagsJavaScript() {
        let check = ScriptDraftChecker.check("on mouseUp\n  console.log(\"hi\")\nend mouseUp")
        #expect(!check.isClean)
        #expect(check.generalIssues.contains { $0.contains("console.log(") })
    }
}
