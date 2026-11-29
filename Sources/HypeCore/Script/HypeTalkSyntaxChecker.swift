import Foundation

// MARK: - HypeTalkDiagnostic

/// One problem found in a HypeTalk script by `HypeTalkSyntaxChecker`.
///
/// Diagnostics carry a 1-based `line` (matching `Token.line` and the line
/// numbers the Script Editor gutter shows) and, when the offending token can
/// be located on that line, a UTF-16 `column`/`length` span the editor uses
/// to underline the exact spot.
public struct HypeTalkDiagnostic: Sendable, Equatable, Hashable, Codable, Identifiable {
    public enum Severity: String, Sendable, Codable {
        case error
        case warning
    }

    public let severity: Severity
    /// 1-based source line the problem is reported on.
    public let line: Int
    /// Human-readable description, without a "Line N:" prefix.
    public let message: String
    /// 0-based UTF-16 offset of the offending token within its line, if known.
    public let column: Int?
    /// UTF-16 length of the offending token, if known.
    public let length: Int?

    public var id: String { "\(line):\(column ?? -1):\(message)" }

    public init(
        severity: Severity = .error,
        line: Int,
        message: String,
        column: Int? = nil,
        length: Int? = nil
    ) {
        self.severity = severity
        self.line = line
        self.message = message
        self.column = column
        self.length = length
    }

    /// `"Line 37: …"` — the form used in the editor's problem list and in
    /// the feedback sent back to an AI model.
    public var formatted: String { "Line \(line): \(message)" }
}

// MARK: - HypeTalkSyntaxChecker

/// Reports every syntax error it can find in a HypeTalk script, not just the
/// first one.
///
/// `Parser.parse()` stops at the first error, and its lenient handler grammar
/// (any `end` closes a handler; a missing `end` at end-of-file reports
/// line 0) makes that one error hard to act on. The checker layers three
/// passes on top of the real parser so its verdict always agrees with what
/// the interpreter will accept:
///
/// 1. **Fast path** — if the whole script parses, there are no errors.
/// 2. **Structure** — a line scanner pairs `on`/`function` with
///    `end <name>` and reports unclosed handlers, mismatched or orphaned
///    `end` lines, and code outside any handler, each at a real line.
/// 3. **Per-handler parse with recovery** — every handler is parsed in
///    isolation (line numbers preserved). After an error on an ordinary
///    statement line, that line is blanked and the handler is re-parsed, so
///    several independent mistakes in one handler are all reported.
///
/// The checker never executes anything; it is pure and safe to call on every
/// keystroke (it is debounced by the editor anyway).
public enum HypeTalkSyntaxChecker {

    /// Upper bound on reported diagnostics, so a pathological script can't
    /// flood the editor or an AI feedback prompt.
    public static let maxDiagnostics = 50

    /// Upper bound on recovery re-parses per handler.
    static let maxRecoveriesPerHandler = 40

    /// Returns all errors found in `source`, sorted by line. Empty when the
    /// script is valid (or empty).
    public static func check(_ source: String) -> [HypeTalkDiagnostic] {
        let normalized = source.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        // Unfilled snippet placeholders (`<#name#>`) are reported as such,
        // and the rest of the script is checked as if they were filled in.
        let placeholders = HypeTalkPlaceholder.matches(in: normalized)
        if !placeholders.isEmpty {
            return placeholderDiagnostics(placeholders, in: normalized)
        }

        // 1. Fast path: the real parser accepts it.
        guard let wholeScriptError = parseError(normalized) else { return [] }

        let lines = normalized.components(separatedBy: "\n")
        let outline = Outline(lines: lines)

        var diagnostics = outline.structuralDiagnostics
        for segment in outline.segments {
            diagnostics += diagnose(segment: segment, lines: lines)
        }

        // Safety net: the parser rejected the script but no pass could
        // localize why (e.g. an interaction between handlers). Report the
        // parser's own error rather than claiming the script is clean.
        if diagnostics.isEmpty {
            diagnostics.append(diagnostic(for: wholeScriptError, lines: lines, fallbackLine: lines.count))
        }

        var seen = Set<String>()
        let unique = diagnostics.filter { seen.insert("\($0.line)|\($0.message)").inserted }
        let sorted = unique.sorted { lhs, rhs in
            lhs.line != rhs.line ? lhs.line < rhs.line : (lhs.column ?? 0) < (rhs.column ?? 0)
        }
        return Array(sorted.prefix(maxDiagnostics))
    }

