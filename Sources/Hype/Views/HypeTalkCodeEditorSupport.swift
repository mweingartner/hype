import AppKit
import SwiftUI
import HypeCore

// MARK: - Pure text helpers

/// Pure, UI-free text operations behind the Script Editor's commands
/// (line math, indent/outdent, comment toggling, formatting, handler
/// outline). Everything works in UTF-16 offsets so results map directly
/// onto `NSTextView` ranges.
enum ScriptEditorText {
    static let indentUnit = "  "

    /// UTF-16 offset of the start of every line. A trailing newline yields
    /// a final entry equal to the string's length (the empty last line).
    static func lineStarts(_ string: NSString) -> [Int] {
        var starts = [0]
        let length = string.length
        var index = 0
        while index < length {
            if string.character(at: index) == 0x0A {
                starts.append(index + 1)
            }
            index += 1
        }
        return starts
    }

    /// 0-based index of the line containing `offset`.
    static func lineIndex(containing offset: Int, lineStarts: [Int]) -> Int {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return max(0, low)
    }

    /// Range of 1-based `line`'s characters, excluding its newline.
    static func contentRange(ofLine line: Int, in string: NSString, lineStarts: [Int]) -> NSRange? {
        guard line >= 1, line <= lineStarts.count else { return nil }
        let start = lineStarts[line - 1]
        let nextStart = line < lineStarts.count ? lineStarts[line] : string.length + 1
        let end = min(string.length, nextStart - 1)
        return NSRange(location: start, length: max(0, end - start))
    }

    /// Range of `line`'s non-whitespace content (for squiggles when the
    /// exact token is unknown). Falls back to the whole line.
    static func trimmedContentRange(ofLine line: Int, in string: NSString, lineStarts: [Int]) -> NSRange? {
        guard let range = contentRange(ofLine: line, in: string, lineStarts: lineStarts) else { return nil }
        var start = range.location
        var end = NSMaxRange(range)
        while start < end, isSpace(string.character(at: start)) { start += 1 }
        while end > start, isSpace(string.character(at: end - 1)) { end -= 1 }
        return end > start ? NSRange(location: start, length: end - start) : range
    }

    private static func isSpace(_ ch: unichar) -> Bool { ch == 0x20 || ch == 0x09 }

    /// The full-line range (including newlines) covered by `selection`.
    /// A selection ending exactly at a line start does not pull in that line.
    static func selectedLinesRange(_ selection: NSRange, in string: NSString) -> NSRange {
        var adjusted = selection
        if adjusted.length > 0, NSMaxRange(adjusted) > 0,
           NSMaxRange(adjusted) <= string.length,
           string.character(at: NSMaxRange(adjusted) - 1) == 0x0A {
            adjusted.length -= 1
        }
        return string.lineRange(for: adjusted)
    }

    struct Edit: Equatable {
        let range: NSRange
        let replacement: String
        let newSelection: NSRange
    }

    /// Indent (`right == true`) or outdent every selected line by one unit.
    static func shiftIndent(text: String, selection: NSRange, right: Bool) -> Edit? {
        let ns = text as NSString
        guard selection.location <= ns.length else { return nil }
        let linesRange = selectedLinesRange(selection, in: ns)
        let block = ns.substring(with: linesRange)
        let hasTrailingNewline = block.hasSuffix("\n")
        var lines = block.components(separatedBy: "\n")
        if hasTrailingNewline { lines.removeLast() }

        let shifted = lines.map { line -> String in
            if right {
                return line.trimmingCharacters(in: .whitespaces).isEmpty ? line : indentUnit + line
            }
            if line.hasPrefix(indentUnit) { return String(line.dropFirst(indentUnit.count)) }
            if line.hasPrefix(" ") || line.hasPrefix("\t") { return String(line.dropFirst()) }
            return line
        }
        let replacement = shifted.joined(separator: "\n") + (hasTrailingNewline ? "\n" : "")
        guard replacement != block else { return nil }
        let newLength = (replacement as NSString).length - (hasTrailingNewline ? 1 : 0)
        return Edit(
            range: linesRange,
            replacement: replacement,
            newSelection: NSRange(location: linesRange.location, length: max(0, newLength))
        )
    }

