import Testing
import Foundation
@testable import HypeCore

/// Applies a plan to `text` and returns the new text plus the selected text.
private func apply(_ plan: HypeTalkSnippetInsertion.Plan, to text: String) -> (text: String, selected: String, caret: Int) {
    let result = (text as NSString).replacingCharacters(in: plan.range, with: plan.replacement)
    let selected = (result as NSString).substring(with: plan.selection)
    return (result, selected, plan.selection.location)
}

private func snippet(_ id: String) -> HypeTalkSnippet {
    HypeTalkSnippetCatalog.snippet(id: id)!
}

/// Offset of the first occurrence of `marker` in `text` (UTF-16).
private func offset(of marker: String, in text: String) -> Int {
    (text as NSString).range(of: marker).location
}

@Suite("Snippet insertion — placement, indentation, caret")
struct HypeTalkSnippetInsertionTests {

    @Test("handler into an empty script replaces it and selects the body placeholder")
    func handlerIntoEmptyScript() {
        let plan = HypeTalkSnippetInsertion.plan(snippet("on-mouseUp"), in: "", selection: NSRange(location: 0, length: 0), defaultHandler: "mouseUp")
        let (text, selected, _) = apply(plan, to: "")
        #expect(text == "on mouseUp\n  <#statements#>\nend mouseUp")
        #expect(selected == "<#statements#>")
    }