    /// Whitespace-separated words of a line's code (a trailing `--` comment
    /// removed), in their original case. Shared with the editor's
    /// formatter and handler menu so they classify lines exactly as the
    /// checker does.
    public static func codeWords(_ line: String) -> [String] {
        Outline.codeWords(line)
    }

    static func placeholderDiagnostics(_ placeholders: [HypeTalkPlaceholder.Match], in source: String) -> [HypeTalkDiagnostic] {
        let ns = source as NSString
        var found: [HypeTalkDiagnostic] = placeholders.map { match in
            let lineStart = ns.lineRange(for: NSRange(location: match.range.location, length: 0)).location
            let line = ns.substring(to: match.range.location).filter { $0 == "\n" }.count + 1
            return HypeTalkDiagnostic(
                line: line,
                message: "Fill in the placeholder “\(match.label)”",
                column: match.range.location - lineStart,
                length: match.range.length
            )
        }
        let filled = HypeTalkPlaceholder.filled(source)
        let placeholderLines = Set(found.map(\.line))
        found += check(filled).filter { !placeholderLines.contains($0.line) }
        let sorted = found.sorted { lhs, rhs in
            lhs.line != rhs.line ? lhs.line < rhs.line : (lhs.column ?? 0) < (rhs.column ?? 0)
        }
        return Array(sorted.prefix(maxDiagnostics))
    }

    /// True when `source` has no syntax errors.
    public static func isValid(_ source: String) -> Bool {
        check(source).isEmpty
    }

    // MARK: - Parsing helpers

    static func parseError(_ source: String) -> ParseError? {
        var lexer = Lexer(source: source)
        var parser = Parser(tokens: lexer.tokenize())
        do {
            _ = try parser.parse()
            return nil
        } catch let error as ParseError {
            return error
        } catch {
            return .unexpected(Token(type: .eof, value: "", line: 0), expected: error.localizedDescription)
        }
    }

    /// Parse one handler in isolation, recovering past ordinary statement
    /// errors so several mistakes in the same handler are all reported.
    private static func diagnose(segment: Outline.Segment, lines: [String]) -> [HypeTalkDiagnostic] {
        // Lines (0-based indices) that make up the isolated handler source.
        var bodyLines = Array(lines[segment.startIndex...segment.endIndex])
        // An unclosed handler gets a synthetic `end <name>` so its body can
        // still be checked; the structural pass already reported the
        // missing end, so errors landing on the synthetic line are dropped.
        let syntheticEndIndex: Int?
        if segment.isUnclosed {
            bodyLines.append("end \(segment.name)")
            syntheticEndIndex = segment.endIndex + 1
        } else {
            syntheticEndIndex = nil
        }

        var diagnostics: [HypeTalkDiagnostic] = []
        var blanked = Set<Int>()  // indices into bodyLines

        func currentLines() -> [String] {
            bodyLines.enumerated().map { blanked.contains($0.offset) ? "" : $0.element }
        }

        for _ in 0...maxRecoveriesPerHandler {
            let source = isolatedSource(prefixLineCount: segment.startIndex, bodyLines: currentLines())
            guard let error = parseError(source) else { break }

            let errorLine = reportedLine(of: error)
            // Map the reported line back to the segment. Line 0 / EOF errors
            // inside a handler mean "ran off the end" — attribute them to the
            // handler's last real line.
            var index = errorLine - 1
            if errorLine <= 0 || index > (syntheticEndIndex ?? segment.endIndex) {
                index = segment.endIndex
            }
            if let synthetic = syntheticEndIndex, index == synthetic {
                break
            }

            let local = index - segment.startIndex
            // Pin down WHICH occurrence of the token failed when it appears
            // more than once on the line (e.g. a stray comma after
            // `max(1, 2)`): cut the line before each occurrence in turn and
            // see whether the same error survives.
            let span = (local >= 0 && local < bodyLines.count && reportedLine(of: error) == index + 1)
                ? locateFailingOccurrence(of: error, lineText: bodyLines[local]) { truncated in
                    var modified = currentLines()
                    modified[local] = truncated
                    return parseError(isolatedSource(prefixLineCount: segment.startIndex, bodyLines: modified))
                }
                : nil
            diagnostics.append(diagnostic(for: error, lines: lines, fallbackLine: index + 1, forcedLine: index + 1, span: span))

            // Recover only past ordinary statement lines. Blanking a line
            // that opens or closes a block would cascade into bogus errors,
            // so stop at the first structural error in this handler.
            guard local > 0,
                  local < bodyLines.count,
                  !blanked.contains(local),
                  !Outline.isStructuralLine(bodyLines[local]) else { break }
            blanked.insert(local)
            // Blank any physical lines joined to this one by continuation.
            var next = local
            while next < bodyLines.count - 1, Outline.endsWithContinuation(bodyLines[next]) {
                next += 1
                blanked.insert(next)
            }
        }
        return diagnostics
    }

