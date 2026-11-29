import Foundation

// Editing intelligence for the Script Editor that does not depend on AppKit:
// placeholder tokens, block structure (for indentation, auto-closing and
// keyword matching), and snippet insertion planning. Everything works in
// UTF-16 offsets (`NSString` / `NSRange`) so results map directly onto an
// `NSTextView`.

// MARK: - Placeholders

/// Xcode-style `<#label#>` placeholders. Snippets insert them; the editor
/// draws them as tokens, Tab/Shift-Tab jumps between them, and the syntax
/// checker reports any left unfilled.
public enum HypeTalkPlaceholder {
    public static let open = "<#"
    public static let close = "#>"

    public struct Match: Equatable, Sendable {
        /// Range of the whole token, delimiters included.
        public let range: NSRange
        /// The label between the delimiters.
        public let label: String
    }

    /// Every placeholder in `text`, in order. A placeholder never spans a
    /// line break.
    public static func matches(in text: String) -> [Match] {
        let ns = text as NSString
        var result: [Match] = []
        var searchStart = 0
        while searchStart < ns.length {
            let openRange = ns.range(of: open, range: NSRange(location: searchStart, length: ns.length - searchStart))
            guard openRange.location != NSNotFound else { break }
            let afterOpen = NSMaxRange(openRange)
            let closeRange = ns.range(of: close, range: NSRange(location: afterOpen, length: ns.length - afterOpen))
            guard closeRange.location != NSNotFound else { break }
            let labelRange = NSRange(location: afterOpen, length: closeRange.location - afterOpen)
            let label = ns.substring(with: labelRange)
            if label.contains("\n") || label.contains(open) {
                searchStart = afterOpen
                continue
            }
            result.append(Match(range: NSRange(location: openRange.location, length: NSMaxRange(closeRange) - openRange.location), label: label))
            searchStart = NSMaxRange(closeRange)
        }
        return result
    }

    /// The placeholder to select when the user presses Tab (`forward`) or
    /// Shift-Tab with `selection` current. Wraps around; nil when the text
    /// has none.
    public static func next(in text: String, after selection: NSRange, forward: Bool) -> Match? {
        let all = matches(in: text)
        guard !all.isEmpty else { return nil }
        if forward {
            let end = NSMaxRange(selection)
            return all.first { $0.range.location >= end && $0.range != selection } ?? all.first
        }
        return all.last { NSMaxRange($0.range) <= selection.location && $0.range != selection } ?? all.last
    }

    /// The placeholder containing `location` (strictly inside it), if any —
    /// used to make a click on a token select the whole token.
    public static func containing(_ location: Int, in text: String) -> Match? {
        matches(in: text).first { $0.range.location < location && location < NSMaxRange($0.range) }
    }

    /// `text` with every placeholder replaced by `replacement`.
    public static func filled(_ text: String, with replacement: (String) -> String = { _ in "x" }) -> String {
        var result = text as NSString
        for match in matches(in: text).reversed() {
            result = result.replacingCharacters(in: match.range, with: replacement(match.label)) as NSString
        }
        return result as String
    }
}

// MARK: - Block structure

/// Line-level block structure of a HypeTalk script: handlers, `repeat`
/// loops and multi-line `if` blocks, paired with their `end` lines.
/// Classifies lines exactly like `HypeTalkSyntaxChecker.codeWords`.
public struct HypeTalkBlockStructure: Sendable {
    public enum Kind: Equatable, Sendable {
        case handler(keyword: String, name: String)
        case repeatLoop
        case ifBlock
    }

    public struct Block: Equatable, Sendable {
        public let kind: Kind
        /// 0-based line of the opener (`on x`, `repeat …`, `if … then`).
        public let openLine: Int
        /// 0-based line of the matching `end`, or nil if unclosed.
        public var closeLine: Int?
        /// `else` lines that belong to an `if` block.
        public var middleLines: [Int]

        public var isHandler: Bool {
            if case .handler = kind { return true }
            return false
        }