    @Test("handler with the caret inside another handler goes after that handler, separated by a blank line")
    func handlerNeverNests() {
        let script = "on mouseUp\n  beep\nend mouseUp\n\non openCard\n  go next\nend openCard"
        let caret = offset(of: "beep", in: script)
        let plan = HypeTalkSnippetInsertion.plan(snippet("on-mouseEnter"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        let (text, selected, _) = apply(plan, to: script)
        #expect(text == "on mouseUp\n  beep\nend mouseUp\n\non mouseEnter\n  <#statements#>\nend mouseEnter\n\non openCard\n  go next\nend openCard")
        #expect(selected == "<#statements#>")
        #expect(plan.note == nil)
    }

    @Test("handler at the end of a script keeps one blank line before it")
    func handlerAppendedAtEnd() {
        let script = "on mouseUp\n  beep\nend mouseUp\n"
        let plan = HypeTalkSnippetInsertion.plan(snippet("on-idle"), in: script, selection: NSRange(location: (script as NSString).length, length: 0), defaultHandler: "mouseUp")
        let (text, _, _) = apply(plan, to: script)
        #expect(text == "on mouseUp\n  beep\nend mouseUp\n\non idle\n  <#statements#>\nend idle")
    }

    @Test("an existing handler is not duplicated; the caret moves into it")
    func existingHandlerJumps() {
        let script = "on openCard\n  go next\nend openCard\n\non mouseUp\n  beep\nend mouseUp"
        let plan = HypeTalkSnippetInsertion.plan(snippet("on-mouseUp"), in: script, selection: NSRange(location: 0, length: 0), defaultHandler: "mouseUp")
        #expect(!plan.changesText)
        #expect(plan.selection.location == offset(of: "beep", in: script) + 4)
        #expect(plan.note?.contains("on mouseUp") == true)
    }

    @Test("statement on a blank body line fills it at the block's indent")
    func statementFillsBlankLine() {
        let script = "on mouseUp\n  repeat 3 times\n    \n  end repeat\nend mouseUp"
        let caret = offset(of: "    \n", in: script) + 4
        let plan = HypeTalkSnippetInsertion.plan(snippet("beep"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        let (text, _, caretAfter) = apply(plan, to: script)
        #expect(text == "on mouseUp\n  repeat 3 times\n    beep\n  end repeat\nend mouseUp")
        #expect(caretAfter == offset(of: "    beep", in: text) + 8)
    }

    @Test("statement after a line that opens a block is indented one level deeper")
    func statementAfterOpener() {
        let script = "on mouseUp\n  if x then\n  end if\nend mouseUp"
        let caret = offset(of: "then", in: script) + 4
        let plan = HypeTalkSnippetInsertion.plan(snippet("answer"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        let (text, selected, _) = apply(plan, to: script)
        #expect(text == "on mouseUp\n  if x then\n    answer <#\"Hello!\"#>\n  end if\nend mouseUp")
        #expect(selected == "<#\"Hello!\"#>")
    }

    @Test("statement mid-line inserts below the current line, not inside it")
    func statementMidLine() {
        let script = "on mouseUp\n  put 1 into x\nend mouseUp"
        let caret = offset(of: "1 into", in: script)
        let plan = HypeTalkSnippetInsertion.plan(snippet("beep"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        #expect(apply(plan, to: script).text == "on mouseUp\n  put 1 into x\n  beep\nend mouseUp")
    }

    @Test("statement with the caret at a line's start inserts above it")
    func statementAtLineStart() {
        let script = "on mouseUp\n  put 1 into x\nend mouseUp"
        let caret = offset(of: "  put", in: script)
        let plan = HypeTalkSnippetInsertion.plan(snippet("beep"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        #expect(apply(plan, to: script).text == "on mouseUp\n  beep\n  put 1 into x\nend mouseUp")
    }

    @Test("statement on the handler's end line goes just above it")
    func statementOnEndLine() {
        let script = "on mouseUp\n  beep\nend mouseUp"
        let caret = offset(of: "end mouseUp", in: script) + 5
        let plan = HypeTalkSnippetInsertion.plan(snippet("go-next"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        #expect(apply(plan, to: script).text == "on mouseUp\n  beep\n  go next card\nend mouseUp")
    }

    @Test("statement into an empty script is wrapped in the target's default handler")
    func statementIntoEmptyScript() {
        let plan = HypeTalkSnippetInsertion.plan(snippet("beep"), in: "", selection: NSRange(location: 0, length: 0), defaultHandler: "openCard")
        #expect(apply(plan, to: "").text == "on openCard\n  beep\nend openCard")
        #expect(plan.note != nil)
    }

    @Test("statement outside every handler goes to the end of the default handler")
    func statementOutsideHandlers() {
        let script = "-- notes\n\non mouseUp\n  beep\nend mouseUp"
        let plan = HypeTalkSnippetInsertion.plan(snippet("go-next"), in: script, selection: NSRange(location: 0, length: 0), defaultHandler: "mouseUp")
        #expect(apply(plan, to: script).text == "-- notes\n\non mouseUp\n  beep\n  go next card\nend mouseUp")
        #expect(plan.note?.contains("outside") == true)
    }

    @Test("selected lines are wrapped by a block snippet and re-indented")
    func wrapSelection() {
        let script = "on mouseUp\n  beep\n  go next card\nend mouseUp"
        let start = offset(of: "  beep", in: script)
        let end = offset(of: "end mouseUp", in: script)
        let plan = HypeTalkSnippetInsertion.plan(snippet("repeat-times"), in: script, selection: NSRange(location: start, length: end - start), defaultHandler: "mouseUp")
        let (text, selected, _) = apply(plan, to: script)
        #expect(text == "on mouseUp\n  repeat <#10#> times\n    beep\n    go next card\n  end repeat\nend mouseUp")
        #expect(selected == "<#10#>")
    }

    @Test("expression replaces the selection and pads against adjacent words")
    func expressionInline() {
        let script = "on mouseUp\n  put into x\nend mouseUp"
        let caret = offset(of: "into", in: script) - 1
        let plan = HypeTalkSnippetInsertion.plan(snippet("random"), in: script, selection: NSRange(location: caret, length: 0), defaultHandler: "mouseUp")
        let (text, selected, _) = apply(plan, to: script)
        #expect(text == "on mouseUp\n  put random(<#6#>) into x\nend mouseUp")
        #expect(selected == "<#6#>")
    }
}

@Suite("Snippet catalog — every snippet produces valid HypeTalk")
struct HypeTalkSnippetCatalogTests {

    @Test("ids are unique and every category is displayed")
    func idsUnique() {
        let ids = HypeTalkSnippetCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for snippet in HypeTalkSnippetCatalog.all {
            #expect(HypeTalkSnippetCatalog.categories.contains(snippet.category), "\(snippet.id) has unknown category \(snippet.category)")
        }
        for id in ["button", "field", "card", "stack", "spriteArea", "node", "other"].compactMap(HypeTalkSnippetCatalog.TargetKind.init(rawValue:)).flatMap(HypeTalkSnippetCatalog.suggestedIDs(for:)) {
            #expect(HypeTalkSnippetCatalog.snippet(id: id) != nil, "suggested id \(id) missing")
        }
    }

    @Test("each snippet, inserted into a handler with placeholders filled, passes the syntax checker")
    func everySnippetIsValid() {
        let base = "on mouseUp\n  put 1 into x\nend mouseUp"
        let caret = NSRange(location: (base as NSString).range(of: "x\n").location + 1, length: 0)
        for snippet in HypeTalkSnippetCatalog.all {
            var source = snippet.code
            if snippet.kind == .expression {
                source = "put \(source) into y"
            }
            let template = snippet.kind == .expression
                ? HypeTalkSnippet(id: "t", title: "t", category: "Text", kind: .statement, summary: "", code: source)
                : snippet
            let plan = HypeTalkSnippetInsertion.plan(template, in: base, selection: caret, defaultHandler: "mouseUp")
            let inserted = (base as NSString).replacingCharacters(in: plan.range, with: plan.replacement)
            let filled = HypeTalkPlaceholder.filled(inserted) { label in
                // Keep quoted placeholders quoted, numbers numeric, names as identifiers.
                if label.hasPrefix("\"") { return label }
                if Double(label) != nil { return label }
                if label.contains(" ") || label.contains(",") { return label }
                return label.isEmpty ? "x" : label
            }
            let diagnostics = HypeTalkSyntaxChecker.check(filled)
            #expect(diagnostics.isEmpty, "\(snippet.id): \(diagnostics.map(\.formatted))\n\(filled)")
        }
    }

    @Test("search ranks title-prefix matches first")
    func searchRanking() {
        let results = HypeTalkSnippetCatalog.search("repeat")
        #expect(results.first?.title.hasPrefix("repeat") == true)
        #expect(HypeTalkSnippetCatalog.search("turtle").allSatisfy { $0.category == "Drawing" })
        #expect(HypeTalkSnippetCatalog.search("zzzz-no-match").isEmpty)
    }
}

@Suite("Placeholders and block structure")
struct HypeTalkPlaceholderAndBlockTests {

    @Test("placeholders are found in order and Tab wraps around")
    func placeholderNavigation() {
        let text = "repeat with <#i#> = 1 to <#10#>\n  <#statements#>\nend repeat"
        let all = HypeTalkPlaceholder.matches(in: text)
        #expect(all.map(\.label) == ["i", "10", "statements"])
        let afterLast = NSRange(location: (text as NSString).length, length: 0)
        #expect(HypeTalkPlaceholder.next(in: text, after: afterLast, forward: true)?.label == "i")
        #expect(HypeTalkPlaceholder.next(in: text, after: all[1].range, forward: true)?.label == "statements")
        #expect(HypeTalkPlaceholder.next(in: text, after: all[1].range, forward: false)?.label == "i")
        #expect(HypeTalkPlaceholder.containing(all[0].range.location + 2, in: text)?.label == "i")
        #expect(HypeTalkPlaceholder.containing(all[0].range.location, in: text) == nil)
    }

    @Test("an unfilled placeholder is reported by the syntax checker at its column")
    func checkerReportsPlaceholder() {
        let script = "on mouseUp\n  answer <#message#>\nend mouseUp"
        let diagnostics = HypeTalkSyntaxChecker.check(script)
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.line == 2)
        #expect(diagnostics.first?.column == 9)
        #expect(diagnostics.first?.length == 11)
        #expect(diagnostics.first?.message == "Fill in the placeholder “message”")
    }

    @Test("block structure pairs openers with their end lines")
    func blockPairs() {
        let script = "on mouseUp\n  repeat 2\n    if a then\n      beep\n    else\n      go next\n    end if\n  end repeat\nend mouseUp"
        let structure = HypeTalkBlockStructure(text: script)
        #expect(structure.blocks.count == 3)
        #expect(structure.block(touching: 4)?.kind == .ifBlock)
        #expect(structure.block(touching: 4)?.openLine == 2)
        #expect(structure.block(touching: 4)?.closeLine == 6)
        #expect(structure.block(touching: 8)?.handlerName == "mouseUp")
        #expect(structure.levels == [0, 1, 2, 3, 2, 3, 2, 1, 0])
    }
}

@Suite("Return key — auto-indent, dedent, auto-close")
struct HypeTalkReturnKeyTests {

    private func press(_ text: String, at marker: String) -> (String, Int) {
        let caret = (text as NSString).range(of: marker).location + (marker as NSString).length
        let result = HypeTalkReturnKey.result(in: text, selection: NSRange(location: caret, length: 0))!
        let new = (text as NSString).replacingCharacters(in: result.range, with: result.replacement)
        return (new, result.selection.location)
    }

    @Test("Return after a new handler header closes it and indents the body")
    func closesHandler() {
        let (text, caret) = press("on mouseUp", at: "on mouseUp")
        #expect(text == "on mouseUp\n  \nend mouseUp")
        #expect(caret == 13)
    }

    @Test("Return after `repeat` inside a handler adds end repeat at the loop's indent")
    func closesRepeat() {
        let (text, _) = press("on mouseUp\n  repeat 3 times\nend mouseUp", at: "repeat 3 times")
        #expect(text == "on mouseUp\n  repeat 3 times\n    \n  end repeat\nend mouseUp")
    }

    @Test("Return after an already-closed opener only indents")
    func noDuplicateClose() {
        let (text, _) = press("on mouseUp\n  beep\nend mouseUp", at: "on mouseUp")
        #expect(text == "on mouseUp\n  \n  beep\nend mouseUp")
    }

    @Test("Return on an `end if` line snaps it back to the if's indent")
    func dedentsEnd() {
        let (text, _) = press("on mouseUp\n  if a then\n    beep\n    end if\nend mouseUp", at: "    end if")
        #expect(text == "on mouseUp\n  if a then\n    beep\n  end if\n  \nend mouseUp")
    }

    @Test("Return at the start of an indented line keeps that line's indent")
    func returnAtLineStart() {
        let text = "on mouseUp\n  beep\nend mouseUp"
        let caret = (text as NSString).range(of: "  beep").location
        let result = HypeTalkReturnKey.result(in: text, selection: NSRange(location: caret, length: 0))!
        let new = (text as NSString).replacingCharacters(in: result.range, with: result.replacement)
        #expect(new == "on mouseUp\n\n  beep\nend mouseUp")
        #expect(result.selection.location == caret + 3)
    }

    @Test("Return in the middle of a line carries the rest to the new line at the same indent")
    func splitsLine() {
        let (text, _) = press("on mouseUp\n  put 1 into x\nend mouseUp", at: "put 1")
        #expect(text == "on mouseUp\n  put 1\n  into x\nend mouseUp")
    }
}
