import Testing
import Foundation
@testable import HypeCore

@Suite("HypeTalkSyntaxChecker — multi-error syntax diagnostics")
struct HypeTalkSyntaxCheckerTests {

    // MARK: - Clean scripts

    @Test("valid script has no diagnostics")
    func validScriptIsClean() {
        let script = """
            on mouseUp
              put 1 into x
              if x > 0 then
                beep
              end if
            end mouseUp
            """
        #expect(HypeTalkSyntaxChecker.check(script) == [])
        #expect(HypeTalkSyntaxChecker.isValid(script))
    }

    @Test("empty and whitespace-only scripts are clean")
    func emptyIsClean() {
        #expect(HypeTalkSyntaxChecker.check("") == [])
        #expect(HypeTalkSyntaxChecker.check("  \n\n  ") == [])
    }

    // MARK: - Parser fix: parenthesized first command argument

    @Test("user command with a parenthesized first argument parses as a command")
    func parenthesizedFirstArgumentCommand() throws {
        let script = """
            on drawTree cx
              drawDot (cx - 10), (cx + 4), 10, "#FF2D55"
            end drawTree
            """
        var lexer = Lexer(source: script)
        var parser = Parser(tokens: lexer.tokenize())
        let parsed = try parser.parse()
        let body = try #require(parsed.handlers.first?.body)
        guard case .externalCommand(let name, let arguments) = body.first else {
            Issue.record("Expected an externalCommand statement, got \(String(describing: body.first))")
            return
        }
        #expect(name == "drawDot")
        #expect(arguments.count == 4)
    }

    @Test("parenthesized call without a following comma keeps its expression parse")
    func parenthesizedCallWithoutCommaUnchanged() throws {
        let script = """
            on mouseUp
              doThing (3)
            end mouseUp
            """
        var lexer = Lexer(source: script)
        var parser = Parser(tokens: lexer.tokenize())
        let parsed = try parser.parse()
        guard case .expressionStatement = parsed.handlers.first?.body.first else {
            Issue.record("Expected the original expression-statement parse")
            return
        }
    }

    // MARK: - Structural errors