    private static func isolatedSource(prefixLineCount: Int, bodyLines: [String]) -> String {
        String(repeating: "\n", count: prefixLineCount) + bodyLines.joined(separator: "\n")
    }

    private static func reportedLine(of error: ParseError) -> Int {
        switch error {
        case .unexpected(let token, _):
            return token.line
        }
    }

    // MARK: - Diagnostic construction

    private static func diagnostic(
        for error: ParseError,
        lines: [String],
        fallbackLine: Int,
        forcedLine: Int? = nil,
        span knownSpan: NSRange? = nil
    ) -> HypeTalkDiagnostic {
        let token: Token
        let expected: String
        switch error {
        case .unexpected(let tok, let exp):
            token = tok
            expected = exp
        }
        let line = forcedLine ?? (token.line > 0 ? token.line : max(1, fallbackLine))
        let lineText = (line >= 1 && line <= lines.count) ? lines[line - 1] : ""
        let message = humanizedMessage(expected: expected, token: token)
        let span = knownSpan ?? ((token.line == line) ? occurrences(of: token, in: lineText).first : nil)
        return HypeTalkDiagnostic(
            line: line,
            message: message,
            column: span?.location,
            length: span?.length
        )
    }

    /// Turn the parser's `expected X, got 'Y' (type)` into something a
    /// script author (or a model) can act on.
    static func humanizedMessage(expected: String, token: Token) -> String {
        let found: String
        switch token.type {
        case .eof:
            found = "the end of the script"
        case .newline:
            found = "the end of the line"
        case .string:
            found = "\"\(token.value)\""
        default:
            found = "'\(token.value)'"
        }
        var message = "Expected \(expected), but found \(found)"
        let lowerExpected = expected.lowercased()
        if lowerExpected == "if" || lowerExpected.hasPrefix("if ") {
            message += " — an earlier 'if … then' block is probably missing its 'end if'"
        } else if lowerExpected == "repeat" || lowerExpected.hasPrefix("repeat ") {
            message += " — an earlier 'repeat' loop is probably missing its 'end repeat'"
        } else if token.type == .comma {
            message += " — check for a stray comma or a missing operator"
        }
        return message
    }

    /// UTF-16 spans where `token` appears in the code part of `lineText`
    /// (string literals and the trailing comment are skipped for
    /// non-string tokens), in order.
    static func occurrences(of token: Token, in lineText: String) -> [NSRange] {
        let ns = lineText as NSString
        let needle: String
        switch token.type {
        case .eof, .newline:
            return []
        case .string:
            needle = "\"\(token.value)\""
        default:
            needle = token.value
        }
        let needleLength = (needle as NSString).length
        guard needleLength > 0 else { return [] }
        let codeLength = min(Outline.codeLength(of: lineText), ns.length)
        let needsWordBoundary = needle.first.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false

        func isWordChar(_ ch: unichar) -> Bool {
            guard let scalar = Unicode.Scalar(ch) else { return false }
            return CharacterSet.alphanumerics.contains(scalar) || ch == 0x5F
        }
        func matches(at index: Int) -> Bool {
            guard index + needleLength <= codeLength else { return false }
            let candidate = NSRange(location: index, length: needleLength)
            guard ns.compare(needle, options: [.caseInsensitive], range: candidate) == .orderedSame else { return false }
            guard needsWordBoundary else { return true }
            let beforeOK = index == 0 || !isWordChar(ns.character(at: index - 1))
            let after = index + needleLength
            let afterOK = after >= ns.length || !isWordChar(ns.character(at: after))
            return beforeOK && afterOK
        }

        var result: [NSRange] = []
        var inString = false
        var index = 0
        while index < codeLength {
            let ch = ns.character(at: index)
            // String tokens match at an opening quote; everything else
            // matches only outside string literals.
            if !inString, matches(at: index) {
                result.append(NSRange(location: index, length: needleLength))
                index += needleLength
                continue
            }
            if ch == 0x22 { inString.toggle() }
            index += 1
        }
        return result
    }

