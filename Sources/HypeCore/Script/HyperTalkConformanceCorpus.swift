import Foundation

/// A suite of original HyperTalk programs, each with the exact result
/// classic HyperCard semantics produce, used to harden Hype's interpreter.
///
/// Every case defines `function runTest` (plus any helper handlers) and
/// returns a single string. The same corpus drives three things:
/// - `HyperTalkConformanceTests` (exact comparison, run in CI),
/// - `hypetalk --conformance` (prints pass/fail per case),
/// - the "HyperTalk Conformance Deck" stack (`hypetalk --write-conformance-deck`),
///   one card per case with Run / Run All buttons, for interactive testing.
///
/// Expected values use `\n` for `return` and `\t` for `tab`, matching Hype's
/// constants. Cases cover chunk expressions, string and math operators,
/// precedence, control flow, handler/message semantics, sorting, and larger
/// "real program" integrations modeled on idioms common in classic stacks.
public struct HyperTalkConformanceCase: Sendable, Identifiable, Equatable {
    public let id: String
    public let category: String
    public let title: String
    /// Handlers; must define `function runTest`.
    public let script: String
    public let expected: String

    public init(id: String, category: String, title: String, script: String, expected: String) {
        self.id = id
        self.category = category
        self.title = title
        self.script = script
        self.expected = expected
    }
}

public enum HyperTalkConformanceCorpus {

    public static let cases: [HyperTalkConformanceCase] =
        chunkCases + stringCases + mathCases + controlCases + handlerCases + sortCases + programCases

    // MARK: - Chunk expressions

