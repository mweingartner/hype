import Foundation
import Testing
@testable import Hype
@testable import HypeCore

@Suite("Script Editor text operations")
struct ScriptEditorTextTests {

    @Test("line starts and line lookup agree, including a trailing empty line")
    func lineMath() {
        let text = "on a\n  beep\nend a\n" as NSString
        let starts = ScriptEditorText.lineStarts(text)
        #expect(starts == [0, 5, 12, 18])
        #expect(ScriptEditorText.lineIndex(containing: 0, lineStarts: starts) == 0)
        #expect(ScriptEditorText.lineIndex(containing: 7, lineStarts: starts) == 1)
        #expect(ScriptEditorText.lineIndex(containing: 18, lineStarts: starts) == 3)
        #expect(ScriptEditorText.contentRange(ofLine: 2, in: text, lineStarts: starts) == NSRange(location: 5, length: 6))
        #expect(ScriptEditorText.contentRange(ofLine: 4, in: text, lineStarts: starts) == NSRange(location: 18, length: 0))
        #expect(ScriptEditorText.contentRange(ofLine: 5, in: text, lineStarts: starts) == nil)
        #expect(ScriptEditorText.trimmedContentRange(ofLine: 2, in: text, lineStarts: starts) == NSRange(location: 7, length: 4))
    }

    @Test("shift right and left indent every selected line by two spaces")
    func indentOutdent() throws {
        let text = "on a\nbeep\nend a"
        let selection = NSRange(location: 0, length: (text as NSString).length)
        let right = try #require(ScriptEditorText.shiftIndent(text: text, selection: selection, right: true))
        let indented = (text as NSString).replacingCharacters(in: right.range, with: right.replacement)
        #expect(indented == "  on a\n  beep\n  end a")

        let indentedSelection = NSRange(location: 0, length: (indented as NSString).length)
        let left = try #require(ScriptEditorText.shiftIndent(text: indented, selection: indentedSelection, right: false))
        #expect((indented as NSString).replacingCharacters(in: left.range, with: left.replacement) == text)
    }

    @Test("toggle comment comments then uncomments the caret's line")
    func toggleComment() throws {
        let text = "on a\n  beep\nend a"
        let caret = NSRange(location: 8, length: 0)  // inside "beep"
        let comment = try #require(ScriptEditorText.toggleComment(text: text, selection: caret))
        let commented = (text as NSString).replacingCharacters(in: comment.range, with: comment.replacement)
        #expect(commented == "on a\n  -- beep\nend a")

        let uncomment = try #require(ScriptEditorText.toggleComment(text: commented, selection: NSRange(location: 8, length: 0)))
        #expect((commented as NSString).replacingCharacters(in: uncomment.range, with: uncomment.replacement) == text)
    }

    @Test("format re-indents handlers, if/else chains, and repeats")
    func reformat() {
        let messy = """
            on mouseUp
            if x then
            beep
            else if y then
            put 1 into z
            else
            repeat 3 times
            beep
            end repeat
            end if
            if a then put 1 into b
            end mouseUp
            """
        let expected = """
            on mouseUp
              if x then
                beep
              else if y then
                put 1 into z
              else
                repeat 3 times
                  beep
                end repeat
              end if
              if a then put 1 into b
            end mouseUp
            """
        #expect(ScriptEditorText.reformat(messy) == expected)
    }

    @Test("handler outline lists on/function handlers with their lines")
    func handlerOutline() {
        let text = "-- header\non mouseUp\nend mouseUp\n\nfunction double n\n  return n * 2\nend double"
        let handlers = ScriptEditorText.handlers(in: text)
        #expect(handlers.map(\.name) == ["mouseUp", "double"])
        #expect(handlers.map(\.line) == [2, 5])
        #expect(handlers.map(\.keyword) == ["on", "function"])
    }

    @Test("Script AI system prompt requires the complete script in a hypetalk-script block")
    func systemPromptRequiresScriptFence() {
        let prompt = ScriptEditorAIPrompts.systemPrompt
        #expect(prompt.contains("```hypetalk-script"))
        #expect(prompt.contains("COMPLETE updated script"))
        #expect(prompt.contains("real HypeTalk parser"))
    }

    @Test("flattened fallback prompt keeps every turn in order")
    func flattenedPrompt() {
        let flattened = ScriptEditorAIPrompts.flattenedPrompt([
            OllamaMessage(role: "system", content: "sys"),
            OllamaMessage(role: "user", content: "write it"),
            OllamaMessage(role: "assistant", content: "draft"),
            OllamaMessage(role: "user", content: "fix line 2"),
        ])
        #expect(flattened == "USER:\nwrite it\n\nYOUR PREVIOUS REPLY:\ndraft\n\nUSER:\nfix line 2")
    }
}