    /// Comment (`-- `) or uncomment the selected lines. If every non-blank
    /// selected line is already a comment, they are uncommented.
    static func toggleComment(text: String, selection: NSRange) -> Edit? {
        let ns = text as NSString
        guard selection.location <= ns.length else { return nil }
        let linesRange = selectedLinesRange(selection, in: ns)
        let block = ns.substring(with: linesRange)
        let hasTrailingNewline = block.hasSuffix("\n")
        var lines = block.components(separatedBy: "\n")
        if hasTrailingNewline { lines.removeLast() }

        let nonBlank = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !nonBlank.isEmpty else { return nil }
        let allCommented = nonBlank.allSatisfy { $0.trimmingCharacters(in: .whitespaces).hasPrefix("--") }
        let minIndent = nonBlank.map { $0.prefix(while: { $0 == " " }).count }.min() ?? 0

        let toggled = lines.map { line -> String in
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
            let indent = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
            let body = String(line.dropFirst(indent.count))
            if allCommented {
                if body.hasPrefix("-- ") { return indent + body.dropFirst(3) }
                if body.hasPrefix("--") { return indent + body.dropFirst(2) }
                return line
            }
            // Align the markers at the shallowest indent of the block.
            let lead = String(line.prefix(minIndent))
            return lead + "-- " + String(line.dropFirst(minIndent))
        }
        let replacement = toggled.joined(separator: "\n") + (hasTrailingNewline ? "\n" : "")
        let newLength = (replacement as NSString).length - (hasTrailingNewline ? 1 : 0)
        return Edit(
            range: linesRange,
            replacement: replacement,
            newSelection: NSRange(location: linesRange.location, length: max(0, newLength))
        )
    }

    /// Re-indent the whole script by block structure (2 spaces per level).
    static func reformat(_ text: String) -> String {
        var result: [String] = []
        var level = 0
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { result.append(""); continue }
            let words = HypeTalkSyntaxChecker.codeWords(trimmed).map { $0.lowercased() }
            let first = words.first ?? ""
            let endsWithThen = words.last == "then"

            if first == "end" || first == "else" {
                level = max(0, level - 1)
            }
            result.append(String(repeating: indentUnit, count: level) + trimmed)

            switch first {
            case "on", "function", "repeat":
                level += 1
            case "if":
                if endsWithThen { level += 1 }
            case "else":
                // A bare `else` or `else if … then` opens a block; a
                // single-line `else stmt` closes the if, leaving the
                // level where the matching `if` started.
                if words.count == 1 || endsWithThen { level += 1 }
            default:
                break
            }
        }
        return result.joined(separator: "\n")
    }

    struct HandlerEntry: Identifiable, Equatable {
        let name: String
        let keyword: String
        let line: Int
        var id: String { "\(line):\(name)" }
    }

    /// Handlers declared in `text`, in order, for the jump menu.
    static func handlers(in text: String) -> [HandlerEntry] {
        text.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let words = HypeTalkSyntaxChecker.codeWords(line)
            guard words.count >= 2 else { return nil }
            let keyword = words[0].lowercased()
            guard keyword == "on" || keyword == "function" else { return nil }
            return HandlerEntry(name: words[1], keyword: keyword, line: index + 1)
        }
    }
}

// MARK: - Code text view

/// The Script Editor's `NSTextView`. Adds full-width current-line and
/// error-line backgrounds drawn behind the text.
final class HypeTalkCodeTextView: NSTextView {
    /// 1-based lines painted with the error background.
    var errorLines: Set<Int> = [] {
        didSet { if errorLines != oldValue { needsDisplay = true } }
    }
    var errorLineColor: NSColor = NSColor.systemRed.withAlphaComponent(0.16)
    var currentLineColor: NSColor?
    /// Tint for snippet placeholder tokens and matching-block marks.
    var accentColor: NSColor = .controlAccentColor