        public var handlerName: String? {
            if case .handler(_, let name) = kind { return name }
            return nil
        }
    }

    public static let indentUnit = "  "

    public let lines: [String]
    public private(set) var blocks: [Block] = []
    /// Indent level each line should have (index = 0-based line).
    public private(set) var levels: [Int] = []
    /// Indent level for a new line inserted before line `i`; the last
    /// element is the level after the final line.
    public private(set) var levelsBefore: [Int] = []

    public init(text: String) {
        self.init(lines: text.components(separatedBy: "\n"))
    }

    public init(lines: [String]) {
        self.lines = lines
        var stack: [Block] = []
        var level = 0
        var levels: [Int] = []
        var levelsBefore: [Int] = []

        for (index, raw) in lines.enumerated() {
            levelsBefore.append(level)
            let words = HypeTalkSyntaxChecker.codeWords(raw).map { $0.lowercased() }
            guard let first = words.first else {
                levels.append(level)
                continue
            }
            let endsWithThen = words.last == "then"
            var lineLevel = level
            if first == "end" || first == "else" {
                lineLevel = max(0, level - 1)
            }
            levels.append(lineLevel)

            switch first {
            case "on", "function":
                if words.count >= 2 {
                    let name = HypeTalkSyntaxChecker.codeWords(raw)[1]
                    stack.append(Block(kind: .handler(keyword: first, name: name), openLine: index, closeLine: nil, middleLines: []))
                }
                level = lineLevel + 1
            case "repeat":
                stack.append(Block(kind: .repeatLoop, openLine: index, closeLine: nil, middleLines: []))
                level = lineLevel + 1
            case "if":
                if endsWithThen {
                    stack.append(Block(kind: .ifBlock, openLine: index, closeLine: nil, middleLines: []))
                    level = lineLevel + 1
                }
            case "else":
                if words.count == 1 || endsWithThen {
                    if let top = stack.last, top.kind == .ifBlock {
                        stack[stack.count - 1].middleLines.append(index)
                    }
                    level = lineLevel + 1
                } else {
                    // `else stmt` on one line closes the if.
                    if let top = stack.last, top.kind == .ifBlock {
                        var block = stack.removeLast()
                        block.closeLine = index
                        blocks.append(block)
                    }
                    level = lineLevel
                }
            case "end":
                level = lineLevel
                let target = words.count >= 2 ? words[1] : ""
                if let matchIndex = stack.lastIndex(where: { Self.end(target, closes: $0.kind) }) {
                    // Anything opened inside and never closed stays open.
                    let unclosed = stack[(matchIndex + 1)...]
                    blocks.append(contentsOf: unclosed)
                    var block = stack[matchIndex]
                    block.closeLine = index
                    blocks.append(block)
                    stack.removeSubrange(matchIndex...)
                }
            default:
                break
            }
        }
        levelsBefore.append(level)
        blocks.append(contentsOf: stack)
        blocks.sort { $0.openLine < $1.openLine }
        self.levels = levels
        self.levelsBefore = levelsBefore
    }

    private static func end(_ target: String, closes kind: Kind) -> Bool {
        switch kind {
        case .repeatLoop: return target == "repeat"
        case .ifBlock: return target == "if"
        case .handler(_, let name): return target == name.lowercased()
        }
    }

    /// The handler whose lines (header through `end`) include `line`. An
    /// unclosed handler extends to the next handler or the end of the script.
    public func handler(containing line: Int) -> Block? {
        let handlers = blocks.filter(\.isHandler)
        for (position, block) in handlers.enumerated() {
            let last: Int
            if let close = block.closeLine {
                last = close
            } else if position + 1 < handlers.count {
                last = handlers[position + 1].openLine - 1
            } else {
                last = lines.count - 1
            }
            if block.openLine <= line && line <= last { return block }
        }
        return nil
    }

