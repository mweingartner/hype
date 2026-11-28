import Foundation

// MARK: - Reply parsing

/// A Script Editor AI reply split into the script it proposes (if any) and
/// the surrounding prose.
public struct ScriptAIReply: Sendable, Equatable {
    /// A complete replacement script, explicitly marked by the model with a
    /// ```hypetalk-script fence (or sent as a bare, prose-free script).
    public let script: String?
    /// A script found in an ordinary ```hypetalk fence that contains at least
    /// one complete handler. Used only when the user's request asked for a
    /// change — a question's example code must never overwrite the editor.
    public let candidateScript: String?
    /// Prose outside the script block (may be empty).
    public let explanation: String
    /// Every fenced code block's contents, in order (for "Insert snippet").
    public let codeBlocks: [String]
    /// The whole reply (reasoning blocks removed), for displaying answers.
    public let text: String

    public init(script: String?, candidateScript: String?, explanation: String, codeBlocks: [String], text: String) {
        self.script = script
        self.candidateScript = candidateScript
        self.explanation = explanation
        self.codeBlocks = codeBlocks
        self.text = text
    }
}

public enum ScriptAIReplyParser {
    /// Fence info string the Script Editor AI is told to use for the
    /// complete, editor-ready script.
    public static let scriptFenceTag = "hypetalk-script"

    public static func parse(_ rawText: String) -> ScriptAIReply {
        let text = stripThinking(rawText)
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let blocks = fencedBlocks(in: text)

        if let marked = blocks.last(where: { $0.tag == scriptFenceTag }) {
            return ScriptAIReply(
                script: marked.body,
                candidateScript: nil,
                explanation: removing(marked, from: text),
                codeBlocks: blocks.map(\.body),
                text: trimmedText
            )
        }

        if blocks.isEmpty {
            // Some models ignore the fence instruction and reply with the
            // bare script. Accept it only when it reads as code from its
            // first line (handler, comment, or global) — never prose.
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if looksLikeBareScript(trimmed) {
                return ScriptAIReply(script: trimmed, candidateScript: nil, explanation: "", codeBlocks: [], text: trimmedText)
            }
            return ScriptAIReply(script: nil, candidateScript: nil, explanation: trimmed, codeBlocks: [], text: trimmedText)
        }

        let scriptLike = blocks.filter { ["", "hypetalk", "hypertalk", "hype", "applescript"].contains($0.tag) }
        let candidate = scriptLike.count == 1 && containsCompleteHandler(scriptLike[0].body)
            ? scriptLike[0]
            : nil
        return ScriptAIReply(
            script: nil,
            candidateScript: candidate?.body,
            explanation: candidate.map { removing($0, from: text) } ?? trimmedText,
            codeBlocks: blocks.map(\.body),
            text: trimmedText
        )
    }

    // MARK: Helpers

    struct FencedBlock: Equatable {
        let tag: String
        let body: String
        let range: Range<String.Index>
    }

    static func fencedBlocks(in text: String) -> [FencedBlock] {
        guard let regex = try? NSRegularExpression(
            pattern: "```[ \\t]*([A-Za-z0-9_+-]*)[^\\n]*\\n(.*?)\\n?[ \\t]*```",
            options: [.dotMatchesLineSeparators]
        ) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let tag = ns.substring(with: match.range(at: 1)).lowercased()
            let body = ns.substring(with: match.range(at: 2))
            return FencedBlock(tag: tag, body: body.trimmingCharacters(in: .newlines), range: range)
        }
    }

    private static func removing(_ block: FencedBlock, from text: String) -> String {
        var copy = text
        copy.removeSubrange(block.range)
        return copy.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripThinking(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "<think>.*?</think>",
            options: [.dotMatchesLineSeparators, .caseInsensitive]
        ) else { return text }
        let ns = text as NSString
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: "")
    }

    static func looksLikeBareScript(_ text: String) -> Bool {
        guard let first = text.split(separator: "\n").first?
            .trimmingCharacters(in: .whitespaces).lowercased() else { return false }
        let opensAsCode = first.hasPrefix("on ") || first.hasPrefix("function ")
            || first.hasPrefix("--") || first.hasPrefix("global ")
        return opensAsCode && containsCompleteHandler(text)
    }

    static func containsCompleteHandler(_ text: String) -> Bool {
        let outline = HypeTalkSyntaxChecker.Outline(lines: text.components(separatedBy: "\n"))
        return outline.segments.contains { !$0.isUnclosed }
    }
}

// MARK: - Request intent