    /// `<#placeholder#>` tokens, drawn as rounded pills behind the text.
    var placeholderRanges: [NSRange] = [] {
        didSet { if placeholderRanges != oldValue { needsDisplay = true } }
    }
    /// Keywords of the block the caret is on (`repeat` … `end repeat`).
    var matchedKeywordRanges: [NSRange] = [] {
        didSet { if matchedKeywordRanges != oldValue { needsDisplay = true } }
    }
    /// Words offered by completion (Esc) besides the script's own words.
    var completionVocabulary: [String] = []
    /// A library snippet was dropped: (snippet id, character index).
    var onSnippetDrop: ((String, Int) -> Void)?

    static let snippetPasteboardType = NSPasteboard.PasteboardType("com.hype.script-snippet")

    override func awakeFromNib() {
        super.awakeFromNib()
        registerSnippetDrops()
    }

    func registerSnippetDrops() {
        registerForDraggedTypes(registeredDraggedTypes + [Self.snippetPasteboardType])
    }

    // MARK: Placeholders & Tab

    /// Shift-Tab: previous placeholder, else outdent the line(s).
    override func insertBacktab(_ sender: Any?) {
        if selectPlaceholder(forward: false) { return }
        if let edit = ScriptEditorText.shiftIndent(text: string, selection: selectedRange(), right: false) {
            if shouldChangeText(in: edit.range, replacementString: edit.replacement) {
                textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
                didChangeText()
                setSelectedRange(edit.newSelection)
            }
        }
    }

    /// Select the next/previous `<#placeholder#>`; false when there are none.
    @discardableResult
    func selectPlaceholder(forward: Bool) -> Bool {
        guard let match = HypeTalkPlaceholder.next(in: string, after: selectedRange(), forward: forward) else { return false }
        setSelectedRange(match.range)
        scrollRangeToVisible(match.range)
        return true
    }

    // MARK: Completion (Esc / ⌥Esc)