    /// The handler named `name` (case-insensitive), if declared.
    public func handler(named name: String) -> Block? {
        blocks.first { $0.handlerName?.lowercased() == name.lowercased() }
    }

    /// The innermost block whose opener, `else`, or `end` is on `line`.
    public func block(touching line: Int) -> Block? {
        blocks
            .filter { $0.openLine == line || $0.closeLine == line || $0.middleLines.contains(line) }
            .max { $0.openLine < $1.openLine }
    }

    /// The text that closes `block` (`end mouseUp`, `end repeat`, `end if`).
    public static func closingText(for kind: Kind) -> String {
        switch kind {
        case .handler(_, let name): return "end \(name)"
        case .repeatLoop: return "end repeat"
        case .ifBlock: return "end if"
        }
    }

    public static func indent(_ level: Int) -> String {
        String(repeating: indentUnit, count: max(0, level))
    }
}

// MARK: - Snippets

/// A reusable piece of HypeTalk offered by the Script Editor's library.
public struct HypeTalkSnippet: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable, Hashable {
        /// A complete `on …`/`function …` handler; always placed at the top
        /// level, never inside another handler.
        case handler
        /// One or more statements; placed on their own line(s) inside a
        /// handler, indented to the block they land in.
        case statement
        /// A fragment used inside a statement (a function call, an
        /// operator); inserted at the caret, replacing the selection.
        case expression
    }

    public let id: String
    public let title: String
    public let category: String
    public let kind: Kind
    public let summary: String
    /// Source with `<#placeholder#>` tokens. Statement and handler bodies
    /// are written at indent level 0 / 1 respectively.
    public let code: String
    /// Extra search terms.
    public let keywords: [String]

    public init(id: String, title: String, category: String, kind: Kind, summary: String, code: String, keywords: [String] = []) {
        self.id = id
        self.title = title
        self.category = category
        self.kind = kind
        self.summary = summary
        self.code = code
        self.keywords = keywords
    }

    /// For handler snippets: the handler's name (`mouseUp`).
    public var handlerName: String? {
        guard kind == .handler else { return nil }
        let words = HypeTalkSyntaxChecker.codeWords(code.components(separatedBy: "\n").first ?? "")
        return words.count >= 2 ? words[1] : nil
    }

    /// True when a multi-line selection can be wrapped by this snippet (its
    /// body has a `<#statements#>` line).
    public var canWrapSelection: Bool {
        kind == .statement && code.components(separatedBy: "\n").contains {
            $0.trimmingCharacters(in: .whitespaces) == "<#statements#>"
        }
    }

    /// Case-insensitive match on title, summary, category and keywords.
    /// Every whitespace-separated term must match somewhere.
    public func matches(_ query: String) -> Bool {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return true }
        let haystack = ([title, summary, category, code] + keywords).joined(separator: " ").lowercased()
        return terms.allSatisfy { haystack.contains($0) }
    }

    /// Ranking for search results: title-prefix hits first.
    public func searchRank(_ query: String) -> Int {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        let t = title.lowercased()
        if t == q { return 0 }
        if t.hasPrefix(q) { return 1 }
        if t.split(separator: " ").contains(where: { $0.hasPrefix(q) }) { return 2 }
        if t.contains(q) { return 3 }
        return 4
    }
}

// MARK: - Snippet insertion

/// Decides where and how a snippet goes into a script so the result is
/// well-formed and the caret lands where the user will type next.
public enum HypeTalkSnippetInsertion {
    public struct Plan: Equatable, Sendable {
        /// Range of the current text to replace (UTF-16).
        public let range: NSRange
        public let replacement: String
        /// Selection after the edit: the first placeholder, or the caret.
        public let selection: NSRange
        /// A short explanation when the snippet was placed somewhere other
        /// than the caret (or not inserted at all).
        public let note: String?

        public var changesText: Bool { range.length > 0 || !replacement.isEmpty }
    }