    static let chunkCases: [HyperTalkConformanceCase] = [
        .init(id: "chunk.nested-read", category: "Chunks", title: "Nested char/word/line read", script: """
            function runTest
              put "alpha beta gamma" & return & "one,two,three" & return & "x y z" into v
              return char 2 to 4 of word 2 of line 1 of v
            end runTest
            """, expected: "eta"),
        .init(id: "chunk.last-range-count", category: "Chunks", title: "last item, item ranges, number of items", script: """
            function runTest
              put "a,b,c,d" into v
              return the last item of v & "|" & item 2 to 3 of v & "|" & the number of items in v
            end runTest
            """, expected: "d|b,c|4"),
        .init(id: "chunk.ordinals", category: "Chunks", title: "Ordinal and middle chunks", script: """
            function runTest
              return the third word of "a b c d" & the second char of "xyz" & the middle item of "1,2,3,4,5"
            end runTest
            """, expected: "cy3"),
        .init(id: "chunk.put-extends", category: "Chunks", title: "put into a missing item pads with delimiters", script: """
            function runTest
              put "a,b" into v
              put "e" into item 5 of v
              return v
            end runTest
            """, expected: "a,b,,,e"),
        .init(id: "chunk.put-line-extends", category: "Chunks", title: "put into a missing line pads with returns", script: """
            function runTest
              put "one" into v
              put "three" into line 3 of v
              return v
            end runTest
            """, expected: "one\n\nthree"),
        .init(id: "chunk.before-after", category: "Chunks", title: "put before/after chunks and containers", script: """
            function runTest
              put "hello world" into v
              put "big " before word 2 of v
              put "!" after v
              put ">" before char 1 of v
              return v
            end runTest
            """, expected: ">hello big world!"),
        .init(id: "chunk.delete-word", category: "Chunks", title: "delete word removes its separator", script: """
            function runTest
              put "one two three four" into v
              delete word 2 of v
              return v
            end runTest
            """, expected: "one three four"),
        .init(id: "chunk.delete-item-line", category: "Chunks", title: "delete item and delete line", script: """
            function runTest
              put "a,b,c" into v
              delete item 2 of v
              put "l1" & return & "l2" & return & "l3" into w
              delete line 2 of w
              return v & "|" & w
            end runTest
            """, expected: "a,c|l1\nl3"),
        .init(id: "chunk.item-delimiter", category: "Chunks", title: "Custom itemDelimiter", script: """
            function runTest
              set the itemDelimiter to "/"
              put "usr/local/bin" into p
              put the last item of p into a
              put the number of items of p into n
              set the itemDelimiter to ","
              return a & ":" & n & ":" & the number of items of p
            end runTest
            """, expected: "bin:3:1"),
        .init(id: "chunk.words-whitespace", category: "Chunks", title: "Words split on runs of whitespace", script: """
            function runTest
              put "  lots   of    space  " into v
              put "a" & return & "b c" into w
              return the number of words in v & ":" & word 2 of v & ":" & the number of words of w
            end runTest
            """, expected: "3:of:3"),
        .init(id: "chunk.of-number", category: "Chunks", title: "Chunks of a number", script: """
            function runTest
              return char 2 of 12345 & word 2 of 3.14 & item 1 of 7
            end runTest
            """, expected: "27"),
        .init(id: "chunk.out-of-range", category: "Chunks", title: "Out-of-range chunks are empty", script: """
            function runTest
              put "abc" into v
              return "[" & char 10 of v & "][" & word 5 of "a b" & "][" & item 3 of "x,y" & "]"
            end runTest
            """, expected: "[][][]"),
        .init(id: "chunk.line-range", category: "Chunks", title: "Line ranges keep inner returns", script: """
            function runTest
              put "a" & return & "b" & return & "c" & return & "d" into v
              return line 2 to 3 of v
            end runTest
            """, expected: "b\nc"),
        .init(id: "chunk.trailing-delimiters", category: "Chunks", title: "Trailing return / comma do not add a chunk", script: """
            function runTest
              put "a" & return & "b" & return into v
              return the number of lines in v & ":" & the number of items of "a," & ":" & the number of items of empty
            end runTest
            """, expected: "2:1:0"),
        .init(id: "chunk.field", category: "Chunks", title: "Chunk put into a field", script: """
            function runTest
              put "red green blue" into field "Scratch"
              put "GREEN" into word 2 of field "Scratch"
              return field "Scratch" & ":" & the number of words of field "Scratch"
            end runTest
            """, expected: "red GREEN blue:3"),
        .init(id: "chunk.arithmetic-on-item", category: "Chunks", title: "add/multiply into chunks", script: """
            function runTest
              put "1,2,3" into v
              add 10 to item 2 of v
              multiply item 3 of v by 4
              return v
            end runTest
            """, expected: "1,12,12"),
        // Hype extension (LiveCode-style): negative positions count from the end.
        .init(id: "chunk.negative-index", category: "Chunks", title: "Negative positions count from the end", script: """
            function runTest
              put "a,b,c,d" into v
              return item -1 of v & "|" & item -2 of v & "|" & items 2 to -1 of v & "|" & char -3 to -1 of "hello" & "|" & word -1 of "one two three"
            end runTest
            """, expected: "d|c|b,c,d|llo|three"),
        .init(id: "chunk.negative-write", category: "Chunks", title: "put / delete at negative positions", script: """
            function runTest
              put "a,b,c" into v
              put "Z" into item -1 of v
              put "x y z" into w
              delete word -2 of w
              return v & "|" & w
            end runTest
            """, expected: "a,b,Z|x z"),
        .init(id: "chunk.any", category: "Chunks", title: "any picks an existing element", script: """
            function runTest
              put any item of "red,green,blue" into c
              return (c is not empty) and (c is in "red,green,blue")
            end runTest
            """, expected: "true"),
        .init(id: "chunk.state-vector", category: "Chunks", title: "Digit string as a state vector (Myst idiom)", script: """
            function runTest
              put "0000" into g
              put 1 into char 3 of g
              return g & "," & (char 3 of g = 1) & "," & (char 1 of g = 0)
            end runTest
            """, expected: "0010,true,true"),
        .init(id: "chunk.delete-backwards", category: "Chunks", title: "Delete lines in a backwards loop", script: """
            function runTest
              put "keep" & return & "drop" & return & "keep" & return & "drop" into v
              repeat with i = the number of lines of v down to 1
                if line i of v is "drop" then delete line i of v
              end repeat
              return v
            end runTest
            """, expected: "keep\nkeep"),
        .init(id: "chunk.itemdel-no-the", category: "Chunks", title: "set itemDelimiter without 'the'", script: """
            function runTest
              set itemDelimiter to "|"
              put item 2 of "name|rect|loc" into r
              set itemDelimiter to comma
              return r & "," & item 2 of "x,y"
            end runTest
            """, expected: "rect,y"),
    ]