    override func completions(forPartialWordRange charRange: NSRange, indexOfSelectedItem index: UnsafeMutablePointer<Int>) -> [String]? {
        let ns = string as NSString
        guard charRange.length > 0, NSMaxRange(charRange) <= ns.length else { return nil }
        let prefix = ns.substring(with: charRange).lowercased()
        var seen = Set<String>()
        var words: [String] = []
        let scriptWords = string.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 2 && $0.first?.isLetter == true }
        for word in completionVocabulary + scriptWords {
            let key = word.lowercased()
            guard key.hasPrefix(prefix), key != prefix, seen.insert(key).inserted else { continue }
            words.append(word)
        }
        index.pointee = -1
        return words.sorted { $0.count != $1.count ? $0.count < $1.count : $0.lowercased() < $1.lowercased() }
    }

    // MARK: Snippet drag and drop

    private func hasSnippet(_ info: NSDraggingInfo) -> Bool {
        info.draggingPasteboard.types?.contains(Self.snippetPasteboardType) == true
    }

    private func dropIndex(_ info: NSDraggingInfo) -> Int {
        let point = convert(info.draggingLocation, from: nil)
        return characterIndexForInsertion(at: point)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard hasSnippet(sender) else { return super.draggingEntered(sender) }
        window?.makeFirstResponder(self)
        setSelectedRange(NSRange(location: dropIndex(sender), length: 0))
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard hasSnippet(sender) else { return super.draggingUpdated(sender) }
        setSelectedRange(NSRange(location: dropIndex(sender), length: 0))
        return .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard hasSnippet(sender),
              let data = sender.draggingPasteboard.data(forType: Self.snippetPasteboardType),
              let id = String(data: data, encoding: .utf8) else {
            return super.performDragOperation(sender)
        }
        onSnippetDrop?(id, dropIndex(sender))
        return true
    }

    /// Line-start cache shared with the gutter; refreshed on every edit.
    private(set) var lineStarts: [Int] = [0]

    func refreshLineStarts() {
        lineStarts = ScriptEditorText.lineStarts(string as NSString)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        if let color = currentLineColor, selectedRange().length == 0 {
            let line = ScriptEditorText.lineIndex(containing: selectedRange().location, lineStarts: lineStarts) + 1
            if !errorLines.contains(line), let lineRect = fullWidthRect(forLine: line), lineRect.intersects(rect) {
                color.setFill()
                lineRect.fill()
            }
        }
        drawTokens(in: rect)
        guard !errorLines.isEmpty else { return }
        errorLineColor.setFill()
        for line in errorLines {
            if let lineRect = fullWidthRect(forLine: line), lineRect.intersects(rect) {
                lineRect.fill()
            }
        }
    }

    /// Rounded pills behind placeholders and the matched block keywords.
    private func drawTokens(in dirty: NSRect) {
        guard let layoutManager, let textContainer else { return }
        let length = (string as NSString).length
        func rects(for range: NSRange) -> [NSRect] {
            guard NSMaxRange(range) <= length, range.length > 0 else { return [] }
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var result: [NSRect] = []
            layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer) { rect, _ in
                result.append(rect.offsetBy(dx: self.textContainerOrigin.x, dy: self.textContainerOrigin.y))
            }
            return result
        }
        for range in matchedKeywordRanges {
            for rect in rects(for: range) where rect.intersects(dirty) {
                let path = NSBezierPath(roundedRect: rect.insetBy(dx: -1.5, dy: 0.5), xRadius: 3, yRadius: 3)
                accentColor.withAlphaComponent(0.14).setFill()
                path.fill()
                accentColor.withAlphaComponent(0.45).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        }
        for range in placeholderRanges {
            for rect in rects(for: range) where rect.intersects(dirty) {
                let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0, dy: 1), xRadius: 4, yRadius: 4)
                accentColor.withAlphaComponent(0.22).setFill()
                path.fill()
                accentColor.withAlphaComponent(0.5).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        }
    }

    /// The full-width rect covering every visual fragment of `line`.
    func fullWidthRect(forLine line: Int) -> NSRect? {
        guard let layoutManager, let textContainer else { return nil }
        let ns = string as NSString
        guard let range = ScriptEditorText.contentRange(ofLine: line, in: ns, lineStarts: lineStarts) else { return nil }
        var rect: NSRect
        if range.location >= ns.length {
            rect = layoutManager.extraLineFragmentRect
            if rect.isEmpty, ns.length == 0 {
                rect = NSRect(x: 0, y: 0, width: bounds.width, height: font.map { layoutManager.defaultLineHeight(for: $0) } ?? 16)
            }
        } else {
            let charRange = NSRange(location: range.location, length: max(1, range.length))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
            rect = layoutManager.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil)
            if glyphRange.length > 1 {
                let last = layoutManager.lineFragmentRect(forGlyphAt: NSMaxRange(glyphRange) - 1, effectiveRange: nil)
                rect = rect.union(last)
            }
        }
        _ = textContainer
        rect.origin.x = 0
        rect.size.width = bounds.width
        rect.origin.y += textContainerOrigin.y
        return rect
    }
}

// MARK: - Line-number gutter

/// Vertical ruler that draws line numbers beside the Script Editor, marks
/// lines with errors in red, emphasizes the caret's line, and selects a
/// line when its number is clicked.
final class HypeTalkLineNumberRulerView: NSRulerView {
    weak var codeView: HypeTalkCodeTextView?

    var errorLines: Set<Int> = [] {
        didSet { if errorLines != oldValue { needsDisplay = true } }
    }
    var currentLine: Int = 1 {
        didSet { if currentLine != oldValue { needsDisplay = true } }
    }
    var backgroundColor: NSColor = .textBackgroundColor { didSet { needsDisplay = true } }
    var numberColor: NSColor = .secondaryLabelColor { didSet { needsDisplay = true } }
    var currentNumberColor: NSColor = .labelColor { didSet { needsDisplay = true } }
    var errorColor: NSColor = .systemRed
    var separatorColor: NSColor = .separatorColor
    var numberFont: NSFont = .monospacedDigitSystemFont(ofSize: 10, weight: .regular) {
        didSet { updateThickness() }
    }