public enum ScriptAIRequestIntent {
    /// True when the user's request asks the AI to produce or change the
    /// script (as opposed to asking a question about it). Polite requests
    /// ("can you…", "please…") and plain imperatives ("draw a tree") count;
    /// questions ("how do I…", "what does…") do not.
    public static func wantsScriptChange(_ request: String) -> Bool {
        let lower = request.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        let polite = ["can you", "could you", "would you", "will you", "please", "pls ", "i want", "i need", "let's", "lets "]
        if polite.contains(where: { lower.hasPrefix($0) || lower.contains(" \($0)") }) {
            return true
        }
        let questionStarts = [
            "how ", "what ", "why ", "when ", "where ", "which ", "who ",
            "is ", "are ", "does ", "do ", "did ", "should ", "explain", "describe", "tell me",
        ]
        if questionStarts.contains(where: { lower.hasPrefix($0) }) {
            return false
        }
        return true
    }

    /// True when the request plausibly asks for handlers to go away, so the
    /// verifier must not re-add handlers the reply omitted.
    public static func allowsHandlerRemoval(_ request: String) -> Bool {
        let lower = request.lowercased()
        let words = [
            "remove", "delete", "drop", "rename", "rewrite", "replace", "start over",
            "from scratch", "only", "merge", "combine", "consolidate", "simplify", "get rid",
        ]
        return words.contains(where: { lower.contains($0) })
    }
}

// MARK: - Draft checking

/// The result of checking one AI-authored draft.
public struct ScriptDraftCheck: Sendable, Equatable {
    /// The draft after safe mechanical repairs (`ScriptAutoFixer`).
    public let script: String
    /// Syntax errors, each with a line.
    public let diagnostics: [HypeTalkDiagnostic]
    /// Whole-script problems with no single line (non-HypeTalk code,
    /// leaked chat tokens).
    public let generalIssues: [String]
    /// Names of auto-repairs applied (e.g. "bare-end-named").
    public let appliedFixes: [String]

    public var isClean: Bool { diagnostics.isEmpty && generalIssues.isEmpty }
    public var problemCount: Int { diagnostics.count + generalIssues.count }
}

public enum ScriptDraftChecker {
    public static func check(_ draft: String) -> ScriptDraftCheck {
        let (fixed, applied) = ScriptAutoFixer.autoFixWithReport(draft)
        let diagnostics = HypeTalkSyntaxChecker.check(fixed).filter { $0.severity == .error }

        let validator = HypeTalkScriptValidator()
        let trimmed = fixed.trimmingCharacters(in: .whitespacesAndNewlines)
        var general: [String] = []
        if !trimmed.isEmpty {
            general += validator.validateForbiddenPatterns(trimmed).map(\.message)
            general += validator.validateNonHypeTalk(raw: trimmed, wrapped: fixed).map(\.message)
        }
        return ScriptDraftCheck(script: fixed, diagnostics: diagnostics, generalIssues: general, appliedFixes: applied)
    }
}

// MARK: - Handler preservation

public enum ScriptHandlerMerge {
    /// Handler names (original case) declared in `script`, in order.
    public static func handlerNames(in script: String) -> [String] {
        HypeTalkSyntaxChecker.Outline(lines: script.components(separatedBy: "\n")).segments.map(\.name)
    }

    /// Re-append any handler from `original` that `proposed` omitted.
    ///
    /// The Script Editor AI is told to return the COMPLETE script, but
    /// models sometimes send only the handler they changed. Applying that
    /// verbatim would silently delete the author's other handlers, so the
    /// omitted ones are carried over unchanged (in their original order).
    public static func preservingOmittedHandlers(
        original: String,
        proposed: String
    ) -> (script: String, preserved: [String]) {
        let originalLines = original.components(separatedBy: "\n")
        let originalSegments = HypeTalkSyntaxChecker.Outline(lines: originalLines).segments
        guard !originalSegments.isEmpty else { return (proposed, []) }

        let proposedNames = Set(handlerNames(in: proposed).map { $0.lowercased() })
        let omitted = originalSegments.filter { !proposedNames.contains($0.name.lowercased()) }
        guard !omitted.isEmpty else { return (proposed, []) }

        var result = proposed.trimmingCharacters(in: .newlines)
        for segment in omitted {
            let block = originalLines[segment.startIndex...segment.endIndex].joined(separator: "\n")
            result += "\n\n" + block
            if segment.isUnclosed { result += "\nend \(segment.name)" }
        }
        return (result, omitted.map(\.name))
    }
}

// MARK: - Verification loop

/// Progress reported while the loop runs, for the chat transcript.
public enum ScriptAIVerificationEvent: Sendable, Equatable {
    /// Draft `attempt` failed the check; the model is being asked to fix it.
    case requestingFix(attempt: Int, maxAttempts: Int, problems: [String])
}

public enum ScriptAIVerificationOutcome: Sendable, Equatable {
    /// The reply was an answer, not a script for the editor.
    case answer(reply: ScriptAIReply)
    /// A script that passed every check. Safe to put in the editor.
    case verified(VerifiedScript)
    /// The model never produced a clean script within the attempt budget.
    case unverified(UnverifiedScript)

    public struct VerifiedScript: Sendable, Equatable {
        public let script: String
        public let explanation: String
        /// Number of drafts it took (1 = first draft was clean).
        public let attempts: Int
        /// Existing handlers carried over because the reply omitted them.
        public let preservedHandlers: [String]
        public let appliedFixes: [String]
    }