    /// Choose which occurrence of the error token on its line is the one the
    /// parser rejected. `reparse` re-parses with the line replaced by the
    /// given prefix. Cutting the line before occurrence k leaves the same
    /// error in place only when the failing occurrence comes before k.
    static func locateFailingOccurrence(
        of error: ParseError,
        lineText: String,
        reparse: (String) -> ParseError?
    ) -> NSRange? {
        let token: Token
        switch error {
        case .unexpected(let tok, _):
            token = tok
        }
        let spans = occurrences(of: token, in: lineText)
        guard spans.count > 1 else { return spans.first }
        let ns = lineText as NSString
        for k in 1..<spans.count {
            let truncated = ns.substring(to: spans[k].location)
            if case .unexpected(let other, _)? = reparse(truncated),
               other.line == token.line, other.type == token.type,
               other.value.lowercased() == token.value.lowercased() {
                return spans[k - 1]
            }
        }
        return spans[spans.count - 1]
    }

    // MARK: - Outline (structural pass)

    struct Outline {
        struct Segment {
            let name: String
            /// 0-based index of the `on`/`function` line.
            let startIndex: Int
            /// 0-based index of the `end <name>` line, or the last line that
            /// belongs to the handler when it was never closed.
            let endIndex: Int
            let isUnclosed: Bool
        }

        private(set) var segments: [Segment] = []
        private(set) var structuralDiagnostics: [HypeTalkDiagnostic] = []

        /// Block terminators that legitimately appear inside a handler.
        static let nestedBlockEnds: Set<String> = ["if", "repeat", "tell", "try", "switch", "case", "scene"]

        init(lines: [String]) {
            var open: (name: String, keyword: String, index: Int)?
            var sawHandler = false
            var orphanStart: Int?
            var continuing = false

            func flushOrphan(upTo index: Int) {
                guard let start = orphanStart else { return }
                structuralDiagnostics.append(HypeTalkDiagnostic(
                    line: start + 1,
                    message: "Statements must be inside a handler — wrap them in 'on <message>' … 'end <message>'"
                ))
                orphanStart = nil
            }

            func closeOpen(at endIndex: Int, unclosed: Bool) {
                guard let handler = open else { return }
                segments.append(Segment(
                    name: handler.name,
                    startIndex: handler.index,
                    endIndex: max(handler.index, endIndex),
                    isUnclosed: unclosed
                ))
                open = nil
            }

            for (index, raw) in lines.enumerated() {
                let wasContinuing = continuing
                continuing = Self.endsWithContinuation(raw)
                // A continued physical line is part of the previous
                // statement — never a handler boundary.
                if wasContinuing { continue }

                let words = Self.codeWords(raw)
                let lowerWords = words.map { $0.lowercased() }
                guard let first = lowerWords.first else { continue }

                switch first {
                case "on", "function":
                    guard words.count >= 2 else {
                        structuralDiagnostics.append(HypeTalkDiagnostic(
                            line: index + 1,
                            message: "'\(first)' needs a handler name, e.g. '\(first) mouseUp'"
                        ))
                        continue
                    }
                    flushOrphan(upTo: index)
                    if let handler = open {
                        structuralDiagnostics.append(HypeTalkDiagnostic(
                            line: handler.index + 1,
                            message: "Handler '\(handler.name)' is never closed — add 'end \(handler.name)' before line \(index + 1)"
                        ))
                        closeOpen(at: Self.lastCodeIndex(in: lines, before: index, notBefore: handler.index), unclosed: true)
                    }
                    open = (name: words[1], keyword: first, index: index)
                    sawHandler = true

                case "end":
                    let name = lowerWords.count >= 2 ? lowerWords[1] : ""
                    if let handler = open {
                        if name.isEmpty {
                            structuralDiagnostics.append(HypeTalkDiagnostic(
                                line: index + 1,
                                message: "Bare 'end' — write 'end \(handler.name)' to close handler '\(handler.name)'"
                            ))
                            closeOpen(at: index, unclosed: false)
                        } else if name == handler.name.lowercased() {
                            closeOpen(at: index, unclosed: false)
                        } else if Self.nestedBlockEnds.contains(name) {
                            continue  // `end if` / `end repeat` inside the handler.
                        } else {
                            structuralDiagnostics.append(HypeTalkDiagnostic(
                                line: index + 1,
                                message: "'end \(words[1])' does not match '\(handler.keyword) \(handler.name)' on line \(handler.index + 1) — expected 'end \(handler.name)'"
                            ))
                            closeOpen(at: index, unclosed: false)
                        }
                    } else {
                        flushOrphan(upTo: index)
                        let shown = name.isEmpty ? "end" : "end \(words[1])"
                        structuralDiagnostics.append(HypeTalkDiagnostic(
                            line: index + 1,
                            message: Self.nestedBlockEnds.contains(name)
                                ? "'\(shown)' is outside of any handler"
                                : "'\(shown)' has no matching 'on \(name.isEmpty ? "<name>" : words[1])'"
                        ))
                    }

                case "global":
                    // Top-level `global` declarations are legal anywhere.
                    continue

                default:
                    // Ordinary code. Inside a handler it is the parser's
                    // job; outside, it is only an error before the first
                    // handler — after one, the parser legally folds stray
                    // statements into the preceding handler.
                    if open == nil && !sawHandler && orphanStart == nil {
                        orphanStart = index
                    }
                }
            }

            flushOrphan(upTo: lines.count)
            if let handler = open {
                structuralDiagnostics.append(HypeTalkDiagnostic(
                    line: handler.index + 1,
                    message: "Handler '\(handler.name)' is never closed — add 'end \(handler.name)' at the end of the script"
                ))
                closeOpen(
                    at: Self.lastCodeIndex(in: lines, before: lines.count, notBefore: handler.index),
                    unclosed: true
                )
            }
        }