    init(textView: HypeTalkCodeTextView, scrollView: NSScrollView) {
        self.codeView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        // Since macOS 14 views don't clip their drawing by default. AppKit
        // can hand the ruler a dirty rect larger than its own bounds; left
        // unclipped, the gutter fill paints over the text view and the
        // toolbar above the scroll view.
        clipsToBounds = true
        updateThickness()
        setAccessibilityElement(true)
        setAccessibilityLabel("Line numbers")
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool { true }

    func textDidChange() {
        updateThickness()
        needsDisplay = true
    }

    private func updateThickness() {
        let lineCount = codeView?.lineStarts.count ?? 1
        let digits = max(3, String(lineCount).count)
        let sample = String(repeating: "8", count: digits) as NSString
        let width = sample.size(withAttributes: [.font: numberFont]).width
        let thickness = ceil(width + 22)  // number + marker + padding
        if abs(ruleThickness - thickness) > 0.5 {
            ruleThickness = thickness
        }
    }

    override func drawHashMarksAndLabels(in dirtyRect: NSRect) {
        let rect = dirtyRect.intersection(bounds)
        guard !rect.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: bounds).addClip()

        backgroundColor.setFill()
        rect.fill()
        separatorColor.setFill()
        NSRect(x: bounds.maxX - 1, y: rect.minY, width: 1, height: rect.height).fill()

        guard let textView = codeView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else { return }

        let ns = textView.string as NSString
        let starts = textView.lineStarts
        let yOffset = convert(NSPoint.zero, from: textView).y + textView.textContainerOrigin.y

        let visible = textView.visibleRect
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visible, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        var index = ScriptEditorText.lineIndex(containing: charRange.location, lineStarts: starts)

        while index < starts.count {
            let start = starts[index]
            if start > NSMaxRange(charRange) + 1 { break }
            let fragment: NSRect
            if start >= ns.length {
                fragment = layoutManager.extraLineFragmentRect.isEmpty && ns.length == 0
                    ? NSRect(x: 0, y: 0, width: 0, height: layoutManager.defaultLineHeight(for: textView.font ?? numberFont))
                    : layoutManager.extraLineFragmentRect
                if fragment.isEmpty { break }
            } else {
                let glyph = layoutManager.glyphIndexForCharacter(at: start)
                fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            drawNumber(index + 1, fragmentY: fragment.minY + yOffset, fragmentHeight: fragment.height)
            index += 1
        }
    }

    private func drawNumber(_ line: Int, fragmentY: CGFloat, fragmentHeight: CGFloat) {
        let isError = errorLines.contains(line)
        let isCurrent = line == currentLine
        let color = isError ? errorColor : (isCurrent ? currentNumberColor : numberColor)
        let font = isCurrent || isError
            ? NSFont.monospacedDigitSystemFont(ofSize: numberFont.pointSize, weight: .semibold)
            : numberFont
        let label = "\(line)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = label.size(withAttributes: attributes)
        let y = fragmentY + (fragmentHeight - size.height) / 2
        label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y), withAttributes: attributes)

        if isError {
            let diameter: CGFloat = 6
            let marker = NSRect(x: 4, y: fragmentY + (fragmentHeight - diameter) / 2, width: diameter, height: diameter)
            errorColor.setFill()
            NSBezierPath(ovalIn: marker).fill()
        }
    }

    /// Clicking a line number selects that whole line (shift extends).
    override func mouseDown(with event: NSEvent) {
        guard let textView = codeView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else { return }
        let local = convert(event.locationInWindow, from: nil)
        let inText = textView.convert(local, from: self)
        let point = NSPoint(x: 0, y: inText.y - textView.textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        let ns = textView.string as NSString
        let charIndex = ns.length == 0 ? 0 : layoutManager.characterIndexForGlyph(at: glyph)
        let lineRange = ns.lineRange(for: NSRange(location: min(charIndex, ns.length), length: 0))
        var selection = lineRange
        if event.modifierFlags.contains(.shift) {
            selection = NSUnionRange(textView.selectedRange(), lineRange)
        }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(selection)
    }
}

// MARK: - Editor controller

/// Imperative bridge from SwiftUI to the Script Editor's `NSTextView`:
/// undoable edits (so AI-applied scripts and formatting can be undone with
/// ⌘Z), navigation, find, and the caret position shown in the status bar.
@MainActor
final class ScriptEditorController: ObservableObject {
    @Published private(set) var caretLine: Int = 1
    @Published private(set) var caretColumn: Int = 1
    @Published private(set) var lineCount: Int = 1
    @Published private(set) var selectionLength: Int = 0

    private(set) weak var textView: HypeTalkCodeTextView?