    @Test("unclosed final handler is reported at its 'on' line with a fix hint")
    func unclosedFinalHandler() {
        let script = """
            on mouseUp
              beep
            end mouseUp

            on drawStar size
              forward size
              right 144
            """
        let diagnostics = HypeTalkSyntaxChecker.check(script)
        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.line == 5)
        #expect(diagnostics.first?.message.contains("'drawStar' is never closed") == true)
        #expect(diagnostics.first?.message.contains("end drawStar") == true)
    }

    @Test("handler left open before the next 'on' is reported")
    func unclosedHandlerBeforeNextHandler() {
        let script = """
            on first
              beep

            on second
              beep
            end second
            """
        let diagnostics = HypeTalkSyntaxChecker.check(script)
        #expect(diagnostics.map(\.line) == [1])
        #expect(diagnostics.first?.message.contains("before line 4") == true)
    }

    @Test("a mismatched end name the interpreter accepts is not reported (checker never out-rejects the parser)")
    func mismatchedEndAcceptedByParser() {
        let script = """
            on mouseUp
              beep
            end mouseDown
            """
        #expect(HypeTalkSyntaxChecker.check(script) == [])
    }

    @Test("a mismatched end is reported when the script fails to parse for another reason")
    func mismatchedEndReportedWhenScriptFails() {
        let script = """
            on mouseUp
              beep
            end mouseDown

            on openCard
              put 1 + into x
            end openCard
            """
        let diagnostics = HypeTalkSyntaxChecker.check(script)
        #expect(diagnostics.map(\.line) == [3, 6])
        #expect(diagnostics.first?.message.contains("expected 'end mouseUp'") == true)
    }

    @Test("code before the first handler is reported")
    func orphanCodeBeforeHandler() {
        let script = """
            put 1 into x
            on mouseUp
              beep
            end mouseUp
            """
        let diagnostics = HypeTalkSyntaxChecker.check(script)
        #expect(diagnostics.map(\.line) == [1])
        #expect(diagnostics.first?.message.contains("inside a handler") == true)
    }

    // MARK: - Multiple errors

    @Test("errors in different handlers are all reported, each on its own line")
    func errorsAcrossHandlers() {
        let script = """
            on mouseUp
              put 1 + into x
            end mouseUp

            on mouseDown
              put into y
            end mouseDown
            """
        let lines = HypeTalkSyntaxChecker.check(script).map(\.line)
        #expect(lines == [2, 6])
    }

    @Test("several independent errors in one handler are all reported")
    func multipleErrorsInOneHandler() {
        let script = """
            on mouseUp
              put 1 into x
              put , into y
              beep
              put 2 + into z
              add 1 to x
            end mouseUp
            """
        let lines = HypeTalkSyntaxChecker.check(script).map(\.line)
        #expect(lines == [3, 5])
    }

    @Test("a misspelled block opener does not produce a cascade error for its end if")
    func misspelledOpenerNoCascade() {
        let script = """
            on mouseUp
              iff x > 10 then
                beep
              end if
            end mouseUp
            """
        let diagnostics = HypeTalkSyntaxChecker.check(script)
        #expect(diagnostics.count == 1)
    }

    @Test("diagnostic locates the offending token for underlining")
    func tokenColumn() throws {
        let script = """
            on mouseUp
              put max(1, 2) , into x
            end mouseUp
            """
        let diagnostic = try #require(HypeTalkSyntaxChecker.check(script).first)
        #expect(diagnostic.line == 2)
        let line = script.components(separatedBy: "\n")[1] as NSString
        let column = try #require(diagnostic.column)
        let length = try #require(diagnostic.length)
        #expect(line.substring(with: NSRange(location: column, length: length)) == ",")
    }

    @Test("formatted diagnostic carries the line prefix used in AI feedback")
    func formattedPrefix() {
        let diagnostic = HypeTalkDiagnostic(line: 37, message: "Expected expression")
        #expect(diagnostic.formatted == "Line 37: Expected expression")
    }

    // MARK: - Regression: the turtle-graphics tree script

    /// Reduced from a real AI-written script that failed with
    /// "Line 37: expected expression, got ','": user-defined drawing
    /// commands called with a parenthesized first argument. The fixture
    /// also leaves its final handler unclosed (as a truncated model reply
    /// would) to exercise the structural pass.
    static let treeScript = """
        on mouseUp
          put value(the width of this stack) into stackW
          if stackW <= 0 then exit mouseUp
          clean
          send "drawTree " & (stackW / 2) && stackW to me
        end mouseUp

        on drawTree cx, stackW
          put stackW * 0.5 into foliageH
          -- snow base
          drawFilledCircle cx, (foliageH + 30), foliageH * 0.18, "#FFFFFF", "#D6ECFF", 2
          drawFilledCircle (cx - foliageH * 0.18), (foliageH + 40), foliageH * 0.14, "#FFFFFF", "#D6ECFF", 2
          dotAt (cx), (foliageH - 11), 6, "#FFFFFF"
          drawStar cx, (foliageH * 0.08), foliageH * 0.06, "#FFD60A", "#B8860B", 2
        end drawTree

        on drawFilledCircle x, y, r, fillHex, strokeHex, strokeW
          if r <= 0 then exit drawFilledCircle
          setFillColor fillHex
          setPenColor strokeHex
          setPenWidth strokeW
          penUp
          setPos x, y
          penDown
          beginFill
            circle r
          endFill
          penUp
        end drawFilledCircle

        on dotAt x, y, d, colorHex
          setFillColor colorHex
          penUp
          setPos x, y
          dot d
        end dotAt

        on drawStar centerX, centerY, size, fillHex, strokeHex, strokeW
          put size * 2.1 into len
          penUp
          setPos centerX, (centerY - size)
          setHeading 90
          back (len / 2)
          penDown
          beginFill
            repeat 5 times
              forward len
              right 144
            end repeat
          endFill
          penUp
        """

    @Test("tree script: parenthesized command calls are accepted; only the missing end is reported")
    func treeScriptRegression() {
        let diagnostics = HypeTalkSyntaxChecker.check(Self.treeScript)
        #expect(diagnostics.count == 1)
        let diagnostic = diagnostics.first
        #expect(diagnostic?.line == 38)
        #expect(diagnostic?.message.contains("end drawStar") == true)
    }

    @Test("tree script parses once its final handler is closed")
    func treeScriptFixed() {
        #expect(HypeTalkSyntaxChecker.check(Self.treeScript + "\nend drawStar") == [])
    }

    // MARK: - Validator integration

    @Test("host validator reports every syntax error, not just the first")
    func validatorReportsAllSyntaxErrors() {
        let script = """
            on mouseUp
              put 1 + into x
            end mouseUp

            on mouseDown
              put into y
            end mouseDown
            """
        let failures = HypeTalkScriptValidator().validateSyntax(script)
        #expect(failures.map(\.line) == [2, 6])
        #expect(failures.allSatisfy { $0.kind == .syntax && $0.message.hasPrefix("Line ") })
    }
}