    /// Plan inserting `snippet` into `text` with `selection` current.
    /// `defaultHandler` is the handler statements go into when the caret is
    /// outside every handler (e.g. `mouseUp` for a button).
    public static func plan(
        _ snippet: HypeTalkSnippet,
        in text: String,
        selection: NSRange,
        defaultHandler: String
    ) -> Plan {
        let context = Context(text: text, selection: selection)
        switch snippet.kind {
        case .expression:
            return context.planExpression(snippet.code)
        case .handler:
            return context.planHandler(snippet.code, name: snippet.handlerName ?? "")
        case .statement:
            if snippet.canWrapSelection, let wrap = context.planWrap(snippet.code) {
                return wrap
            }
            return context.planStatement(snippet.code, defaultHandler: defaultHandler)
        }
    }

    // MARK: Implementation

    struct Context {
        let text: String
        let ns: NSString
        let selection: NSRange
        let lines: [String]
        let starts: [Int]
        let structure: HypeTalkBlockStructure

        init(text: String, selection: NSRange) {
            self.text = text
            self.ns = text as NSString
            let length = (text as NSString).length
            let location = min(max(0, selection.location), length)
            self.selection = NSRange(location: location, length: min(max(0, selection.length), length - location))
            self.lines = text.components(separatedBy: "\n")
            var starts: [Int] = []
            var offset = 0
            for line in lines {
                starts.append(offset)
                offset += (line as NSString).length + 1
            }
            self.starts = starts
            self.structure = HypeTalkBlockStructure(lines: lines)
        }

        var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        func isBlank(line: Int) -> Bool {
            line >= 0 && line < lines.count && lines[line].trimmingCharacters(in: .whitespaces).isEmpty
        }

        func lineIndex(of offset: Int) -> Int {
            var index = 0
            for (i, start) in starts.enumerated() where start <= offset { index = i }
            return index
        }

        var caretLine: Int { lineIndex(of: selection.location) }

        /// Replace lines `a..<b` with `block` (or insert when a == b).
        func edit(replacingLines a: Int, _ b: Int, with block: [String], note: String? = nil) -> Plan {
            let joined = block.joined(separator: "\n")
            let range: NSRange
            let replacement: String
            let blockStart: Int
            if a >= lines.count {
                range = NSRange(location: ns.length, length: 0)
                replacement = "\n" + joined
                blockStart = ns.length + 1
            } else {
                let start = starts[a]
                let end = b < lines.count ? starts[b] : ns.length
                range = NSRange(location: start, length: end - start)
                replacement = b < lines.count ? joined + "\n" : joined
                blockStart = start
            }
            return Plan(
                range: range,
                replacement: replacement,
                selection: Self.selection(inBlock: joined, at: blockStart),
                note: note
            )
        }

        /// First placeholder in the inserted block, else the end of its last
        /// non-blank line.
        static func selection(inBlock joined: String, at blockStart: Int) -> NSRange {
            if let first = HypeTalkPlaceholder.matches(in: joined).first {
                return NSRange(location: blockStart + first.range.location, length: first.range.length)
            }
            let blockNS = joined as NSString
            var end = blockNS.length
            while end > 0 {
                let ch = blockNS.character(at: end - 1)
                if ch == 0x0A || ch == 0x20 { end -= 1 } else { break }
            }
            return NSRange(location: blockStart + end, length: 0)
        }

        func indented(_ code: String, level: Int) -> [String] {
            let prefix = HypeTalkBlockStructure.indent(level)
            return code.components(separatedBy: "\n").map { $0.isEmpty ? $0 : prefix + $0 }
        }

        // MARK: Expression

        func planExpression(_ code: String) -> Plan {
            var insertion = code
            if selection.location > 0 {
                let before = ns.character(at: selection.location - 1)
                if Self.joinsWord(before) { insertion = " " + insertion }
            }
            let afterIndex = NSMaxRange(selection)
            if afterIndex < ns.length, Self.joinsWord(ns.character(at: afterIndex)) {
                insertion += " "
            }
            let joinedNS = insertion as NSString
            let sel: NSRange
            if let first = HypeTalkPlaceholder.matches(in: insertion).first {
                sel = NSRange(location: selection.location + first.range.location, length: first.range.length)
            } else {
                sel = NSRange(location: selection.location + joinedNS.length, length: 0)
            }
            return Plan(range: selection, replacement: insertion, selection: sel, note: nil)
        }