    func attach(_ textView: HypeTalkCodeTextView) {
        self.textView = textView
        refreshCaret()
    }

    var text: String { textView?.string ?? "" }
    var selection: NSRange { textView?.selectedRange() ?? NSRange(location: 0, length: 0) }

    func refreshCaret() {
        guard let textView else { return }
        let starts = textView.lineStarts
        let location = textView.selectedRange().location
        let index = ScriptEditorText.lineIndex(containing: location, lineStarts: starts)
        let line = index + 1
        let column = location - starts[index] + 1
        if caretLine != line { caretLine = line }
        if caretColumn != column { caretColumn = column }
        if lineCount != starts.count { lineCount = starts.count }
        let length = textView.selectedRange().length
        if selectionLength != length { selectionLength = length }
    }

    /// Replace `range` with `replacement` as a single undoable edit.
    @discardableResult
    func replace(range: NSRange, with replacement: String, actionName: String, select newSelection: NSRange? = nil) -> Bool {
        guard let textView, let storage = textView.textStorage else { return false }
        let length = (textView.string as NSString).length
        guard range.location <= length, NSMaxRange(range) <= length else { return false }
        guard textView.shouldChangeText(in: range, replacementString: replacement) else { return false }
        storage.replaceCharacters(in: range, with: replacement)
        textView.didChangeText()
        textView.undoManager?.setActionName(actionName)
        let newLength = (textView.string as NSString).length
        if let newSelection, NSMaxRange(newSelection) <= newLength {
            textView.setSelectedRange(newSelection)
        }
        return true
    }

    /// Replace the whole script as one undoable edit.
    @discardableResult
    func replaceAll(with replacement: String, actionName: String) -> Bool {
        guard let textView else { return false }
        let current = textView.string
        guard current != replacement else { return true }
        let caret = min(textView.selectedRange().location, (replacement as NSString).length)
        return replace(
            range: NSRange(location: 0, length: (current as NSString).length),
            with: replacement,
            actionName: actionName,
            select: NSRange(location: caret, length: 0)
        )
    }

    /// Apply a snippet insertion plan as one undoable edit, then put the
    /// caret (or the first placeholder) where the user types next and make
    /// sure it is visible and focused.
    @discardableResult
    func apply(_ plan: HypeTalkSnippetInsertion.Plan, actionName: String) -> Bool {
        guard let textView else { return false }
        if plan.changesText {
            guard replace(range: plan.range, with: plan.replacement, actionName: actionName, select: plan.selection) else { return false }
        } else {
            textView.setSelectedRange(plan.selection)
        }
        textView.window?.makeFirstResponder(textView)
        let inserted = NSRange(location: plan.range.location, length: (plan.replacement as NSString).length)
        textView.scrollRangeToVisible(inserted)
        textView.scrollRangeToVisible(plan.selection)
        refreshCaret()
        return true
    }

    func apply(_ edit: ScriptEditorText.Edit?, actionName: String) {
        guard let edit else { NSSound.beep(); return }
        replace(range: edit.range, with: edit.replacement, actionName: actionName, select: edit.newSelection)
    }

    /// Scroll to and select 1-based `line` (its content, or just place the
    /// caret at its start when `selectLine` is false).
    func goToLine(_ line: Int, selectLine: Bool = true, column: Int? = nil, length: Int? = nil) {
        guard let textView else { return }
        let ns = textView.string as NSString
        let starts = textView.lineStarts
        let clamped = min(max(1, line), starts.count)
        guard let range = ScriptEditorText.contentRange(ofLine: clamped, in: ns, lineStarts: starts) else { return }
        var target = selectLine ? range : NSRange(location: range.location, length: 0)
        if let column, column >= 0, column <= range.length {
            let len = min(length ?? 0, range.length - column)
            target = NSRange(location: range.location + column, length: max(0, len))
        }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(target)
        textView.scrollRangeToVisible(target)
        textView.showFindIndicator(for: range.length > 0 ? range : target)
    }

    func showFind() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        textView.performTextFinderAction(item)
    }

    func showReplace() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showReplaceInterface.rawValue
        textView.performTextFinderAction(item)
    }

    func focus() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
    }
}