    // MARK: - Strings & operators

    static let stringCases: [HyperTalkConformanceCase] = [
        .init(id: "string.offset", category: "Strings", title: "offset() found and not found", script: """
            function runTest
              return offset("lo", "hello world") & "," & offset("zz", "abc")
            end runTest
            """, expected: "4,0"),
        .init(id: "string.length", category: "Strings", title: "length forms", script: """
            function runTest
              return length("") & "," & the length of "four" & "," & length(12.5)
            end runTest
            """, expected: "0,4,4"),
        .init(id: "string.char-codes", category: "Strings", title: "charToNum / numToChar", script: """
            function runTest
              return charToNum("a") & numToChar(66) & the charToNum of "0"
            end runTest
            """, expected: "97B48"),
        .init(id: "string.containment", category: "Strings", title: "contains / is in / is not in are case-insensitive", script: """
            function runTest
              return ("World" is in "hello world") & "," & ("x" is not in "abc") & "," & ("abc" contains "B")
            end runTest
            """, expected: "true,true,true"),
        .init(id: "string.concat", category: "Strings", title: "& and && concatenation", script: """
            function runTest
              return "a" && "b" & "c" && 1 + 2
            end runTest
            """, expected: "a bc 3"),
        .init(id: "string.constants", category: "Strings", title: "Character constants", script: """
            function runTest
              return quote & "q" & quote & tab & "t" & comma & space & "s" & colon & empty
            end runTest
            """, expected: "\"q\"\tt, s:"),
        .init(id: "string.compare-case", category: "Strings", title: "String comparison ignores case", script: """
            function runTest
              return ("ABC" = "abc") & "," & ("abc" < "abd") & "," & ("Zebra" > "apple") & "," & ("a" <> "A")
            end runTest
            """, expected: "true,true,true,false"),
        .init(id: "string.compare-numeric", category: "Strings", title: "Numeric strings compare as numbers", script: """
            function runTest
              return ("1.0" = 1) & "," & ("01" is "1") & "," & (" 7" = 7) & "," & ("10" > "9")
            end runTest
            """, expected: "true,true,true,true"),
        .init(id: "string.comment-in-literal", category: "Strings", title: "-- inside a string is not a comment", script: """
            function runTest
              put "a--b" into x -- trailing comment
              return x
            end runTest
            """, expected: "a--b"),
        // Unquoted object names (`field Scratch`) resolve like quoted ones, as in
        // classic stacks. Deliberate Hype deviation: a never-assigned local reads
        // as empty rather than as its own name, so accumulator idioms like
        // `put r & x into r` work without an explicit `put empty into r`.
        .init(id: "string.unquoted-names", category: "Strings", title: "Unquoted object names; unassigned locals are empty", script: """
            function runTest
              put "hi" into field Scratch
              return field "Scratch" & "," & the length of neverAssigned & "," & (neverAssigned is empty)
            end runTest
            """, expected: "hi,0,true"),
        .init(id: "string.is-a", category: "Strings", title: "is a number / integer / is not a", script: """
            function runTest
              return (5 is a number) & (x is a number) & (3 is an integer) & (3.5 is an integer) & ("abc" is not a number)
            end runTest
            """, expected: "truefalsetruefalsetrue"),
        .init(id: "string.continuation", category: "Strings", title: "¬ and \\ line continuation", script: """
            function runTest
              put "a" & ¬
                  "b" into r
              put r & \\
                  "c" into r
              return r
            end runTest
            """, expected: "abc"),
        .init(id: "string.empty-checks", category: "Strings", title: "empty comparisons", script: """
            function runTest
              put empty into v
              return (v is empty) & "," & (v = "") & "," & (the length of v) & "," & (" " is empty)
            end runTest
            """, expected: "true,true,0,false"),
        .init(id: "string.keyword-variables", category: "Strings", title: "Command words and nouns as variable names", script: """
            function runTest
              put 200 into status
              put "ok" into body
              put "x.txt" into file
              put "r1" into report
              return status && body && file && report
            end runTest
            """, expected: "200 ok x.txt r1"),
    ]