        static func joinsWord(_ ch: unichar) -> Bool {
            guard let scalar = Unicode.Scalar(ch) else { return false }
            return CharacterSet.alphanumerics.contains(scalar) || ch == 0x22 /* " */ || ch == 0x29 /* ) */
        }

        // MARK: Handler

        func planHandler(_ code: String, name: String) -> Plan {
            if !name.isEmpty, let existing = structure.handler(named: name) {
                // Don't declare a handler twice; take the user to it.
                let bodyLine = min(existing.openLine + 1, lines.count - 1)
                let target: NSRange
                if let close = existing.closeLine, bodyLine < close {
                    let content = (lines[bodyLine] as NSString).length
                    target = NSRange(location: starts[bodyLine] + content, length: 0)
                } else {
                    target = NSRange(location: starts[existing.openLine] + (lines[existing.openLine] as NSString).length, length: 0)
                }
                return Plan(
                    range: NSRange(location: 0, length: 0),
                    replacement: "",
                    selection: target,
                    note: "This script already has \(Self.headerTitle(lines[existing.openLine])) — moved the cursor there."
                )
            }
            let block = code.components(separatedBy: "\n")
            if isBlank {
                return Plan(
                    range: NSRange(location: 0, length: ns.length),
                    replacement: block.joined(separator: "\n"),
                    selection: Self.selection(inBlock: block.joined(separator: "\n"), at: 0),
                    note: nil
                )
            }
            return insertTopLevel(block, near: caretLine)
        }

        static func headerTitle(_ line: String) -> String {
            HypeTalkSyntaxChecker.codeWords(line).prefix(2).joined(separator: " ")
        }

        /// Insert a top-level block near `line`: after the handler that
        /// contains it, or at that line when it is between handlers. Keeps
        /// one blank line between handlers.
        func insertTopLevel(_ block: [String], near line: Int, note: String? = nil) -> Plan {
            var a: Int
            var b: Int
            if let handler = structure.handler(containing: line) {
                if let close = handler.closeLine {
                    a = close + 1
                } else {
                    a = lines.count
                }
                b = a
            } else if isBlank(line: line) {
                a = line
                b = line + 1
            } else {
                a = line + 1
                b = a
            }
            // Pure append after a trailing newline: reuse that empty line.
            if a == lines.count, a > 0, isBlank(line: a - 1), lines.count > 1 {
                a -= 1
                b = lines.count
            }
            var body = block
            let previous = a - 1
            if previous >= 0 && !isBlank(line: previous) { body.insert("", at: 0) }
            if b < lines.count && !isBlank(line: b) { body.append("") }
            return edit(replacingLines: a, b, with: body, note: note)
        }

        // MARK: Statement

