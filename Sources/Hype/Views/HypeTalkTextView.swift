import SwiftUI
import AppKit
import HypeCore

/// NSTextView-based code editor with HypeTalk syntax highlighting.
///
/// **Theming**: reads `\.hypeTheme` from the SwiftUI environment and
/// applies its `scriptTheme` palette to background, foreground, and
/// every `TokenCategory` produced by `HypeTalkHighlighter`. When the
/// active theme changes (e.g. user picks a different theme in the
/// inspector), the editor re-tokenizes and re-applies attributes
/// the next time `updateNSView` runs. The `themeRevision` parameter
/// is incremented by the parent view to force a re-render even when
/// the underlying text hasn't changed.
///
/// The legacy "force light appearance, hard-coded black on white"
/// branch is gone — every visible color now comes from
/// `theme.scriptTheme`. `BuiltInThemes.system` reproduces the old
/// look so this is backward-compatible by default.
struct HypeTalkTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var selectedRange: NSRange
    var partNames: [String] = []
    /// 1-based line number to render with a red error background. When
    /// non-nil the line is highlighted and scrolled into view on the
    /// next `updateNSView` tick. `nil` clears any existing highlight.
    /// The binding lets `ScriptEditor` drop the highlight as soon as
    /// the user edits the script.
    var errorHighlightLine: Binding<Int?>? = nil
    var onTextChange: (() -> Void)? = nil
    var accessibilityIdentifier: String = HypeAccessibilityID.scriptEditorText
    /// The active theme's script-editor sub-palette. Drives every
    /// color and font decision. Defaults to the System theme so this
    /// view still works in previews/tests outside the document tree.
    var scriptTheme: HypeScriptTheme = BuiltInThemes.system.scriptTheme
    /// Syntax diagnostics for the current text. Their lines are always
    /// marked in the line-number gutter; when `showsInlineDiagnostics` is
    /// true they are also painted with a red line background and a squiggle
    /// under the offending token.
    var diagnostics: [HypeTalkDiagnostic] = []
    var showsInlineDiagnostics: Bool = false
    /// Imperative bridge (undoable edits, go-to-line, find, caret status).
    var controller: ScriptEditorController? = nil
    /// A library snippet was dropped on the editor: (snippet id, index).
    var onSnippetDrop: ((String, Int) -> Void)? = nil
    /// Extra words offered by completion (Esc).
    var completionVocabulary: [String] = []

    /// SF Mono at the theme's size — the system code font.
    static func editorFont(size: Double) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: CGFloat(size), weight: .regular)
    }

    /// A little extra leading makes dense scripts easier to scan.
    static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        return style
    }()

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.appearance = NSAppearance(named: .aqua)

        // Explicit TextKit 1: the gutter, line backgrounds, and squiggles
        // all use NSLayoutManager geometry.
        let textView = HypeTalkCodeTextView(usingTextLayoutManager: false)
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isRichText = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.textContainerInset = NSSize(width: 4, height: 8)

        // Apply the script theme's palette + font.
        let bg = scriptTheme.background.nsColor
        let fg = scriptTheme.foreground.nsColor
        textView.backgroundColor = bg
        textView.insertionPointColor = fg
        let font = Self.editorFont(size: scriptTheme.fontSize)
        textView.font = font
        textView.textColor = fg
        textView.defaultParagraphStyle = Self.paragraphStyle
        textView.typingAttributes = [.font: font, .foregroundColor: fg, .paragraphStyle: Self.paragraphStyle]
        textView.completionVocabulary = completionVocabulary
        textView.registerSnippetDrops()
        textView.onSnippetDrop = { [weak coordinator = context.coordinator] id, index in
            coordinator?.parent.onSnippetDrop?(id, index)
        }
        textView.delegate = context.coordinator
        textView.setAccessibilityElement(true)
        textView.setAccessibilityRole(.textArea)
        textView.setAccessibilityLabel("HypeTalk script")
        textView.setAccessibilityIdentifier(accessibilityIdentifier)

        // Configure text container
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]

        scrollView.documentView = textView

        context.coordinator.textView = textView
        textView.string = text
        textView.refreshLineStarts()

        // Line-number gutter.
        let ruler = HypeTalkLineNumberRulerView(textView: textView, scrollView: scrollView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        context.coordinator.ruler = ruler
        context.coordinator.applyGutterTheme(scriptTheme, textView: textView)
        context.coordinator.observeScrolling(of: scrollView)

        controller?.attach(textView)

        // Make first responder after window is ready
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? HypeTalkCodeTextView else { return }
        guard !context.coordinator.isUpdating else { return }
        if textView.string != text {
            context.coordinator.isUpdating = true
            textView.string = text
            textView.refreshLineStarts()
            context.coordinator.ruler?.textDidChange()
            // Restore selection if valid
            let maxLoc = (text as NSString).length
            if selectedRange.location <= maxLoc {
                textView.setSelectedRange(NSRange(location: min(selectedRange.location, maxLoc), length: 0))
            }
            context.coordinator.isUpdating = false
        }
        context.coordinator.parent = self
        textView.setAccessibilityIdentifier(accessibilityIdentifier)

        // Re-apply theme palette in case the active theme changed
        // since this view was created. Cheap because NSTextView's
        // background/textColor setters compare-and-skip when the
        // value is unchanged.
        let bg = scriptTheme.background.nsColor
        let fg = scriptTheme.foreground.nsColor
        if textView.backgroundColor != bg { textView.backgroundColor = bg }
        if textView.textColor != fg { textView.textColor = fg }
        textView.insertionPointColor = fg
        let font = Self.editorFont(size: scriptTheme.fontSize)
        if textView.font != font { textView.font = font }
        textView.typingAttributes = [.font: font, .foregroundColor: fg, .paragraphStyle: Self.paragraphStyle]
        if textView.completionVocabulary.count != completionVocabulary.count {
            textView.completionVocabulary = completionVocabulary
        }

        // Re-tokenize and re-color. NSTextStorage edits are batched
        // inside beginEditing/endEditing so the layout manager only
        // re-lays out once per pass.
        // Skip the full re-tokenize when neither the text nor the theme
        // changed — caret moves re-render the editor (status bar), and
        // keystrokes already re-highlight in textDidChange.
        if context.coordinator.highlightedText != textView.string
            || context.coordinator.highlightedTheme != scriptTheme {
            context.coordinator.applySyntaxHighlight(
                in: textView, scriptTheme: scriptTheme
            )
        }

        // Apply (or clear) the runtime-error line highlight. We do
        // this every update tick rather than only when the line
        // changes, because restoring the text above can wipe the
        // temporary attributes the layout manager was holding — so
        // a fresh application on every pass keeps the banner-and-
        // stripe state consistent with the binding.
        let requested = errorHighlightLine?.wrappedValue
        let current = context.coordinator.currentErrorLine
        if requested != current || requested != nil {
            // Repaint every pass (restoring text can wipe temporary
            // attributes) but only move the caret / scroll when the
            // requested line actually changes — otherwise every SwiftUI
            // update (e.g. the caret-position status bar) would yank the
            // caret back to the error line.
            context.coordinator.applyErrorHighlight(line: requested, in: textView, reveal: requested != current)
        }

        if let controller, controller.textView !== textView {
            controller.attach(textView)
        }
        context.coordinator.applyGutterTheme(scriptTheme, textView: textView)
        context.coordinator.applyDiagnostics(
            diagnostics,
            inline: showsInlineDiagnostics,
            runtimeLine: requested,
            in: textView
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: HypeTalkTextView
        var textView: HypeTalkCodeTextView?
        var ruler: HypeTalkLineNumberRulerView?
        var isUpdating = false
        private var appliedDiagnostics: [HypeTalkDiagnostic] = []
        private var appliedInline = false
        private var appliedRuntimeLine: Int?
        private var appliedTextLength = -1
        /// Text and theme the last syntax-highlight pass ran against.
        var highlightedText: String?
        var highlightedTheme: HypeScriptTheme?
        nonisolated(unsafe) private var scrollObserver: NSObjectProtocol?
        /// Last error line we painted, so we can diff against the
        /// incoming binding and avoid redundant layout-manager work
        /// on every text change. `nil` means no highlight is active.
        var currentErrorLine: Int? = nil

        init(parent: HypeTalkTextView) {
            self.parent = parent
        }

        deinit {
            if let scrollObserver {
                NotificationCenter.default.removeObserver(scrollObserver)
            }
        }

        /// Keep the gutter in step with scrolling.
        func observeScrolling(of scrollView: NSScrollView) {
            let clip = scrollView.contentView
            clip.postsBoundsChangedNotifications = true
            scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clip,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.ruler?.needsDisplay = true
                }
            }
        }

        /// Derive gutter and current-line colors from the script theme so
        /// the chrome follows theme swaps.
        func applyGutterTheme(_ theme: HypeScriptTheme, textView: HypeTalkCodeTextView) {
            let background = theme.background.nsColor.usingColorSpace(.sRGB) ?? theme.background.nsColor
            let foreground = theme.foreground.nsColor.usingColorSpace(.sRGB) ?? theme.foreground.nsColor
            let gutter = background.blended(withFraction: 0.05, of: foreground) ?? background
            textView.currentLineColor = foreground.withAlphaComponent(0.06)
            textView.errorLineColor = theme.error.nsColor.withAlphaComponent(0.18)
            guard let ruler else { return }
            if ruler.backgroundColor != gutter { ruler.backgroundColor = gutter }
            let number = foreground.withAlphaComponent(0.45)
            if ruler.numberColor != number { ruler.numberColor = number }
            if ruler.currentNumberColor != foreground { ruler.currentNumberColor = foreground }
            ruler.errorColor = theme.error.nsColor
            ruler.separatorColor = foreground.withAlphaComponent(0.12)
            let size = max(9, CGFloat(theme.fontSize) - 2)
            if ruler.numberFont.pointSize != size {
                ruler.numberFont = .monospacedDigitSystemFont(ofSize: size, weight: .regular)
            }
        }

        /// Gutter markers, error-line backgrounds, and squiggles for the
        /// current diagnostics. Re-applied whenever diagnostics, the inline
        /// flag, or the text length change (temporary attributes don't
        /// follow edits reliably).
        func applyDiagnostics(
            _ diagnostics: [HypeTalkDiagnostic],
            inline: Bool,
            runtimeLine: Int?,
            in textView: HypeTalkCodeTextView
        ) {
            let length = (textView.string as NSString).length
            guard diagnostics != appliedDiagnostics
                    || inline != appliedInline
                    || runtimeLine != appliedRuntimeLine
                    || length != appliedTextLength else { return }
            appliedDiagnostics = diagnostics
            appliedInline = inline
            appliedRuntimeLine = runtimeLine
            appliedTextLength = length

            var lines = Set(diagnostics.map(\.line))
            if let runtimeLine, runtimeLine > 0 { lines.insert(runtimeLine) }
            ruler?.errorLines = lines
            textView.errorLines = inline ? Set(diagnostics.map(\.line)) : []

            guard let layoutManager = textView.layoutManager else { return }
            let fullRange = NSRange(location: 0, length: length)
            layoutManager.removeTemporaryAttribute(.underlineStyle, forCharacterRange: fullRange)
            layoutManager.removeTemporaryAttribute(.underlineColor, forCharacterRange: fullRange)
            guard inline else { return }

            let ns = textView.string as NSString
            let starts = textView.lineStarts
            let underline = NSUnderlineStyle.thick.rawValue | NSUnderlineStyle.patternDot.rawValue
            for diagnostic in diagnostics {
                guard let lineRange = ScriptEditorText.contentRange(ofLine: diagnostic.line, in: ns, lineStarts: starts) else { continue }
                var range: NSRange?
                if let column = diagnostic.column, let tokenLength = diagnostic.length,
                   tokenLength > 0, column + tokenLength <= lineRange.length {
                    range = NSRange(location: lineRange.location + column, length: tokenLength)
                } else {
                    range = ScriptEditorText.trimmedContentRange(ofLine: diagnostic.line, in: ns, lineStarts: starts)
                }
                guard let range, range.length > 0 else { continue }
                layoutManager.addTemporaryAttributes(
                    [.underlineStyle: underline, .underlineColor: NSColor.systemRed],
                    forCharacterRange: range
                )
            }
        }

        /// Paint (or clear) a red error-line background on the
        /// NSTextView using the layout manager's temporary-
        /// attributes API. Temporary attributes are NSLayoutManager-
        /// scoped visual overlays that don't mutate the backing
        /// attributed string — exactly what we want for a transient
        /// runtime-error marker that vanishes as soon as the user
        /// edits.
        ///
        /// The line number is 1-based to match the ParseError /
        /// Token line numbering the rest of the HypeTalk stack
        /// uses. Passing `nil` (or a line <= 0) clears any existing
        /// highlight.
        func applyErrorHighlight(line: Int?, in textView: NSTextView, reveal: Bool = true) {
            guard let layoutManager = textView.layoutManager else { return }
            // Clear any prior highlight first.
            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            layoutManager.removeTemporaryAttribute(
                .backgroundColor,
                forCharacterRange: fullRange
            )

            guard let line = line, line > 0 else {
                currentErrorLine = nil
                return
            }
            guard let range = Self.characterRange(for: line, in: textView.string) else {
                currentErrorLine = nil
                return
            }
            // Use a translucent red so the surrounding code is still
            // readable through the highlight.
            let red = NSColor.red.withAlphaComponent(0.22)
            layoutManager.addTemporaryAttribute(
                .backgroundColor,
                value: red,
                forCharacterRange: range
            )
            // Scroll and select so the user's eye lands on the line.
            if reveal {
                textView.scrollRangeToVisible(range)
                textView.setSelectedRange(NSRange(location: range.location, length: 0))
            }
            currentErrorLine = line
        }

        /// Translate a 1-based line number into the NSRange of that
        /// line's characters inside `source`. Returns `nil` if the
        /// line number is out of bounds.
        ///
        /// Splits on `\n` without trimming, so empty lines and the
        /// final line-without-terminator both have defined ranges.
        private static func characterRange(for line: Int, in source: String) -> NSRange? {
            guard line >= 1 else { return nil }
            let nsString = source as NSString
            var currentLine = 1
            var rangeStart = 0
            var idx = 0
            let length = nsString.length
            while idx < length {
                if currentLine == line {
                    // Find end of this line (up to but not including \n)
                    var end = idx
                    while end < length {
                        let ch = nsString.character(at: end)
                        if ch == 0x0A { break }
                        end += 1
                    }
                    return NSRange(location: rangeStart, length: end - rangeStart)
                }
                // Advance to start of next line
                if nsString.character(at: idx) == 0x0A {
                    currentLine += 1
                    rangeStart = idx + 1
                }
                idx += 1
            }
            // Ran off the end — return the last line if requested
            if currentLine == line {
                return NSRange(location: rangeStart, length: length - rangeStart)
            }
            return nil
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdating, let tv = textView else { return }
            isUpdating = true
            parent.text = tv.string
            tv.refreshLineStarts()
            ruler?.textDidChange()
            parent.controller?.refreshCaret()
            // Re-tokenize on every keystroke so colors track the
            // user's edits live. The pass is fast (the highlighter
            // is a single linear scan) and NSTextStorage batching
            // collapses the layout-manager work into one pass.
            applySyntaxHighlight(in: tv, scriptTheme: parent.scriptTheme)
            parent.onTextChange?()
            isUpdating = false
        }

        /// Highlighter cached on the coordinator (it's a value type
        /// with no per-call setup, but holding the instance lets us
        /// extend it with stack-derived part names later without
        /// re-allocating per keystroke).
        private let highlighter = HypeTalkHighlighter()

        /// Tokenize the text view's current contents and apply per-
        /// token foreground colors derived from `scriptTheme`. Wraps
        /// every NSTextStorage edit in begin/endEditing so the
        /// layout manager re-lays out exactly once.
        ///
        /// This MUST run on the main actor (NSTextStorage is not
        /// thread-safe). It's called from `updateNSView` and
        /// `textDidChange`, both of which are already on the main
        /// thread by SwiftUI / AppKit contract.
        func applySyntaxHighlight(in textView: NSTextView, scriptTheme: HypeScriptTheme) {
            guard let storage = textView.textStorage else { return }
            let source = textView.string
            let nsSource = source as NSString
            let fullRange = NSRange(location: 0, length: nsSource.length)
            guard fullRange.length > 0 else {
                (textView as? HypeTalkCodeTextView)?.placeholderRanges = []
                return
            }

            let tokens = highlighter.highlight(source)
            highlightedText = source
            highlightedTheme = scriptTheme

            storage.beginEditing()
            // Reset to the theme's foreground first so any previously
            // colored run that's now plain text reverts. Run through
            // ensuringContrast so user themes with low-contrast
            // foregrounds get auto-darkened/lightened against the
            // editor background.
            let baseFGRef: ColorRef
            if case .hex(let bgHex) = scriptTheme.background {
                baseFGRef = scriptTheme.foreground.ensuringContrast(
                    against: bgHex, minRatio: 4.5
                )
            } else {
                baseFGRef = scriptTheme.foreground
            }
            let baseFG = baseFGRef.nsColor
            storage.removeAttribute(.foregroundColor, range: fullRange)
            storage.addAttribute(.foregroundColor, value: baseFG, range: fullRange)

            for token in tokens {
                let nsRange = NSRange(token.range, in: source)
                guard nsRange.location + nsRange.length <= nsSource.length else { continue }
                let color = Self.color(for: token.category, theme: scriptTheme).nsColor
                storage.addAttribute(.foregroundColor, value: color, range: nsRange)
            }
            storage.addAttribute(.paragraphStyle, value: HypeTalkTextView.paragraphStyle, range: fullRange)

            // Snippet placeholders: label in the base color, delimiters
            // faded so the token reads as one pill (drawn by the view).
            let placeholders = HypeTalkPlaceholder.matches(in: source)
            let faded = baseFG.withAlphaComponent(0.3)
            for match in placeholders {
                storage.addAttribute(.foregroundColor, value: baseFG, range: match.range)
                storage.addAttribute(.foregroundColor, value: faded, range: NSRange(location: match.range.location, length: 2))
                storage.addAttribute(.foregroundColor, value: faded, range: NSRange(location: NSMaxRange(match.range) - 2, length: 2))
            }
            storage.endEditing()
            (textView as? HypeTalkCodeTextView)?.placeholderRanges = placeholders.map(\.range)
        }

        /// Map a `HypeTalkHighlighter.TokenCategory` to a `ColorRef`
        /// from the script theme. Categories that don't have an
        /// exact 1:1 fall back to nearest-neighbor — e.g. `objectType`
        /// uses the property color (because object names in HypeTalk
        /// often appear in property-access positions like
        /// `the field of card`), and `constant` reuses the number
        /// literal color.
        ///
        /// Every returned color is run through `ensuringContrast`
        /// against the script theme's background, so user-authored
        /// themes (and AI-authored ones) can't drop a token color
        /// that becomes invisible on its own background — the
        /// renderer auto-darkens or auto-lightens until the WCAG
        /// AA bar (4.5:1) is met. This is belt-and-suspenders on
        /// top of the static built-in themes which are already
        /// audited via `ThemeContrastAuditTests`.
        private static func color(
            for category: TokenCategory,
            theme: HypeScriptTheme
        ) -> ColorRef {
            let raw: ColorRef
            switch category {
            case .keyword:        raw = theme.keyword
            case .command:        raw = theme.command
            case .objectType:     raw = theme.property
            case .constant:       raw = theme.numberLiteral
            case .stringLiteral:  raw = theme.stringLiteral
            case .numberLiteral:  raw = theme.numberLiteral
            case .comment:        raw = theme.comment
            case .operator_:      raw = theme.operatorSymbol
            case .plain:          raw = theme.foreground
            }
            // Resolve background to its hex form for the contrast
            // check. systemKey backgrounds skip auto-correction
            // (system handles its own contrast).
            guard case .hex(let bgHex) = theme.background else { return raw }
            return raw.ensuringContrast(against: bgHex, minRatio: 4.5)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = textView else { return }
            // Caret line drives the gutter emphasis and the current-line
            // band; repaint both even during programmatic updates.
            let line = ScriptEditorText.lineIndex(containing: tv.selectedRange().location, lineStarts: tv.lineStarts) + 1
            ruler?.currentLine = line
            tv.needsDisplay = true
            updateBlockMatch(in: tv, line: line - 1)
            parent.controller?.refreshCaret()
            guard !isUpdating else { return }
            parent.selectedRange = tv.selectedRange()
        }

        private var isInsertingText = false
        private var structureText: String?
        private var structure: HypeTalkBlockStructure?

        /// Outline the keywords of the block the caret is on (`repeat` …
        /// `end repeat`, `if` … `else` … `end if`, `on x` … `end x`).
        func updateBlockMatch(in tv: HypeTalkCodeTextView, line: Int) {
            guard tv.selectedRange().length == 0 else {
                tv.matchedKeywordRanges = []
                return
            }
            if structureText != tv.string {
                structureText = tv.string
                structure = HypeTalkBlockStructure(text: tv.string)
            }
            guard let structure, let block = structure.block(touching: line), let close = block.closeLine else {
                tv.matchedKeywordRanges = []
                return
            }
            let ns = tv.string as NSString
            let starts = tv.lineStarts
            tv.matchedKeywordRanges = ([block.openLine] + block.middleLines + [close]).compactMap { index in
                guard let range = ScriptEditorText.trimmedContentRange(ofLine: index + 1, in: ns, lineStarts: starts) else { return nil }
                let text = ns.substring(with: range)
                let words = text.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
                guard let first = words.first else { return nil }
                var length = first.utf16.count
                if first.lowercased() == "end", words.count > 1 {
                    length = (text as NSString).range(of: String(words[1])).location + words[1].utf16.count
                }
                return NSRange(location: range.location, length: length)
            }
        }

        /// Clicking inside a placeholder selects the whole token, so typing
        /// replaces it.
        func textView(_ textView: NSTextView, willChangeSelectionFromCharacterRange oldSelectedCharRange: NSRange, toCharacterRange newSelectedCharRange: NSRange) -> NSRange {
            guard newSelectedCharRange.length == 0, !isInsertingText,
                  let match = HypeTalkPlaceholder.containing(newSelectedCharRange.location, in: textView.string) else {
                return newSelectedCharRange
            }
            return match.range
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool {
            guard let text = text else { return true }
            // Prevent recursion — insertText triggers shouldChangeTextIn again
            guard !isInsertingText else { return true }

            // Tab → next placeholder, else 2 spaces
            if text == "\t", range.length == 0 || HypeTalkPlaceholder.matches(in: textView.string).contains(where: { $0.range == range }),
               (textView as? HypeTalkCodeTextView)?.selectPlaceholder(forward: true) == true {
                return false
            }
            if text == "\t" {
                isInsertingText = true
                textView.insertText("  ", replacementRange: range)
                isInsertingText = false
                return false
            }
            // Return → auto-indent; snap `end`/`else` lines back to their
            // block's indent; close a block the user just opened.
            if text == "\n", let result = HypeTalkReturnKey.result(in: textView.string, selection: range) {
                isInsertingText = true
                textView.insertText(result.replacement, replacementRange: result.range)
                textView.setSelectedRange(result.selection)
                isInsertingText = false
                return false
            }
            return true
        }
    }
}