    // MARK: - Math & precedence

    static let mathCases: [HyperTalkConformanceCase] = [
        .init(id: "math.precedence", category: "Math", title: "Arithmetic precedence", script: """
            function runTest
              return 2 + 3 * 4 & "," & (2 + 3) * 4 & "," & 2 ^ 10 & "," & 20 - 6 / 2 - 1
            end runTest
            """, expected: "14,20,1024,16"),
        .init(id: "math.unary-minus", category: "Math", title: "Unary minus binds tighter than ^", script: """
            function runTest
              return -2 ^ 2 & "," & -(2 ^ 2) & "," & 3 - -2
            end runTest
            """, expected: "4,-4,5"),
        .init(id: "math.div-mod", category: "Math", title: "div and mod", script: """
            function runTest
              return 7 div 2 & "," & 7 mod 3 & "," & 100 div 13 & "," & 100 mod 19 & "," & 6 mod 3
            end runTest
            """, expected: "3,1,7,5,0"),
        // Hype keeps 15 significant digits on every arithmetic result (values are
        // strings, so HyperCard's display-only "0.######" would lose precision in
        // chained math); binary noise like 0.30000000000000004 never appears.
        .init(id: "math.number-format", category: "Math", title: "Number formatting (15 significant digits, no float noise)", script: """
            function runTest
              return 10 / 4 & "," & 1 / 3 & "," & 6 / 2 & "," & 0.1 + 0.2 & "," & 2 ^ 31 + 1
            end runTest
            """, expected: "2.5,0.333333333333333,3,0.3,2147483649"),
        .init(id: "math.round", category: "Math", title: "round is half-to-even; trunc truncates", script: """
            function runTest
              return round(2.5) & "," & round(3.5) & "," & round(-2.5) & "," & round(2.6) & "," & trunc(-2.7) & "," & the round of 5.5 + 3
            end runTest
            """, expected: "2,4,-2,3,-2,9"),
        .init(id: "math.list-functions", category: "Math", title: "average / max / min over lists", script: """
            function runTest
              put "5,1,7" into nums
              return average(1, 2, 3, 6) & "," & max(3, 9, 2) & "," & min(nums) & "," & max(nums)
            end runTest
            """, expected: "3,9,1,7"),
        .init(id: "math.the-of-factor", category: "Math", title: "the f of x binds to a factor", script: """
            function runTest
              return the abs of -10 + 2 & "," & abs(-10 + 2) & "," & the sqrt of 16 * 2
            end runTest
            """, expected: "12,8,8"),
        .init(id: "math.commands", category: "Math", title: "add / subtract / multiply / divide commands", script: """
            function runTest
              put 10 into n
              add 5 to n
              subtract 3 from n
              multiply n by 2
              divide n by 8
              return n
            end runTest
            """, expected: "3"),
        .init(id: "math.compare-concat", category: "Math", title: "Comparison binds looser than &", script: """
            function runTest
              return ("a" & "b" = "ab") & "," & (1 + 1 = 2) & "," & (2 > 1 and 3 > 2) & "," & not (1 = 2)
            end runTest
            """, expected: "true,true,true,true"),
        .init(id: "math.concat-precedence", category: "Math", title: "& binds looser than + on both sides", script: """
            function runTest
              return ("a" & 1 + 2) & "," & (1 + 2 & 3)
            end runTest
            """, expected: "a3,33"),
        .init(id: "math.clamp", category: "Math", title: "min(max(…)) clamps written into items (Myst idiom)", script: """
            function runTest
              put "700,5" into p
              put min(524, max(15, item 1 of p)) into item 1 of p
              put min(524, max(15, item 2 of p)) into item 2 of p
              return p
            end runTest
            """, expected: "524,15"),
    ]