        func planStatement(_ code: String, defaultHandler: String) -> Plan {
            if isBlank {
                let block = ["on \(defaultHandler)"] + indented(code, level: 1) + ["end \(defaultHandler)"]
                let joined = block.joined(separator: "\n")
                return Plan(
                    range: NSRange(location: 0, length: ns.length),
                    replacement: joined,
                    selection: Self.selection(inBlock: joined, at: 0),
                    note: "Wrapped it in a new on \(defaultHandler) handler."
                )
            }

            let line = caretLine
            guard let handler = structure.handler(containing: line) else {
                // Outside every handler: statements can't live there.
                if let target = structure.handler(named: defaultHandler), let close = target.closeLine {
                    let level = structure.levelsBefore[close]
                    return edit(
                        replacingLines: close, close,
                        with: indented(code, level: level),
                        note: "Added to the end of on \(target.handlerName ?? defaultHandler) (the cursor was outside any handler)."
                    )
                }
                let block = ["on \(defaultHandler)"] + indented(code, level: 1) + ["end \(defaultHandler)"]
                return insertTopLevel(block, near: line, note: "Wrapped it in a new on \(defaultHandler) handler (the cursor was outside any handler).")
            }

            let a: Int
            let b: Int
            if line == handler.openLine {
                a = line + 1; b = a
            } else if isBlank(line: line) {
                a = line; b = line + 1
            } else if line == handler.closeLine {
                a = line; b = line
            } else {
                // Caret at (or before) the first character of the line's
                // code inserts above it; anywhere else inserts below.
                let column = selection.location - starts[line]
                let leading = lines[line].prefix { $0 == " " || $0 == "\t" }.utf16.count
                if column <= leading && selection.length == 0 {
                    a = line; b = line
                } else {
                    a = line + 1; b = a
                }
            }
            let level = structure.levelsBefore[min(a, structure.levelsBefore.count - 1)]
            return edit(replacingLines: a, b, with: indented(code, level: max(1, level)))
        }

        // MARK: Wrap

        /// Wrap the selected lines in a block snippet (`if`, `repeat`):
        /// the lines replace its `<#statements#>` line, indented one level
        /// deeper. Nil when the selection doesn't cover any code.
        func planWrap(_ code: String) -> Plan? {
            guard selection.length > 0 else { return nil }
            let first = lineIndex(of: selection.location)
            var last = lineIndex(of: NSMaxRange(selection))
            if last > first, NSMaxRange(selection) == starts[last] { last -= 1 }
            let selected = Array(lines[first...last])
            guard selected.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return nil }
            // Only whole-statement selections inside one handler.
            guard let handler = structure.handler(containing: first),
                  handler.openLine < first,
                  (handler.closeLine ?? Int.max) > last else { return nil }

            let level = structure.levels[first]
            let minIndent = selected
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { $0.prefix { $0 == " " }.count }
                .min() ?? 0
            var block: [String] = []
            for templateLine in code.components(separatedBy: "\n") {
                if templateLine.trimmingCharacters(in: .whitespaces) == "<#statements#>" {
                    let depth = level + templateLine.prefix { $0 == " " }.count / 2
                    for original in selected {
                        let trimmedLeading = String(original.dropFirst(min(minIndent, original.prefix { $0 == " " }.count)))
                        block.append(trimmedLeading.trimmingCharacters(in: .whitespaces).isEmpty
                                     ? ""
                                     : HypeTalkBlockStructure.indent(depth) + trimmedLeading)
                    }
                } else {
                    block.append(templateLine.isEmpty ? "" : HypeTalkBlockStructure.indent(level) + templateLine)
                }
            }
            return edit(replacingLines: first, last + 1, with: block, note: nil)
        }
    }
}

// MARK: - Typing helpers

/// What the editor should do when Return is pressed — auto-indent, dedent an
/// `end`/`else` line, and close a block the user just opened.
public enum HypeTalkReturnKey {
    public struct Result: Equatable, Sendable {
        /// Range to replace and its replacement (covers the current line
        /// when it is re-indented).
        public let range: NSRange
        public let replacement: String
        public let selection: NSRange
    }