        // MARK: Line helpers

        /// Whitespace-separated words of the code part of a line (a trailing
        /// `--` comment removed), in their original case.
        static func codeWords(_ line: String) -> [String] {
            let ns = line as NSString
            let code = ns.substring(to: codeLength(of: line))
            return code
                .split(whereSeparator: { $0 == " " || $0 == "\t" })
                .map(String.init)
        }

        /// UTF-16 length of the line up to (not including) a `--` comment
        /// that is outside a string literal.
        static func codeLength(of line: String) -> Int {
            let ns = line as NSString
            var inString = false
            var index = 0
            while index < ns.length {
                let ch = ns.character(at: index)
                if ch == 0x22 { // "
                    inString.toggle()
                } else if !inString, ch == 0x2D, index + 1 < ns.length, ns.character(at: index + 1) == 0x2D {
                    return index
                }
                index += 1
            }
            return ns.length
        }

        static func endsWithContinuation(_ line: String) -> Bool {
            let ns = line as NSString
            let code = ns.substring(to: codeLength(of: line)).trimmingCharacters(in: .whitespaces)
            return code.hasSuffix("\\") || code.hasSuffix("¬")
        }

        /// Lines that open or close a block. Blanking one during error
        /// recovery would cascade into misleading errors.
        static func isStructuralLine(_ line: String) -> Bool {
            let words = codeWords(line).map { $0.lowercased() }
            guard let first = words.first else { return false }
            switch first {
            case "on", "function", "end", "repeat", "then":
                return true
            case "if", "else":
                // `if x then stmt` / `else stmt` on one line is
                // self-contained; only the block-opening forms (`if x then`
                // with nothing after `then`, a bare `else`, or an `if` whose
                // `then` is on the next line) shape the block structure.
                guard let thenIndex = words.firstIndex(of: "then") else {
                    return first == "if" || words.count == 1
                }
                return thenIndex == words.count - 1
            default:
                // A misspelled block opener (`iff x > 10 then`) still opens
                // a block in the author's intent; skipping it would orphan
                // its `end if` and report a misleading second error.
                return words.last == "then"
            }
        }

        /// The last non-blank, non-comment line index in `[notBefore, before)`.
        static func lastCodeIndex(in lines: [String], before: Int, notBefore: Int) -> Int {
            var index = before - 1
            while index > notBefore {
                if !codeWords(lines[index]).isEmpty { return index }
                index -= 1
            }
            return notBefore
        }
    }
}
