import Foundation

/// The Script Editor's snippet library. Every snippet is checked by
/// `HypeTalkSnippetCatalogTests`: with its placeholders filled in and placed
/// where the editor would put it, it must pass `HypeTalkSyntaxChecker`.
public enum HypeTalkSnippetCatalog {

    /// Display order of the library's categories.
    public static let categories = [
        "Events", "Control", "Variables", "Text", "Math", "Navigation", "Objects",
        "Dialogs", "Commands", "Drawing", "Sound & Speech", "Sprites", "Networking", "AI", "Operators",
    ]

    public static func snippets(in category: String) -> [HypeTalkSnippet] {
        all.filter { $0.category == category }
    }

    public static func snippet(id: String) -> HypeTalkSnippet? {
        all.first { $0.id == id }
    }

    /// Search across the whole library, best matches first.
    public static func search(_ query: String) -> [HypeTalkSnippet] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return all }
        return all
            .filter { $0.matches(trimmed) }
            .enumerated()
            .sorted { lhs, rhs in
                let l = lhs.element.searchRank(trimmed), r = rhs.element.searchRank(trimmed)
                return l != r ? l < r : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// Kinds of object a script can belong to, for suggestions and the
    /// handler statements fall into by default.
    public enum TargetKind: String, Sendable {
        case button, field, card, background, stack, spriteArea, node, scene, other
    }

    /// The handler statements go into when the caret is outside every
    /// handler.
    public static func defaultHandler(for target: TargetKind) -> String {
        switch target {
        case .button, .other: return "mouseUp"
        case .field: return "closeField"
        case .card, .background: return "openCard"
        case .stack: return "openStack"
        case .spriteArea, .scene: return "sceneDidLoad"
        case .node: return "mouseDown"
        }
    }

    /// Snippet ids suggested first for a target.
    public static func suggestedIDs(for target: TargetKind) -> [String] {
        switch target {
        case .button: return ["on-mouseUp", "on-mouseEnter", "on-mouseLeave", "answer", "go-to-card", "put-into-field"]
        case .field: return ["on-openField", "on-closeField", "on-enterKey", "on-returnInField", "on-keyDown"]
        case .card, .background: return ["on-openCard", "on-closeCard", "on-idle", "on-keyDown"]
        case .stack: return ["on-openStack", "on-closeStack", "global"]
        case .spriteArea, .scene: return ["on-sceneDidLoad", "on-frameUpdate", "on-beginContact", "on-keyDown", "create-sprite"]
        case .node: return ["on-mouseDown", "on-beginContact", "on-actionFinished"]
        case .other: return ["on-mouseUp", "if", "repeat-with"]
        }
    }

    // MARK: - Catalog

    private static func handler(_ name: String, _ summary: String, params: String = "", body: String = "<#statements#>", category: String = "Events", keywords: [String] = []) -> HypeTalkSnippet {
        let header = params.isEmpty ? "on \(name)" : "on \(name) \(params)"
        let indentedBody = body.components(separatedBy: "\n").map { $0.isEmpty ? $0 : "  " + $0 }.joined(separator: "\n")
        return HypeTalkSnippet(
            id: "on-\(name)", title: "on \(name)", category: category, kind: .handler, summary: summary,
            code: "\(header)\n\(indentedBody)\nend \(name)", keywords: keywords
        )
    }

    private static func statement(_ id: String, _ title: String, _ category: String, _ summary: String, _ code: String, keywords: [String] = []) -> HypeTalkSnippet {
        HypeTalkSnippet(id: id, title: title, category: category, kind: .statement, summary: summary, code: code, keywords: keywords)
    }

    private static func expression(_ id: String, _ title: String, _ category: String, _ summary: String, _ code: String, keywords: [String] = []) -> HypeTalkSnippet {
        HypeTalkSnippet(id: id, title: title, category: category, kind: .expression, summary: summary, code: code, keywords: keywords)
    }

    public static let all: [HypeTalkSnippet] = [
        // Events
        handler("mouseUp", "Runs when the mouse is released over this object — the usual click handler.", keywords: ["click", "press", "button"]),
        handler("mouseDown", "Runs when the mouse button goes down over this object.", keywords: ["click", "press"]),
        handler("mouseEnter", "Runs when the pointer moves onto this object.", keywords: ["hover", "rollover"]),
        handler("mouseLeave", "Runs when the pointer moves off this object.", keywords: ["hover", "rollover"]),
        handler("mouseWithin", "Repeats while the pointer is over this object.", body: "put the mouseLoc into <#position#>", keywords: ["hover", "track"]),
        handler("openCard", "Runs each time this card opens.", keywords: ["start", "show", "load"]),
        handler("closeCard", "Runs as the user leaves this card.", keywords: ["leave", "exit"]),
        handler("openStack", "Runs when the stack opens.", keywords: ["start", "launch", "init"]),
        handler("closeStack", "Runs when the stack closes.", keywords: ["quit", "exit"]),
        handler("openField", "Runs when the user starts editing this field.", keywords: ["focus", "edit"]),
        handler("closeField", "Runs when the user finishes editing this field after changing it.", keywords: ["blur", "edit", "changed"]),
        handler("enterKey", "Runs when Enter is pressed in this field.", keywords: ["submit", "keyboard"]),
        handler("returnInField", "Runs when Return is pressed in this field.", keywords: ["submit", "keyboard", "newline"]),
        handler("keyDown", "Runs when a key is pressed. The key's name is the parameter.", params: "theKey",
                body: "if theKey is \"<#left#>\" then\n  <#statements#>\nend if\npass keyDown", keywords: ["keyboard", "arrow", "press"]),
        handler("idle", "Runs repeatedly while nothing else is happening. Keep it short.", keywords: ["loop", "timer", "tick"]),
        handler("valueChanged", "Runs when a slider, stepper or gauge changes.", keywords: ["slider", "stepper", "gauge"]),
        handler("chartChange", "Runs when the user edits a chart point.", params: "dataSetName",
                body: "put it into <#pointName#>\npass chartChange", keywords: ["chart", "graph"]),
        HypeTalkSnippet(
            id: "function", title: "function …", category: "Events", kind: .handler,
            summary: "A custom function. Call it with parentheses: myFunction(x).",
            code: "function <#name#> <#param#>\n  return <#result#>\nend <#name#>",
            keywords: ["function", "return", "custom", "define"]
        ),
        HypeTalkSnippet(
            id: "on-custom", title: "on … (custom message)", category: "Events", kind: .handler,
            summary: "A custom command handler. Run it with its name or with send.",
            code: "on <#name#>\n  <#statements#>\nend <#name#>",
            keywords: ["command", "custom", "message", "define"]
        ),

        // Control
        statement("if", "if … then", "Control", "Run statements when a condition is true.",
                  "if <#condition#> then\n  <#statements#>\nend if", keywords: ["condition", "branch"]),
        statement("if-else", "if … then … else", "Control", "Choose between two sets of statements.",
                  "if <#condition#> then\n  <#statements#>\nelse\n  <#otherwise#>\nend if", keywords: ["condition", "branch"]),
        statement("repeat-times", "repeat n times", "Control", "Repeat a fixed number of times.",
                  "repeat <#10#> times\n  <#statements#>\nend repeat", keywords: ["loop"]),
        statement("repeat-with", "repeat with i = 1 to n", "Control", "Count from one number to another.",
                  "repeat with <#i#> = 1 to <#10#>\n  <#statements#>\nend repeat", keywords: ["loop", "for", "counter"]),
        statement("repeat-for-each", "repeat for each line", "Control", "Visit each line (or item, word, char) of a value.",
                  "repeat for each line <#aLine#> in <#text#>\n  <#statements#>\nend repeat", keywords: ["loop", "foreach", "iterate"]),
        statement("repeat-while", "repeat while", "Control", "Repeat as long as a condition stays true.",
                  "repeat while <#condition#>\n  <#statements#>\nend repeat", keywords: ["loop"]),
        statement("repeat-until", "repeat until", "Control", "Repeat until a condition becomes true.",
                  "repeat until <#condition#>\n  <#statements#>\nend repeat", keywords: ["loop"]),
        statement("exit-repeat", "exit repeat", "Control", "Leave the innermost repeat loop.", "exit repeat", keywords: ["break"]),
        statement("next-repeat", "next repeat", "Control", "Skip to the next pass of the loop.", "next repeat", keywords: ["continue"]),
        statement("return", "return", "Control", "Return a value from a function (sets the result in a handler).",
                  "return <#value#>"),
        statement("exit-handler", "exit handler", "Control", "Stop the current handler.", "exit <#mouseUp#>", keywords: ["stop", "quit"]),
        statement("pass", "pass message", "Control", "Let the message continue to the card, background and stack.",
                  "pass <#mouseUp#>", keywords: ["forward", "inherit"]),

        // Variables
        statement("put-into-variable", "put … into variable", "Variables", "Store a value in a variable.",
                  "put <#value#> into <#myVar#>", keywords: ["set", "assign", "store"]),
        statement("put-after", "put … after", "Variables", "Append to the end of a variable or field.",
                  "put <#value#> & return after <#myVar#>", keywords: ["append", "add"]),
        statement("get", "get", "Variables", "Evaluate an expression into it.", "get <#expression#>"),
        statement("global", "global", "Variables", "Share a variable across handlers (declare it in each).",
                  "global <#gName#>", keywords: ["shared"]),
        statement("add", "add … to", "Variables", "Add to a number in a variable or field.", "add <#1#> to <#counter#>", keywords: ["increment", "plus"]),
        statement("subtract", "subtract … from", "Variables", "Subtract from a number.", "subtract <#1#> from <#counter#>", keywords: ["decrement", "minus"]),
        statement("multiply", "multiply … by", "Variables", "Multiply a number in place.", "multiply <#total#> by <#2#>"),
        statement("divide", "divide … by", "Variables", "Divide a number in place.", "divide <#total#> by <#2#>"),

        // Text
        statement("put-into-field", "put … into field", "Text", "Show text in a field.",
                  "put <#\"Hello\"#> into field \"<#Name#>\"", keywords: ["display", "show", "text"]),
        expression("field-text", "field \"…\"", "Text", "The text of a field.", "field \"<#Name#>\""),
        expression("chunk-word", "word n of …", "Text", "One word of a value. Also char, item, line.", "word <#1#> of <#text#>", keywords: ["chunk", "split"]),
        expression("chunk-line", "line n of …", "Text", "One line of a value.", "line <#1#> of <#text#>", keywords: ["chunk"]),
        expression("chunk-item", "item n of …", "Text", "One comma-separated item.", "item <#1#> of <#text#>", keywords: ["chunk", "csv"]),
        expression("number-of", "the number of …", "Text", "Count lines, words, items, chars, cards or parts.",
                   "the number of <#lines#> of <#text#>", keywords: ["count", "length"]),
        expression("length", "length()", "Text", "Number of characters.", "length(<#text#>)", keywords: ["count", "size"]),
        expression("offset", "offset()", "Text", "Position of one string in another (0 if absent).", "offset(<#\"needle\"#>, <#text#>)", keywords: ["find", "index", "search"]),
        expression("concat", "& (join)", "Text", "Join two values; && adds a space between them.", "<#a#> & <#b#>", keywords: ["concatenate", "append"]),
        statement("delete-chunk", "delete chunk", "Text", "Remove a word, line, item or char and its separator.",
                  "delete <#line 1#> of <#myVar#>", keywords: ["remove"]),
        statement("sort-lines", "sort lines", "Text", "Sort the lines (or items) of a container.",
                  "sort lines of <#myVar#> <#ascending#>", keywords: ["order", "alphabetize"]),
        expression("char-code", "charToNum()", "Text", "Character code of the first character (numToChar() goes back).", "charToNum(<#char 1 of text#>)", keywords: ["ascii", "unicode", "code"]),

        // Math
        expression("random", "random()", "Math", "A random whole number from 1 to n.", "random(<#6#>)", keywords: ["dice", "chance"]),
        expression("round", "round()", "Math", "Round to the nearest whole number (halves go to even).", "round(<#n#>)"),
        expression("abs", "abs()", "Math", "Absolute value.", "abs(<#n#>)"),
        expression("sqrt", "sqrt()", "Math", "Square root.", "sqrt(<#n#>)", keywords: ["root"]),
        expression("min-max", "max()", "Math", "Largest of a list (min() for the smallest).", "max(<#a#>, <#b#>)", keywords: ["min", "largest", "smallest"]),
        expression("sum", "sum()", "Math", "Total of a comma-separated list.", "sum(<#list#>)", keywords: ["total", "average"]),
        expression("trunc", "trunc()", "Math", "Drop the fractional part.", "trunc(<#n#>)", keywords: ["floor", "integer"]),
        expression("mod", "mod", "Math", "Remainder after division.", "<#a#> mod <#b#>", keywords: ["remainder", "modulo"]),
        expression("is-number", "is a number", "Math", "True when a value is numeric.", "<#value#> is a number", keywords: ["validate", "numeric"]),

        // Navigation
        statement("go-next", "go next", "Navigation", "Go to the next card.", "go next card", keywords: ["forward"]),
        statement("go-prev", "go previous", "Navigation", "Go to the previous card.", "go previous card", keywords: ["back"]),
        statement("go-first", "go first", "Navigation", "Go to the first card.", "go first card", keywords: ["home", "start"]),
        statement("go-last", "go last", "Navigation", "Go to the last card.", "go last card", keywords: ["end"]),
        statement("go-back", "go back", "Navigation", "Return to the card you came from.", "go back", keywords: ["history", "return"]),
        statement("go-to-card", "go to card", "Navigation", "Go to a card by name or number.",
                  "go to card \"<#Card Name#>\"", keywords: ["navigate", "open"]),
        statement("visual-effect", "visual effect", "Navigation", "Transition used by the next go.",
                  "visual effect <#dissolve#>", keywords: ["transition", "animation", "wipe"]),
        statement("create-card", "create card", "Navigation", "Add a new card after this one.", "create card", keywords: ["new", "add"]),
        statement("lock-screen", "lock screen", "Navigation", "Hide changes until unlock screen.",
                  "lock screen\n<#statements#>\nunlock screen", keywords: ["freeze", "redraw"]),

        // Objects
        statement("set-property", "set the … of …", "Objects", "Change a property of a part, card or stack.",
                  "set the <#name#> of <#button \"OK\"#> to <#value#>", keywords: ["property", "change"]),
        expression("get-property", "the … of …", "Objects", "Read a property.", "the <#name#> of <#button \"OK\"#>", keywords: ["property"]),
        statement("hide", "hide", "Objects", "Hide a part.", "hide <#field \"Secret\"#>", keywords: ["invisible"]),
        statement("show", "show", "Objects", "Show a hidden part.", "show <#field \"Secret\"#>", keywords: ["visible"]),
        statement("animate", "animate … to", "Objects", "Glide a part's loc, left, top, width, height or rotation (doesn't wait).",
                  "animate the loc of <#button \"Ball\"#> to <#\"200,200\"#> over <#0.5#> seconds", keywords: ["move", "position", "loc", "tween"]),
        statement("set-loc", "set the loc", "Objects", "Place a part instantly (center point \"x,y\").",
                  "set the loc of <#button \"Ball\"#> to <#\"200,200\"#>", keywords: ["position", "location"]),
        expression("there-is", "there is a", "Objects", "True when an object exists.", "there is a <#button \"OK\"#>", keywords: ["exists"]),
        expression("me", "the short name of me", "Objects", "The name of the object running this script.", "the short name of me", keywords: ["self", "this"]),
        expression("target", "the target", "Objects", "The object that first received the message.", "the target", keywords: ["sender", "clicked"]),
        statement("send", "send … to", "Objects", "Run a handler in another object.",
                  "send \"<#message#>\" to <#this card#>", keywords: ["call", "dispatch", "message"]),

        // Dialogs
        statement("answer", "answer", "Dialogs", "Show an alert with an OK button.", "answer <#\"Hello!\"#>", keywords: ["alert", "message", "popup"]),
        statement("answer-choice", "answer … with … or …", "Dialogs", "Ask the user to pick a button; the choice is in it.",
                  "answer <#\"Save changes?\"#> with \"Save\" or \"Don't Save\"\nif it is \"Save\" then\n  <#statements#>\nend if", keywords: ["confirm", "choice"]),
        statement("ask", "ask", "Dialogs", "Ask for text; the reply is in it (empty if cancelled).",
                  "ask <#\"What is your name?\"#>\nif it is not empty then\n  put it into <#myVar#>\nend if", keywords: ["input", "prompt"]),

        // Commands
        statement("beep", "beep", "Commands", "Play the alert sound.", "beep", keywords: ["sound", "alert"]),
        statement("wait", "wait … seconds", "Commands", "Pause the script. A bare number means ticks (1/60 s).",
                  "wait <#1#> seconds", keywords: ["delay", "sleep", "pause"]),
        statement("do", "do", "Commands", "Run HypeTalk held in a string or field.", "do <#field \"Script\"#>", keywords: ["eval", "execute"]),
        statement("find", "find", "Commands", "Find text in the stack's fields.", "find <#\"text\"#>", keywords: ["search"]),

        // Drawing (turtle graphics)
        statement("turtle-start", "clear and home", "Drawing", "Erase turtle drawings and put the turtle in the card center.",
                  "clearScreen\npenDown", keywords: ["turtle", "reset", "clean"]),
        statement("turtle-move", "forward / right", "Drawing", "Move the turtle and turn it.",
                  "forward <#100#>\nright <#90#>", keywords: ["turtle", "draw", "line", "turn"]),
        statement("turtle-polygon", "regular polygon", "Drawing", "Draw a shape with n equal sides.",
                  "repeat <#6#> times\n  forward <#60#>\n  right 360 / <#6#>\nend repeat", keywords: ["turtle", "shape", "hexagon", "square"]),
        statement("turtle-fill", "filled shape", "Drawing", "Fill whatever the turtle traces between beginFill and endFill.",
                  "setFillColor <#\"green\"#>\nbeginFill\n<#statements#>\nendFill", keywords: ["turtle", "color", "paint"]),
        statement("turtle-pen", "pen color and width", "Drawing", "Set how lines are drawn.",
                  "setPenColor <#\"red\"#>\nsetPenWidth <#3#>", keywords: ["turtle", "color", "stroke"]),
        statement("turtle-goto", "jump to x,y", "Drawing", "Move without drawing.",
                  "penUp\nsetPos <#100#>, <#100#>\npenDown", keywords: ["turtle", "position", "move"]),
        statement("turtle-circle", "circle / dot", "Drawing", "Draw a circle around the turtle, or a dot at it.",
                  "circle <#40#>", keywords: ["turtle", "round", "ornament"]),

        // Sound & Speech
        statement("play", "play sound", "Sound & Speech", "Play a system, built-in or stack sound.", "play <#\"boing\"#>", keywords: ["audio"]),
        statement("play-notes", "play notes", "Sound & Speech", "Play a tune with an instrument.",
                  "play \"<#harpsichord#>\" \"<#c d e f g#>\"", keywords: ["music", "melody"]),
        statement("say", "say", "Sound & Speech", "Speak text aloud.", "say <#\"Hello\"#>", keywords: ["speech", "voice", "speak"]),
        statement("listen-on", "start listening", "Sound & Speech", "Turn on speech recognition (sends listen).",
                  "set activateListener to true", keywords: ["speech", "recognition", "voice"]),
        statement("listen-off", "stop listening", "Sound & Speech", "Turn speech recognition off.",
                  "set activateListener to false", keywords: ["speech", "recognition", "voice"]),
        handler("listen", "Runs with the recognized words while the listener is active.", params: "spokenText",
                body: "put spokenText into <#field \"Heard\"#>\npass listen", category: "Sound & Speech", keywords: ["speech", "recognition"]),

        // Sprites
        handler("sceneDidLoad", "Runs once when a sprite scene loads.", category: "Sprites", keywords: ["spritekit", "start"]),
        handler("frameUpdate", "Runs up to 60 steps per second. Keep each step short.", category: "Sprites", keywords: ["spritekit", "loop", "tick", "game"]),
        handler("beginContact", "Runs when two physics bodies touch.", category: "Sprites", keywords: ["spritekit", "collision", "physics"]),
        handler("endContact", "Runs when two physics bodies separate.", category: "Sprites", keywords: ["spritekit", "collision"]),
        handler("actionFinished", "Runs when a sprite action completes.", category: "Sprites", keywords: ["spritekit", "animation"]),
        statement("create-sprite", "create sprite", "Sprites", "Add a sprite from an asset.",
                  "create sprite \"<#name#>\" with asset \"<#assetName#>\"", keywords: ["spritekit", "add"]),
        statement("sprite-loc", "set sprite position", "Sprites", "Move a sprite.",
                  "set the loc of sprite \"<#player#>\" to <#\"200,200\"#>", keywords: ["spritekit", "move"]),
        statement("sprite-prop", "set sprite property", "Sprites", "Change alpha, rotation, hidden, text, fillColor…",
                  "set the <#alpha#> of sprite \"<#player#>\" to <#0.5#>", keywords: ["spritekit"]),
        statement("remove-sprite", "remove sprite", "Sprites", "Delete a sprite from its scene.", "remove sprite \"<#name#>\"", keywords: ["spritekit", "delete"]),

        // Networking
        statement("http-get", "request URL", "Networking", "Fetch a URL and wait for the response.",
                  "put request <#\"https://example.com\"#> into <#reqId#>\nput the body of request <#reqId#> into <#field \"Output\"#>", keywords: ["http", "fetch", "web", "api"]),
        statement("http-async", "request URL (callback)", "Networking", "Fetch without waiting; the result arrives in a handler.",
                  "request <#\"https://example.com\"#> with message \"requestFinished\"", keywords: ["http", "fetch", "async"]),
        handler("requestFinished", "Receives an async request's result.", params: "requestId, eventName",
                body: "if eventName is \"completed\" then\n  put the body of request requestId into <#field \"Output\"#>\nelse\n  put the error of request requestId into <#field \"Output\"#>\nend if",
                category: "Networking", keywords: ["http", "callback"]),
        statement("http-listen", "listen for HTTP", "Networking", "Serve HTTP requests from this stack.",
                  "listen for http on port <#8080#> host \"127.0.0.1\" with message \"networkRequest\"", keywords: ["server", "port"]),
        handler("networkRequest", "Answers requests that arrive on a listener.", params: "requestId, eventName",
                body: "if eventName is \"request\" then\n  reply to request requestId with status 200 body <#\"hello from Hype\"#>\nend if",
                category: "Networking", keywords: ["server", "reply"]),

        // AI
        statement("ask-ai", "ask ai", "AI", "Ask the configured model; the reply is in it.",
                  "ask ai <#\"Summarize this card\"#>\nput it into <#field \"Output\"#>", keywords: ["llm", "model", "ollama", "prompt"]),
        expression("await-ollama", "await ollama()", "AI", "A model reply as a value.", "await ollama(<#\"Write a tagline\"#>)", keywords: ["llm", "model"]),
        statement("ask-ai-async", "ask ai (callback)", "AI", "Ask without waiting; the reply arrives in a handler.",
                  "ask ai <#\"Write a short mission briefing\"#> with message \"aiFinished\"", keywords: ["llm", "async"]),
        handler("aiFinished", "Receives an async ask ai reply.", params: "requestId, eventName",
                body: "if eventName is \"completed\" then\n  put the body of request requestId into <#field \"Output\"#>\nend if",
                category: "AI", keywords: ["llm", "callback"]),

        // Operators
        expression("is-in", "is in", "Operators", "True when one string appears in another.", "<#\"abc\"#> is in <#text#>", keywords: ["contains", "substring"]),
        expression("contains", "contains", "Operators", "True when the left value contains the right.", "<#text#> contains <#\"abc\"#>", keywords: ["substring", "includes"]),
        expression("and-or", "and / or / not", "Operators", "Combine conditions.", "<#a#> and not <#b#>", keywords: ["boolean", "logic"]),
        expression("is-not", "is not", "Operators", "Inequality (also <>).", "<#a#> is not <#b#>", keywords: ["compare", "equal"]),
    ]
}