    // MARK: - Control flow

    static let controlCases: [HyperTalkConformanceCase] = [
        .init(id: "control.repeat-down", category: "Control", title: "repeat with … down to", script: """
            function runTest
              repeat with i = 5 down to 1
                put i after r
              end repeat
              return r
            end runTest
            """, expected: "54321"),
        .init(id: "control.repeat-forms", category: "Control", title: "repeat N / times / while / until", script: """
            function runTest
              put 0 into a
              repeat 3 times
                add 1 to a
              end repeat
              repeat 2
                add 10 to a
              end repeat
              put 0 into b
              repeat while b < 5
                add 2 to b
              end repeat
              put 0 into c
              repeat until c >= 3
                add 1 to c
              end repeat
              return a & "," & b & "," & c
            end runTest
            """, expected: "23,6,3"),
        .init(id: "control.exit-next", category: "Control", title: "exit repeat / next repeat", script: """
            function runTest
              put 0 into total
              repeat with i = 1 to 100
                if i mod 2 = 0 then next repeat
                if i > 9 then exit repeat
                add i to total
              end repeat
              return total
            end runTest
            """, expected: "25"),
        .init(id: "control.repeat-forever", category: "Control", title: "Bare repeat with exit", script: """
            function runTest
              put 0 into n
              repeat
                add 1 to n
                if n >= 4 then exit repeat
              end repeat
              return n
            end runTest
            """, expected: "4"),
        .init(id: "control.else-if-chain", category: "Control", title: "Mixed single-line and block else-if chain", script: """
            function classify n
              if n < 0 then return "neg"
              else if n = 0 then return "zero"
              else if n < 10 then
                return "small"
              else
                return "big"
              end if
            end classify

            function runTest
              return classify(-1) & classify(0) & classify(5) & classify(50)
            end runTest
            """, expected: "negzerosmallbig"),
        .init(id: "control.one-line-if-else", category: "Control", title: "if … then … else on one line", script: """
            function runTest
              put 3 into x
              if x > 1 then put "a" into r else put "b" into r
              if x > 5 then put "c" after r else put "d" after r
              return r
            end runTest
            """, expected: "ad"),
        .init(id: "control.nested-loops", category: "Control", title: "Nested loops build a table", script: """
            function runTest
              repeat with row = 1 to 3
                repeat with col = 1 to 3
                  put row * col into item col of line row of grid
                end repeat
              end repeat
              return grid
            end runTest
            """, expected: "1,2,3\n2,4,6\n3,6,9"),
        .init(id: "control.then-next-line", category: "Control", title: "then and else on following lines", script: """
            function runTest
              put 5 into x
              if x > 3
              then put "big" into r
              else put "small" into r
              return r
            end runTest
            """, expected: "big"),
        .init(id: "control.block-if-single-else", category: "Control", title: "Block if closed by a single-line else", script: """
            function pick x
              if x > 3 then
                put "a" into r
                put "b" after r
              else put "c" into r
              return r
            end pick

            function runTest
              return pick(5) & pick(1)
            end runTest
            """, expected: "abc"),
        .init(id: "control.repeat-for-each", category: "Control", title: "repeat for each (Hype/LiveCode extension)", script: """
            function runTest
              put empty into r
              repeat for each word w in "one two three"
                put char 1 of w after r
              end repeat
              repeat for each item n in "1,2,3"
                add n to total
              end repeat
              return r & total
            end runTest
            """, expected: "ott6"),
    ]

    // MARK: - Handlers & messages