    /// `text` with the caret (or selection) at `selection` and Return
    /// pressed. Returns nil to let the text view insert a plain newline.
    public static func result(in text: String, selection: NSRange) -> Result? {
        let ns = text as NSString
        guard selection.location <= ns.length, NSMaxRange(selection) <= ns.length else { return nil }
        // Multi-line selections get a plain newline.
        if selection.length > 0, ns.substring(with: selection).contains("\n") { return nil }
        let lineRange = ns.lineRange(for: NSRange(location: selection.location, length: 0))
        var lineContentEnd = NSMaxRange(lineRange)
        if lineContentEnd > lineRange.location, ns.character(at: lineContentEnd - 1) == 0x0A { lineContentEnd -= 1 }
        let fullLine = ns.substring(with: NSRange(location: lineRange.location, length: lineContentEnd - lineRange.location))
        let lines = text.components(separatedBy: "\n")
        let lineIndex = text.utf16.prefix(selection.location).filter { $0 == 0x0A }.count
        let structure = HypeTalkBlockStructure(lines: lines)

        // Split the line at the caret.
        let caretColumn = selection.location - lineRange.location
        let head = (fullLine as NSString).substring(to: min(caretColumn, (fullLine as NSString).length))
        let tailStart = min(NSMaxRange(selection), lineContentEnd)
        let tail = ns.substring(with: NSRange(location: tailStart, length: lineContentEnd - tailStart))
            .trimmingCharacters(in: .whitespaces)

        let headTrimmed = head.trimmingCharacters(in: .whitespaces)
        let words = HypeTalkSyntaxChecker.codeWords(headTrimmed).map { $0.lowercased() }
        let first = words.first ?? ""

        // Re-indent the current line when it starts with end/else.
        var lineLevel = lineIndex < structure.levels.count ? structure.levels[lineIndex] : 0
        let currentIndent = String(head.prefix { $0 == " " })
        let reindentCurrent = (first == "end" || first == "else") && !headTrimmed.isEmpty
        if !reindentCurrent {
            lineLevel = currentIndent.count / 2
        }
        let newHead = headTrimmed.isEmpty ? "" : (reindentCurrent ? HypeTalkBlockStructure.indent(lineLevel) : currentIndent) + headTrimmed

        // Level of the new line.
        var opens = false
        var closingKind: HypeTalkBlockStructure.Kind?
        if !headTrimmed.isEmpty && tail.isEmpty {
            switch first {
            case "on", "function":
                if words.count >= 2 {
                    opens = true
                    let name = HypeTalkSyntaxChecker.codeWords(headTrimmed)[1]
                    closingKind = .handler(keyword: first, name: name)
                }
            case "repeat":
                opens = true
                closingKind = .repeatLoop
            case "if":
                if words.last == "then" { opens = true; closingKind = .ifBlock }
            case "else":
                if words.count == 1 || words.last == "then" { opens = true }
            default:
                break
            }
        }
        // With nothing before the caret, the new line keeps the line's own
        // indent (Return at the start of `  beep` must not unindent it).
        let lineIndentWidth = fullLine.prefix { $0 == " " }.count
        let baseLevel = headTrimmed.isEmpty ? lineIndentWidth / 2 : lineLevel
        let newLevel = opens ? baseLevel + 1 : baseLevel
        let newIndent = HypeTalkBlockStructure.indent(newLevel)

        // Close the block if it isn't closed yet.
        var closing = ""
        if let kind = closingKind,
           let block = structure.blocks.first(where: { $0.openLine == lineIndex && $0.kind == kind }),
           block.closeLine == nil || needsOwnClose(block, structure: structure) {
            closing = "\n" + HypeTalkBlockStructure.indent(baseLevel) + HypeTalkBlockStructure.closingText(for: kind)
        }

        let replacement = newHead + "\n" + newIndent + tail + closing
        let range = NSRange(location: lineRange.location, length: lineContentEnd - lineRange.location)
        let caret = lineRange.location + (newHead as NSString).length + 1 + (newIndent as NSString).length
        return Result(range: range, replacement: replacement, selection: NSRange(location: caret, length: 0))
    }

    /// A handler "closed" by an `end` that really belongs to the next
    /// handler of the same name is still open; for loops and ifs the
    /// scanner already reports nil when unclosed.
    private static func needsOwnClose(_ block: HypeTalkBlockStructure.Block, structure: HypeTalkBlockStructure) -> Bool {
        guard block.isHandler, let close = block.closeLine else { return false }
        // Another handler header between our header and the `end` means the
        // end belongs to someone else.
        return structure.blocks.contains { $0.isHandler && $0.openLine > block.openLine && $0.openLine < close }
    }
}