    public struct UnverifiedScript: Sendable, Equatable {
        public let script: String
        public let explanation: String
        public let attempts: Int
        public let lastCheck: ScriptDraftCheck
    }
}

/// Drives the Script Editor AI's generate → check → fix loop.
///
/// Every script the model proposes is checked with the real HypeTalk parser
/// (via `HypeTalkSyntaxChecker`) plus the host gate's language-leak checks.
/// When problems are found, they are sent back to the model — each with its
/// line number and source text, alongside the full numbered script — and
/// the model is asked for a corrected complete script. This repeats until a
/// draft is clean or `maxAttempts` drafts have been tried.
///
/// The loop is UI-free and model-agnostic: `respond` receives the whole
/// conversation and returns the model's next reply text.
public struct ScriptAIVerificationLoop: Sendable {
    public typealias Responder = @Sendable ([OllamaMessage]) async throws -> String
    public typealias ProgressHandler = @Sendable (ScriptAIVerificationEvent) async -> Void

    public var maxAttempts: Int

    public init(maxAttempts: Int = 5) {
        self.maxAttempts = max(1, maxAttempts)
    }

    public func run(
        conversation initialMessages: [OllamaMessage],
        request: String,
        currentScript: String,
        respond: Responder,
        progress: ProgressHandler = { _ in }
    ) async throws -> ScriptAIVerificationOutcome {
        var messages = initialMessages
        var replyText = try await respond(messages)
        try Task.checkCancellation()

        let firstReply = ScriptAIReplyParser.parse(replyText)
        let wantsChange = ScriptAIRequestIntent.wantsScriptChange(request)
        guard var draft = firstReply.script ?? (wantsChange ? firstReply.candidateScript : nil) else {
            return .answer(reply: firstReply)
        }
        var explanation = firstReply.explanation
        let allowRemoval = ScriptAIRequestIntent.allowsHandlerRemoval(request)

        var attempt = 1
        while true {
            var preserved: [String] = []
            if !allowRemoval {
                let merged = ScriptHandlerMerge.preservingOmittedHandlers(original: currentScript, proposed: draft)
                draft = merged.script
                preserved = merged.preserved
            }

            let check = ScriptDraftChecker.check(draft)
            if check.isClean {
                return .verified(.init(
                    script: check.script,
                    explanation: explanation,
                    attempts: attempt,
                    preservedHandlers: preserved,
                    appliedFixes: check.appliedFixes
                ))
            }
            if attempt >= maxAttempts {
                return .unverified(.init(script: check.script, explanation: explanation, attempts: attempt, lastCheck: check))
            }

            await progress(.requestingFix(
                attempt: attempt,
                maxAttempts: maxAttempts,
                problems: check.diagnostics.map(\.formatted) + check.generalIssues
            ))

            messages.append(OllamaMessage(role: "assistant", content: replyText))
            messages.append(OllamaMessage(
                role: "user",
                content: Self.feedbackPrompt(for: check, attempt: attempt, maxAttempts: maxAttempts)
            ))
            replyText = try await respond(messages)
            try Task.checkCancellation()
            attempt += 1

            let reply = ScriptAIReplyParser.parse(replyText)
            if let next = reply.script ?? reply.candidateScript {
                draft = next
                if !reply.explanation.isEmpty { explanation = reply.explanation }
            }
            // A fix turn with no script at all: re-check the same draft so
            // the model is told again, and the attempt still counts.
        }
    }

    /// The message sent back to the model after a draft fails the check.
    public static func feedbackPrompt(for check: ScriptDraftCheck, attempt: Int, maxAttempts: Int) -> String {
        let lines = check.script.components(separatedBy: "\n")
        var out: [String] = []
        let count = check.problemCount
        out.append("Your script does not pass Hype's HypeTalk checker (draft \(attempt) of \(maxAttempts)): \(count) problem\(count == 1 ? "" : "s") found.")
        out.append("Fix EVERY problem below, change nothing else, and reply with the COMPLETE corrected script in a single ```\(ScriptAIReplyParser.scriptFenceTag) block.")
        out.append("")
        out.append("PROBLEMS:")
        for diagnostic in check.diagnostics {
            out.append("- \(diagnostic.formatted)")
            if diagnostic.line >= 1, diagnostic.line <= lines.count {
                out.append("    \(diagnostic.line) | \(lines[diagnostic.line - 1].trimmingCharacters(in: .whitespaces))")
            }
        }
        for issue in check.generalIssues {
            out.append("- \(issue)")
        }
        out.append("")
        out.append("SCRIPT YOU SENT (line numbers are for reference only — do not include them):")
        let width = String(lines.count).count
        for (index, line) in lines.enumerated() {
            let number = String(index + 1)
            out.append(String(repeating: " ", count: width - number.count) + number + " | " + line)
        }
        return out.joined(separator: "\n")
    }
}