    static let handlerCases: [HyperTalkConformanceCase] = [
        .init(id: "handler.recursion", category: "Handlers", title: "Recursive functions", script: """
            function factorial n
              if n <= 1 then return 1
              return n * factorial(n - 1)
            end factorial

            function fib n
              if n < 2 then return n
              return fib(n - 1) + fib(n - 2)
            end fib

            function runTest
              return factorial(10) & "," & fib(15)
            end runTest
            """, expected: "3628800,610"),
        .init(id: "handler.params", category: "Handlers", title: "paramCount / param()", script: """
            function joinAll
              put empty into r
              repeat with i = 1 to the paramCount
                put param(i) after r
              end repeat
              return r & ":" & the paramCount
            end joinAll

            function runTest
              return joinAll("a", "b", "c")
            end runTest
            """, expected: "abc:3"),
        .init(id: "handler.missing-params", category: "Handlers", title: "Missing parameters are empty", script: """
            function pair a, b
              return "[" & a & "][" & b & "]"
            end pair

            function runTest
              return pair("x")
            end runTest
            """, expected: "[x][]"),
        .init(id: "handler.command-result", category: "Handlers", title: "Command handler return sets the result", script: """
            on doubleIt x
              return x * 2
            end doubleIt

            function runTest
              doubleIt 21
              return the result
            end runTest
            """, expected: "42"),
        .init(id: "handler.globals", category: "Handlers", title: "Globals shared across handlers", script: """
            on bump
              global gCount
              add 1 to gCount
            end bump

            function runTest
              global gCount
              put 0 into gCount
              bump
              bump
              send "bump" to me
              return gCount
            end runTest
            """, expected: "3"),
        .init(id: "handler.locals", category: "Handlers", title: "Locals do not leak between handlers", script: """
            on setLocal
              put "inner" into secret
            end setLocal

            function runTest
              put "outer" into secret
              setLocal
              return secret
            end runTest
            """, expected: "outer"),
        .init(id: "handler.do-value", category: "Handlers", title: "do and value evaluate text as script", script: """
            function runTest
              do "put 5 * 5 into x"
              return x & "," & value("3 + 4") & "," & value("word 2 of" && quote & "a b c" & quote)
            end runTest
            """, expected: "25,7,b"),
        .init(id: "handler.get-it", category: "Handlers", title: "get sets it", script: """
            function runTest
              get "abc"
              put it & "!" into r
              get the number of chars of r
              return r & it
            end runTest
            """, expected: "abc!4"),
        .init(id: "handler.send-params", category: "Handlers", title: "send with parameters", script: """
            on store a, b
              global gStore
              put a & "+" & b into gStore
            end store

            function runTest
              global gStore
              send "store 1,2" to me
              return gStore
            end runTest
            """, expected: "1+2"),
        .init(id: "handler.zero-arg-function", category: "Handlers", title: "Zero-argument function compared to true", script: """
            function ready
              return true
            end ready

            function runTest
              if ready() is "true" then return "yes"
              return "no"
            end runTest
            """, expected: "yes"),
        .init(id: "handler.go-dynamic-path", category: "Handlers", title: "go inside a handler retargets this card (dynamic path)", script: """
            function runTest
              put the number of this card into startCard
              put empty into names
              repeat with i = 1 to 3
                go to card i
                put the number of this card after names
              end repeat
              go to card startCard
              return names & ":" & (the number of this card = startCard)
            end runTest
            """, expected: "123:true"),
        .init(id: "handler.go-next-card", category: "Handlers", title: "go next card / go previous card match go next / go previous", script: """
            function runTest
              put the number of this card into startCard
              go to card 1
              go next card
              put the number of this card into a
              go next
              put the number of this card into b
              go previous card
              put the number of this card into c
              go prev card
              put the number of this card into d
              go to card startCard
              return a & b & c & d
            end runTest
            """, expected: "2321"),
        .init(id: "handler.function-vs-command", category: "Handlers", title: "Same name as function and command stay separate", script: """
            function double n
              return n * 2
            end double

            on double n
              global gD
              put n * 3 into gD
            end double

            function runTest
              global gD
              double 4
              return double(4) & "," & gD
            end runTest
            """, expected: "8,12"),
        .init(id: "handler.paren-command-args", category: "Handlers", title: "Command call whose first argument is parenthesized", script: """
            on addPair a, b
              global gSum
              put a + b into gSum
            end addPair

            function runTest
              global gSum
              addPair (2 * 3), (10 - 1)
              return gSum
            end runTest
            """, expected: "15"),
    ]

    // MARK: - Sorting

    static let sortCases: [HyperTalkConformanceCase] = [
        .init(id: "sort.lines-text", category: "Sorting", title: "sort lines (case-insensitive text)", script: """
            function runTest
              put "pear" & return & "Apple" & return & "banana" into v
              sort lines of v
              return v
            end runTest
            """, expected: "Apple\nbanana\npear"),
        .init(id: "sort.items-numeric-desc", category: "Sorting", title: "sort items numeric descending", script: """
            function runTest
              put "10,2,33,4" into v
              sort items of v numeric descending
              return v
            end runTest
            """, expected: "33,10,4,2"),
        .init(id: "sort.by-each", category: "Sorting", title: "sort … by item 2 of each", script: """
            function runTest
              put "a,3" & return & "b,1" & return & "c,2" into v
              sort lines of v numeric by item 2 of each
              return v
            end runTest
            """, expected: "b,1\nc,2\na,3"),
    ]

    // MARK: - Integration programs

    static let programCases: [HyperTalkConformanceCase] = [
        .init(id: "program.primes", category: "Programs", title: "Prime sieve", script: """
            function runTest
              put empty into primes
              repeat with n = 2 to 50
                put true into isPrime
                repeat with d = 2 to trunc(sqrt(n))
                  if n mod d = 0 then
                    put false into isPrime
                    exit repeat
                  end if
                end repeat
                if isPrime then put n & "," after primes
              end repeat
              delete the last char of primes
              return primes
            end runTest
            """, expected: "2,3,5,7,11,13,17,19,23,29,31,37,41,43,47"),
        .init(id: "program.reverse-palindrome", category: "Programs", title: "Reverse string and palindrome check", script: """
            function reverseText s
              put empty into r
              repeat with i = the length of s down to 1
                put char i of s after r
              end repeat
              return r
            end reverseText

            function isPalindrome s
              put empty into clean
              repeat with i = 1 to the length of s
                if char i of s is in "abcdefghijklmnopqrstuvwxyz" then put char i of s after clean
              end repeat
              return clean is reverseText(clean)
            end isPalindrome

            function runTest
              return reverseText("Hype") & "," & isPalindrome("A man, a plan, a canal: Panama") & "," & isPalindrome("HyperCard")
            end runTest
            """, expected: "epyH,true,false"),
        .init(id: "program.caesar", category: "Programs", title: "Caesar cipher with charToNum/numToChar", script: """
            function shift s, k
              put empty into out
              repeat with i = 1 to the length of s
                put char i of s into c
                put charToNum(c) into code
                if code >= 97 and code <= 122 then
                  put numToChar(((code - 97 + k) mod 26) + 97) after out
                else
                  put c after out
                end if
              end repeat
              return out
            end shift

            function runTest
              put shift("hello, world", 3) into secret
              return secret & "|" & shift(secret, 23)
            end runTest
            """, expected: "khoor, zruog|hello, world"),
        .init(id: "program.word-frequency", category: "Programs", title: "Word frequency table", script: """
            function runTest
              put "the cat and the hat and the bat" into phrase
              put empty into seen
              put empty into counts
              repeat with i = 1 to the number of words of phrase
                put word i of phrase into w
                put 0 into found
                repeat with j = 1 to the number of lines of seen
                  if line j of seen is w then put j into found
                end repeat
                if found = 0 then
                  put w into line (the number of lines of seen + 1) of seen
                  put 1 into line (the number of lines of seen) of counts
                else
                  add 1 to line found of counts
                end if
              end repeat
              put empty into report
              repeat with j = 1 to the number of lines of seen
                put line j of seen & "=" & line j of counts & " " after report
              end repeat
              delete the last char of report
              return report
            end runTest
            """, expected: "the=3 cat=1 and=2 hat=1 bat=1"),
        .init(id: "program.hanoi", category: "Programs", title: "Towers of Hanoi move log", script: """
            on hanoi n, fromPeg, toPeg, viaPeg
              global gMoves
              if n = 0 then exit hanoi
              hanoi n - 1, fromPeg, viaPeg, toPeg
              put fromPeg & toPeg & " " after gMoves
              hanoi n - 1, viaPeg, toPeg, fromPeg
            end hanoi

            function runTest
              global gMoves
              put empty into gMoves
              hanoi 3, "A", "C", "B"
              return the number of words of gMoves & ":" & word 1 to 3 of gMoves
            end runTest
            """, expected: "7:AC AB CB"),
        .init(id: "program.binary", category: "Programs", title: "Decimal to binary and back", script: """
            function toBinary n
              if n = 0 then return "0"
              put empty into bits
              repeat while n > 0
                put n mod 2 before bits
                put n div 2 into n
              end repeat
              return bits
            end toBinary

            function fromBinary bits
              put 0 into n
              repeat with i = 1 to the length of bits
                put n * 2 + char i of bits into n
              end repeat
              return n
            end fromBinary

            function runTest
              return toBinary(37) & "," & fromBinary("100101") & "," & toBinary(0)
            end runTest
            """, expected: "100101,37,0"),
        .init(id: "program.roman", category: "Programs", title: "Roman numerals", script: """
            function toRoman n
              put "1000,900,500,400,100,90,50,40,10,9,5,4,1" into values
              put "M,CM,D,CD,C,XC,L,XL,X,IX,V,IV,I" into symbols
              put empty into out
              repeat with i = 1 to the number of items of values
                repeat while n >= item i of values
                  put item i of symbols after out
                  subtract item i of values from n
                end repeat
              end repeat
              return out
            end toRoman

            function runTest
              return toRoman(1994) & "," & toRoman(2026) & "," & toRoman(4)
            end runTest
            """, expected: "MCMXCIV,MMXXVI,IV"),
        .init(id: "program.bubble-sort", category: "Programs", title: "Bubble sort over items", script: """
            function bubble list
              put the number of items of list into n
              repeat with i = 1 to n - 1
                repeat with j = 1 to n - i
                  if item j of list > item j + 1 of list then
                    put item j of list into tmp
                    put item j + 1 of list into item j of list
                    put tmp into item j + 1 of list
                  end if
                end repeat
              end repeat
              return list
            end bubble

            function runTest
              return bubble("42,7,19,3,88,1")
            end runTest
            """, expected: "1,3,7,19,42,88"),
        .init(id: "program.csv-column", category: "Programs", title: "Sum a CSV column", script: """
            function runTest
              put "name,qty,price" & return & "apple,3,0.5" & return & "pear,2,1.25" & return & "fig,10,0.2" into csv
              put 0 into total
              repeat with i = 2 to the number of lines of csv
                put line i of csv into row
                add item 2 of row * item 3 of row to total
              end repeat
              return total
            end runTest
            """, expected: "6"),
        .init(id: "program.transpose", category: "Programs", title: "Transpose a grid of lines and items", script: """
            function runTest
              put "1,2,3" & return & "4,5,6" into grid
              put empty into out
              repeat with c = 1 to the number of items of line 1 of grid
                repeat with r = 1 to the number of lines of grid
                  put item c of line r of grid into item r of line c of out
                end repeat
              end repeat
              return out
            end runTest
            """, expected: "1,4\n2,5\n3,6"),
        .init(id: "program.gcd-lcm", category: "Programs", title: "Euclid's GCD and LCM", script: """
            function gcd a, b
              repeat while b <> 0
                put b into t
                put a mod b into b
                put t into a
              end repeat
              return a
            end gcd

            function runTest
              return gcd(48, 180) & "," & (48 * 180) div gcd(48, 180)
            end runTest
            """, expected: "12,720"),
        .init(id: "program.title-case", category: "Programs", title: "Title-case each word", script: """
            function upperChar c
              put charToNum(c) into n
              if n >= 97 and n <= 122 then return numToChar(n - 32)
              return c
            end upperChar

            function runTest
              put "the quick brown fox" into s
              repeat with i = 1 to the number of words of s
                put upperChar(char 1 of word i of s) into char 1 of word i of s
              end repeat
              return s
            end runTest
            """, expected: "The Quick Brown Fox"),
    ]
}
