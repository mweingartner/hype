import SwiftUI
import HypeCore

// MARK: - Script Target

/// Identifies what object a script editor is editing.
enum ScriptTarget: Equatable {
    case part(UUID)
    case card(UUID)
    case background(UUID)
    case scene(partId: UUID, sceneId: UUID)
    case node(partId: UUID, nodeId: UUID)
    case stack
    case hype  // app-level script stored in UserDefaults

    /// Stable string key used to dedupe open script editor windows
    /// in `openScriptEditorWindow`. Two `ScriptTarget` values with
    /// the same identity key represent the same on-screen
    /// "thing being edited" — the same part, card, background,
    /// stack, or app script. Used as the dictionary key for
    /// `activeScriptWindows` so we can find an existing window for
    /// a given target instead of stacking duplicates on every
    /// runtime error.
    ///
    /// The format is `"<kind>:<id>"` (or just `"<kind>"` for the
    /// singletons) so it's both human-readable for debugging and
    /// guaranteed-stable across calls — UUID's `uuidString` is
    /// canonical.
    var identityKey: String {
        switch self {
        case .part(let id): return "part:\(id.uuidString)"
        case .card(let id): return "card:\(id.uuidString)"
        case .background(let id): return "background:\(id.uuidString)"
        case .scene(let partId, let sceneId): return "scene:\(partId.uuidString):\(sceneId.uuidString)"
        case .node(let partId, let nodeId): return "node:\(partId.uuidString):\(nodeId.uuidString)"
        case .stack: return "stack"
        case .hype: return "hype"
        }
    }

    /// Whether `document` owns the object this target names. `nil` for
    /// the targets that are not tied to a specific stack object
    /// (`.stack` names whichever stack handles it; `.hype` is app-global).
    func isOwned(by document: HypeDocument) -> Bool? {
        switch self {
        case .part(let id):
            return document.parts.contains { $0.id == id }
        case .card(let id):
            return document.cards.contains { $0.id == id }
        case .background(let id):
            return document.backgrounds.contains { $0.id == id }
        case .scene(let partId, _), .node(let partId, _):
            return document.parts.contains { $0.id == partId }
        case .stack, .hype:
            return nil
        }
    }

    /// Dedup key for `activeScriptWindows`, scoped to the owning stack so
    /// two open stacks never share an editor window (e.g. both stacks'
    /// `.stack` scripts, or two copies of one stack with identical part
    /// ids). The app-level `.hype` script is genuinely global and keeps
    /// one window regardless of which stack opened it.
    func windowKey(stackId: UUID) -> String {
        if case .hype = self { return identityKey }
        return "\(stackId.uuidString)/\(identityKey)"
    }
}

/// Decides which open stack window handles an `.openPartScriptEditor`
/// request. Every `MainContentView` observes that notification, so
/// without routing each open stack raced to open the editor and the
/// first one to run bound the window to *its* document — which, with
/// two stacks open, was often not the stack owning the part (the
/// editor then showed an empty script).
enum ScriptEditorRequestRouting {
    static func shouldHandle(
        userInfo: [AnyHashable: Any],
        document: HypeDocument,
        isKeyDocument: Bool
    ) -> Bool {
        // Scoped post: exactly the named stack handles it.
        if let stackId = userInfo[MenuCommandScoping.stackIdKey] as? UUID {
            return stackId == document.stack.id
        }
        // Legacy unscoped post naming a stack object: the owner handles it.
        if let owned = requestedTarget(from: userInfo)?.isOwned(by: document) {
            return owned
        }
        // Unscoped and not object-specific: the key stack only.
        return isKeyDocument
    }

    /// The target an `.openPartScriptEditor` payload asks for, using
    /// the same precedence as `MainContentView.openPartScriptEditor`.
    static func requestedTarget(from userInfo: [AnyHashable: Any]) -> ScriptTarget? {
        if let target = userInfo["target"] as? ScriptTarget { return target }
        if let partId = userInfo["partId"] as? UUID { return .part(partId) }
        if let cardId = userInfo["cardId"] as? UUID { return .card(cardId) }
        return nil
    }

    /// Payload for an `.openPartScriptEditor` post, scoped to `stackId`.
    static func userInfo(target: ScriptTarget, stackId: UUID?) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = ["target": target]
        switch target {
        case .part(let partId), .scene(let partId, _), .node(let partId, _):
            info["partId"] = partId
        default:
            break
        }
        if let stackId { info[MenuCommandScoping.stackIdKey] = stackId }
        return info
    }
}

func scriptEditorResolvedTarget(
    in document: HypeDocument,
    target: ScriptTarget?,
    partId: UUID?
) -> ScriptTarget? {
    target ?? partId.map { .part($0) }
}

func scriptEditorDisplayedScriptText(storedScript: String) -> String {
    storedScript
}

// MARK: - Script Command Templates

/// A template snippet for the command palette sidebar.
struct ScriptTemplate: Identifiable {
    let id = UUID()
    let name: String
    let category: String
    let code: String
}

/// All available script templates grouped by category.
private let scriptTemplates: [ScriptTemplate] = [
    // Event Handlers
    ScriptTemplate(name: "on mouseUp", category: "Events",
        code: "on mouseUp\n  \nend mouseUp"),
    ScriptTemplate(name: "on mouseDown", category: "Events",
        code: "on mouseDown\n  \nend mouseDown"),
    ScriptTemplate(name: "on mouseEnter", category: "Events",
        code: "on mouseEnter\n  \nend mouseEnter"),
    ScriptTemplate(name: "on mouseLeave", category: "Events",
        code: "on mouseLeave\n  \nend mouseLeave"),
    ScriptTemplate(name: "on mouseWithin", category: "Events",
        code: "on mouseWithin\n  -- the mouseLoc returns \"x,y\"\n  put the mouseLoc into pos\nend mouseWithin"),
    ScriptTemplate(name: "on openCard", category: "Events",
        code: "on openCard\n  \nend openCard"),
    ScriptTemplate(name: "on closeCard", category: "Events",
        code: "on closeCard\n  \nend closeCard"),
    ScriptTemplate(name: "on openField", category: "Events",
        code: "on openField\n  \nend openField"),
    ScriptTemplate(name: "on closeField", category: "Events",
        code: "on closeField\n  \nend closeField"),
    ScriptTemplate(name: "on enterKey", category: "Events",
        code: "on enterKey\n  \nend enterKey"),
    ScriptTemplate(name: "on chartChange", category: "Events",
        code: "on chartChange dataSetName\n  put it into changedPointName\n  -- it is the data point name; dataSetName is the series that changed\n  pass chartChange\nend chartChange"),
    ScriptTemplate(name: "on idle", category: "Events",
        code: "on idle\n  \nend idle"),

    // Navigation
    ScriptTemplate(name: "go next", category: "Navigation",
        code: "go next"),
    ScriptTemplate(name: "go previous", category: "Navigation",
        code: "go previous"),
    ScriptTemplate(name: "go back", category: "Navigation",
        code: "go back"),
    ScriptTemplate(name: "go first", category: "Navigation",
        code: "go first"),
    ScriptTemplate(name: "go last", category: "Navigation",
        code: "go last"),
    ScriptTemplate(name: "go to card", category: "Navigation",
        code: "go to card \"Card Name\""),
    ScriptTemplate(name: "show all cards", category: "Navigation",
        code: "show all cards"),
    ScriptTemplate(name: "create card", category: "Navigation",
        code: "create a new card"),
    ScriptTemplate(name: "create card (bg)", category: "Navigation",
        code: "create a new card with background \"Background 1\""),

    // Variables & Data
    ScriptTemplate(name: "put into variable", category: "Variables",
        code: "put \"value\" into myVar"),
    ScriptTemplate(name: "put into field", category: "Variables",
        code: "put \"Hello\" into field \"Name\""),
    ScriptTemplate(name: "get field value", category: "Variables",
        code: "get field \"Name\""),
    ScriptTemplate(name: "add to variable", category: "Variables",
        code: "add 1 to counter"),
    ScriptTemplate(name: "subtract from", category: "Variables",
        code: "subtract 1 from counter"),
    ScriptTemplate(name: "multiply by", category: "Variables",
        code: "multiply price by 1.08"),
    ScriptTemplate(name: "divide by", category: "Variables",
        code: "divide total by count"),
    ScriptTemplate(name: "global variable", category: "Variables",
        code: "global gMyGlobal"),

    // Control Flow
    ScriptTemplate(name: "if / then / else", category: "Control",
        code: "if condition then\n  \nelse\n  \nend if"),
    ScriptTemplate(name: "repeat N times", category: "Control",
        code: "repeat 10\n  \nend repeat"),
    ScriptTemplate(name: "repeat with counter", category: "Control",
        code: "repeat with i = 1 to 10\n  \nend repeat"),
    ScriptTemplate(name: "repeat while", category: "Control",
        code: "repeat while condition\n  \nend repeat"),
    ScriptTemplate(name: "exit repeat", category: "Control",
        code: "exit repeat"),
    ScriptTemplate(name: "next repeat", category: "Control",
        code: "next repeat"),

    // Dialogs
    ScriptTemplate(name: "answer (alert)", category: "Dialogs",
        code: "answer \"Hello, World!\""),
    ScriptTemplate(name: "ask (input dialog)", category: "Dialogs",
        code: "ask \"What is your name?\""),

    // Speech
    ScriptTemplate(name: "say text", category: "Speech",
        code: "say \"this is a test of the speech support in Hype!\""),
    ScriptTemplate(name: "activate listener", category: "Speech",
        code: "set activateListener to true"),
    ScriptTemplate(name: "deactivate listener", category: "Speech",
        code: "set activateListener to false"),
    ScriptTemplate(name: "on listen", category: "Speech",
        code: "on listen spokenText\n  put spokenText into field \"lastSpeech\"\n  pass listen\nend listen"),

    // Object Commands
    ScriptTemplate(name: "set property", category: "Objects",
        code: "set the name of button 1 to \"New Name\""),
    ScriptTemplate(name: "set style", category: "Objects",
        code: "set the style of button \"btn\" to \"default\""),
    ScriptTemplate(name: "set url of webpage", category: "Objects",
        code: "set the url of webpage \"web\" to \"https://example.com\""),
    ScriptTemplate(name: "hide part", category: "Objects",
        code: "hide field \"secret\""),
    ScriptTemplate(name: "show part", category: "Objects",
        code: "show field \"secret\""),
    ScriptTemplate(name: "delete part", category: "Objects",
        code: "delete button \"old\""),
    ScriptTemplate(name: "mark card", category: "Objects",
        code: "mark this card"),

    // Commands
    ScriptTemplate(name: "beep", category: "Commands",
        code: "beep"),
    ScriptTemplate(name: "wait seconds", category: "Commands",
        code: "wait 2"),
    ScriptTemplate(name: "visual effect", category: "Commands",
        code: "visual effect dissolve"),
    ScriptTemplate(name: "pass message", category: "Commands",
        code: "pass mouseUp"),
    ScriptTemplate(name: "send message", category: "Commands",
        code: "send \"mouseUp\" to button \"other\""),
    ScriptTemplate(name: "do expression", category: "Commands",
        code: "do field \"script\""),

    // Functions
    ScriptTemplate(name: "custom function", category: "Functions",
        code: "function myFunction param1\n  return param1 & \" processed\"\nend myFunction"),
    ScriptTemplate(name: "length()", category: "Functions",
        code: "length(\"hello\")"),
    ScriptTemplate(name: "offset()", category: "Functions",
        code: "offset(\"needle\", \"haystack\")"),
    ScriptTemplate(name: "random()", category: "Functions",
        code: "random(100)"),
    ScriptTemplate(name: "sqrt()", category: "Functions",
        code: "sqrt(16)"),
    ScriptTemplate(name: "the number of", category: "Functions",
        code: "the number of cards"),

    // Operators
    ScriptTemplate(name: "is in", category: "Operators",
        code: "\"abc\" is in \"xabcx\""),
    ScriptTemplate(name: "is a number", category: "Operators",
        code: "x is a number"),
    ScriptTemplate(name: "there is a", category: "Operators",
        code: "there is a button \"OK\""),
    ScriptTemplate(name: "contains", category: "Operators",
        code: "field \"data\" contains \"search\""),

    // AI
    ScriptTemplate(name: "ask AI", category: "AI",
        code: "ask ai \"Summarize the current scene and suggest one improvement\"\nput it into field \"output\""),
    ScriptTemplate(name: "ask AI with model", category: "AI",
        code: "ask ai \"Write a title screen tagline\" with model \"llama3.2\"\nput it into field \"output\""),
    ScriptTemplate(name: "ollama()", category: "AI",
        code: "put ollama(\"Write one line of dialog for the shopkeeper\") into field \"output\""),
    ScriptTemplate(name: "ollama(model,prompt)", category: "AI",
        code: "put ollama(\"llama3.2\", \"Generate a short quest hook\") into field \"output\""),
    ScriptTemplate(name: "the aiModel", category: "AI",
        code: "put the aiModel into field \"output\""),
    ScriptTemplate(name: "the aiModels", category: "AI",
        code: "put the aiModels into field \"output\""),
    ScriptTemplate(name: "await ollama()", category: "AI",
        code: "put await ollama(\"Summarize the current card\") into field \"output\""),
    ScriptTemplate(name: "ask AI callback", category: "AI",
        code: "on mouseUp\n  ask ai \"Write a short mission briefing\" with message \"aiFinished\"\nend mouseUp\n\non aiFinished requestId, eventName\n  if eventName is \"completed\" then\n    put the body of request requestId into field \"output\"\n  end if\nend aiFinished"),

    // SpriteKit Events
    ScriptTemplate(name: "on sceneDidLoad", category: "SpriteKit",
        code: "on sceneDidLoad\n  \nend sceneDidLoad"),
    ScriptTemplate(name: "on openScene", category: "SpriteKit",
        code: "on openScene\n  \nend openScene"),
    ScriptTemplate(name: "on closeScene", category: "SpriteKit",
        code: "on closeScene\n  \nend closeScene"),
    ScriptTemplate(name: "on frameUpdate", category: "SpriteKit",
        code: "on frameUpdate\n  -- Called every frame\n  -- Use sparingly!\nend frameUpdate"),
    ScriptTemplate(name: "on beginContact", category: "SpriteKit",
        code: "on beginContact\n  -- Physics contact started\nend beginContact"),
    ScriptTemplate(name: "on endContact", category: "SpriteKit",
        code: "on endContact\n  -- Physics contact ended\nend endContact"),
    ScriptTemplate(name: "on actionFinished", category: "SpriteKit",
        code: "on actionFinished\n  -- Action completed\nend actionFinished"),
    ScriptTemplate(name: "on keyDown", category: "SpriteKit",
        code: "on keyDown\n  -- Arrow keys arrive as \"up\", \"down\", \"left\", \"right\"\nend keyDown"),
    ScriptTemplate(name: "on keyUp", category: "SpriteKit",
        code: "on keyUp\n  -- the key is the released key name\nend keyUp"),

    // SpriteKit Commands
    ScriptTemplate(name: "create sprite", category: "SpriteKit",
        code: "create sprite \"name\" with asset \"assetName\""),
    ScriptTemplate(name: "create scene", category: "SpriteKit",
        code: "create scene \"name\" in spritearea \"areaName\" with size 400,300"),
    ScriptTemplate(name: "create spritearea", category: "SpriteKit",
        code: "create spritearea \"name\" at rect 20,20,760,560"),
    ScriptTemplate(name: "HTTP request", category: "Networking",
        code: "put request \"http://localhost:8080/health\" into reqId\nput the body of request reqId into field \"output\""),
    ScriptTemplate(name: "HTTP request callback", category: "Networking",
        code: "on mouseUp\n  request \"http://localhost:8080/score\" with message \"requestFinished\"\nend mouseUp\n\non requestFinished requestId, eventName\n  if eventName is \"completed\" then\n    put the body of request requestId into field \"output\"\n  else\n    put the error of request requestId into field \"output\"\n  end if\nend requestFinished"),
    ScriptTemplate(name: "HTTP listener", category: "Networking",
        code: "on openStack\n  listen for http on port 8080 host \"127.0.0.1\" with message \"networkRequest\"\nend openStack\n\non networkRequest requestId, eventName\n  if eventName is \"request\" then\n    reply to request requestId with status 200 body \"hello from Hype\"\n  end if\nend networkRequest"),
    ScriptTemplate(name: "TCP connect", category: "Networking",
        code: "on mouseUp\n  connect to host \"127.0.0.1\" on port 9000 with message \"socketEvent\"\nend mouseUp\n\non socketEvent connectionId, eventName\n  if eventName is \"connected\" then\n    send \"ping\" to connection connectionId\n  end if\nend socketEvent"),
    ScriptTemplate(name: "set sprite property", category: "SpriteKit",
        code: "set the loc of sprite \"name\" to \"200,200\""),
    ScriptTemplate(name: "set sprite text", category: "SpriteKit",
        code: "set the text of sprite \"label1\" to \"Score: 100\""),
    ScriptTemplate(name: "set sprite color", category: "SpriteKit",
        code: "set the fillColor of sprite \"shape1\" to \"#FF0000\""),
    ScriptTemplate(name: "set sprite alpha", category: "SpriteKit",
        code: "set the alpha of sprite \"player\" to 0.5"),
    ScriptTemplate(name: "set sprite rotation", category: "SpriteKit",
        code: "set the rotation of sprite \"player\" to 45"),
    ScriptTemplate(name: "set sprite hidden", category: "SpriteKit",
        code: "set the hidden of sprite \"enemy\" to true"),
    ScriptTemplate(name: "set sprite size", category: "SpriteKit",
        code: "set the width of sprite \"player\" to 64"),
    ScriptTemplate(name: "remove sprite", category: "SpriteKit",
        code: "remove sprite \"name\""),
    ScriptTemplate(name: "pause scene", category: "SpriteKit",
        code: "pause scene \"main\""),
    ScriptTemplate(name: "resume scene", category: "SpriteKit",
        code: "resume scene \"main\""),
]

/// Grouped categories in display order.
private let categoryOrder = ["Events", "SpriteKit", "Navigation", "Variables", "Control", "Dialogs", "Speech", "Objects", "Commands", "Functions", "Operators", "AI"]

func scriptEditorTemplateNames(for category: String) -> [String] {
    scriptTemplates
        .filter { $0.category == category }
        .map(\.name)
}

// MARK: - Script Editor View

struct ScriptEditor: View {
    @Binding var document: HypeDocumentWrapper
    @Environment(\.hypeTheme) private var hypeTheme
    let partId: UUID?  // backward compat — maps to .part(id)
    var target: ScriptTarget? = nil  // preferred; overrides partId
    /// Optional 1-based line number to highlight as a runtime error
    /// location when the editor first appears. Passed through from
    /// `openScriptEditorWindow` after a `.showScriptError`
    /// notification fires. `nil` means no highlight.
    var initialErrorLine: Int? = nil
    /// Optional error message to display in the red banner at the
    /// bottom of the editor when it opens from a runtime failure.
    var initialErrorMessage: String? = nil
    /// Stable identity key for the target this editor is editing,
    /// matching `ScriptTarget.identityKey`. Used to filter
    /// `.refreshScriptError` broadcasts so a script editor for one
    /// part doesn't react to error refreshes intended for another.
    /// Optional for backward compatibility with the in-place
    /// (`.sheet`-based) usage in `PropertyInspector` — when `nil`,
    /// the editor doesn't subscribe to refreshes at all.
    var identityKey: String? = nil
    var onDone: (() -> Void)? = nil
    @AppStorage("hypeAppScript") private var hypeAppScript: String = ""
    @State private var scriptText: String = ""
    @State private var selectedRange: NSRange = NSRange(location: 0, length: 0)
    /// Runtime error banner text (from a script failure that opened this
    /// editor). Syntax problems use `diagnostics` instead.
    @State private var errorMessage: String?
    @State private var selectedCategory: String = "Events"
    /// The 1-based line number currently highlighted as a runtime error.
    /// Cleared when the user edits the script.
    @State private var errorHighlightLine: Int? = nil

    @StateObject private var editorController = ScriptEditorController()
    /// Current syntax problems. Kept up to date by a debounced live check
    /// so the gutter and status bar always reflect the script; painted
    /// inline (line background + squiggle + problem list) once the user
    /// runs Check Syntax, until every error is fixed.
    @State private var diagnostics: [HypeTalkDiagnostic] = []
    @State private var showsInlineDiagnostics = false
    @State private var showProblems = false
    @State private var hasLiveResult = false
    @State private var liveCheckTask: Task<Void, Never>?
    /// Transient confirmation ("No syntax errors") shown after a check.
    @State private var checkFlash: String?
    @State private var flashTask: Task<Void, Never>?
    @State private var showGoToLine = false
    @State private var goToLineText = ""
    /// Prompt queued for the Script AI pane (e.g. "Fix with AI").
    @State private var queuedAIPrompt: String?

    private var resolvedTarget: ScriptTarget? {
        scriptEditorResolvedTarget(in: document.document, target: target, partId: partId)
    }

    private var partNames: [String] {
        document.document.parts.map { $0.name }.filter { !$0.isEmpty }
    }

    private var handlerEntries: [ScriptEditorText.HandlerEntry] {
        ScriptEditorText.handlers(in: scriptText)
    }

    var body: some View {
        HSplitView {
            // Left: Command palette
            commandPalette
                .frame(minWidth: 150, idealWidth: 180, maxWidth: 240)

            // Center: Code editor
            VStack(spacing: 0) {
                editorToolbar

                // Editor — picks up the active theme's script
                // sub-palette via the cascade-resolved hypeTheme
                // environment value injected by MainContentView.
                HypeTalkTextView(
                    text: $scriptText,
                    selectedRange: $selectedRange,
                    partNames: partNames,
                    errorHighlightLine: $errorHighlightLine,
                    accessibilityIdentifier: HypeAccessibilityID.scriptEditorText,
                    scriptTheme: hypeTheme.scriptTheme,
                    diagnostics: diagnostics,
                    showsInlineDiagnostics: showsInlineDiagnostics,
                    controller: editorController
                )
                .frame(minHeight: 200)

                // Runtime error banner — kept semantically red but
                // tinted from the active script theme.
                if let error = errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.octagon.fill")
                        Text(error)
                            .textSelection(.enabled)
                        Spacer()
                        if let line = errorHighlightLine {
                            Button("Show Line \(line)") { editorController.goToLine(line) }
                                .buttonStyle(.borderless)
                        }
                    }
                    .foregroundColor(.red)
                    .font(.system(size: 11))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(hypeTheme.scriptTheme.error.swiftUIColor.opacity(0.15))
                    .accessibilityIdentifier("scriptEditor.runtimeError")
                }

                if showsInlineDiagnostics && showProblems && !diagnostics.isEmpty {
                    problemsList
                }

                statusBar
            }
            .frame(minWidth: 360)

            ScriptEditorAIView(
                document: $document,
                scriptText: $scriptText,
                selectedRange: $selectedRange,
                target: resolvedTarget,
                onApplyScript: { script, verified in applyAIScript(script, verified: verified) },
                onInsertSnippet: { snippet in insertSnippet(snippet) },
                queuedPrompt: $queuedAIPrompt
            )
            .frame(minWidth: 240, idealWidth: 300, maxWidth: 480)
            .accessibilityIdentifier(HypeAccessibilityID.scriptEditorAI)
        }
        .onAppear {
            loadScript()
            runLiveCheck()
            // Seed the runtime-error highlight and banner from the
            // values passed in by `openScriptEditorWindow`.
            if let line = initialErrorLine, line > 0 {
                errorHighlightLine = line
            }
            if let msg = initialErrorMessage, !msg.isEmpty {
                errorMessage = msg
            }
        }
        .onChange(of: partId) { _, _ in loadScript() }
        .onChange(of: resolvedTarget?.identityKey) { _, _ in
            loadScript()
            resetDiagnostics()
            runLiveCheck()
        }
        .onChange(of: scriptText) { _, _ in
            // Once the user starts editing, the runtime error
            // location is no longer reliable — clear it.
            errorHighlightLine = nil
            errorMessage = nil
            applyScript()
            scheduleLiveCheck()
        }
        .onChange(of: storedScript) { _, newValue in
            // Another surface (the main AI chat, the message box, an
            // undo in the stack) changed this object's script while the
            // editor is open — show the new text instead of letting a
            // stale buffer overwrite it.
            if newValue != scriptText {
                scriptText = newValue
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshScriptError)) { notification in
            // A repeated runtime error fired for the same target
            // while this editor is already on screen. Refresh our
            // highlight and banner instead of opening a duplicate.
            guard let myKey = identityKey else { return }
            let info = notification.userInfo ?? [:]
            guard let theirKey = info["identityKey"] as? String,
                  theirKey == myKey else { return }
            if let line = info["line"] as? Int, line > 0 {
                errorHighlightLine = line
            }
            if let msg = info["message"] as? String, !msg.isEmpty {
                errorMessage = msg
            }
        }
        .onDisappear {
            liveCheckTask?.cancel()
            flashTask?.cancel()
            applyScript()
        }
        // Outer surface — paint the chrome with the inspector
        // background token so the whole editor window picks up
        // theme swaps (split-view background, list background).
        .background(hypeTheme.inspectorBackground.swiftUIColor)
        // Force chrome colorScheme so command-palette labels and
        // toolbar text remain readable against the themed bg.
        .environment(\.colorScheme, hypeTheme.chromeColorScheme)
        .accessibilityLabel("Script Editor")
        .accessibilityIdentifier(HypeAccessibilityID.scriptEditor)
    }

    // MARK: - Toolbar

    private var editorToolbar: some View {
        HStack(spacing: 6) {
            handlersMenu

            Spacer(minLength: 4)

            // Wide editor columns show text labels; narrow ones collapse
            // Comment and Format to icons so "Check Syntax" is never
            // truncated.
            ViewThatFits(in: .horizontal) {
                toolbarButtons(compact: false)
                toolbarButtons(compact: true)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(hypeTheme.toolbarBackground.swiftUIColor)
        .environment(\.colorScheme, hypeTheme.toolbarColorScheme)
    }

    private func toolbarButtons(compact: Bool) -> some View {
        HStack(spacing: 6) {
                Button { editorController.showFind() } label: {
                    Image(systemName: "magnifyingglass")
                }
                .help("Find and Replace (⌘F)")
                .accessibilityLabel("Find")
                .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.find"))

                Button { showGoToLine = true } label: {
                    Image(systemName: "arrow.right.to.line")
                }
                .keyboardShortcut("l", modifiers: .command)
                .help("Go to Line… (⌘L)")
                .accessibilityLabel("Go to Line")
                .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.goToLine"))
                .popover(isPresented: $showGoToLine, arrowEdge: .bottom) { goToLinePopover }

                Button { shiftIndent(right: false) } label: {
                    Image(systemName: "decrease.indent")
                }
                .keyboardShortcut("[", modifiers: .command)
                .help("Shift Left (⌘[)")
                .accessibilityLabel("Shift Left")
                .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.outdent"))

                Button { shiftIndent(right: true) } label: {
                    Image(systemName: "increase.indent")
                }
                .keyboardShortcut("]", modifiers: .command)
                .help("Shift Right (⌘])")
                .accessibilityLabel("Shift Right")
                .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.indent"))

                Button { toggleComment() } label: {
                    if compact {
                        Text("--").font(.system(size: 12, weight: .semibold, design: .monospaced))
                    } else {
                        Text("Comment")
                    }
                }
                    .keyboardShortcut("/", modifiers: .command)
                    .accessibilityLabel("Comment")
                    .help("Comment or Uncomment Selected Lines (⌘/)")
                    .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.comment"))

                Button { reformatScript() } label: {
                    if compact {
                        Image(systemName: "text.alignleft")
                    } else {
                        Text("Format")
                    }
                }
                    .keyboardShortcut("i", modifiers: .control)
                    .accessibilityLabel("Format")
                    .help("Re-indent the Script (⌃I)")
                    .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.format"))

                Button { checkSyntax() } label: {
                    Label("Check Syntax", systemImage: "checkmark.seal")
                }
                .keyboardShortcut("k", modifiers: .command)
                .help("Check Syntax with the HypeTalk Interpreter (⌘K)")
                .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.checkSyntax"))
                    }
        .fixedSize()
    }

    private var handlersMenu: some View {
        Menu {
            if handlerEntries.isEmpty {
                Text("No handlers")
            } else {
                ForEach(handlerEntries) { entry in
                    Button("\(entry.keyword) \(entry.name)  —  line \(entry.line)") {
                        editorController.goToLine(entry.line)
                    }
                }
            }
        } label: {
            Label(currentHandlerTitle, systemImage: "list.bullet.indent")
                .font(.system(size: 12, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Jump to a handler")
        .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.handlers"))
    }

    /// Name of the handler containing the caret, for the jump menu label.
    private var currentHandlerTitle: String {
        let caret = editorController.caretLine
        guard let entry = handlerEntries.last(where: { $0.line <= caret }) else {
            return handlerEntries.isEmpty ? "Script Editor" : "Handlers"
        }
        return "\(entry.keyword) \(entry.name)"
    }

    private var goToLinePopover: some View {
        HStack(spacing: 6) {
            Text("Line:")
            TextField("1–\(editorController.lineCount)", text: $goToLineText)
                .frame(width: 70)
                .onSubmit { performGoToLine() }
            Button("Go") { performGoToLine() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(10)
    }

    private func performGoToLine() {
        if let line = Int(goToLineText.trimmingCharacters(in: .whitespaces)) {
            editorController.goToLine(line)
        }
        showGoToLine = false
        goToLineText = ""
    }

    // MARK: - Problems list & status bar

    private var problemsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("Problems")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(diagnostics.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 5)
                    .background(Capsule().fill(Color.red.opacity(0.2)))
                Spacer()
                Button {
                    queuedAIPrompt = "Fix every syntax error in this script. Keep its behavior and all handlers the same."
                } label: {
                    Label("Fix with AI", systemImage: "wand.and.sparkles")
                }
                .buttonStyle(.borderless)
                .help("Ask Script AI to fix these errors; its fix is re-checked before it is applied")
                .accessibilityIdentifier("scriptEditor.problems.fixWithAI")
                Button {
                    showProblems = false
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Hide problems")
            }
            .font(.system(size: 11))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(diagnostics) { diagnostic in
                        Button {
                            editorController.goToLine(
                                diagnostic.line,
                                column: diagnostic.column,
                                length: diagnostic.length
                            )
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "xmark.octagon.fill")
                                    .foregroundColor(.red)
                                Text("Line \(diagnostic.line)")
                                    .monospacedDigit()
                                    .foregroundColor(.secondary)
                                    .frame(width: 58, alignment: .leading)
                                Text(diagnostic.message)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .font(.system(size: 11))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Go to line \(diagnostic.line)")
                        .accessibilityIdentifier("scriptEditor.problem.\(diagnostic.line)")
                    }
                }
            }
            .frame(maxHeight: 120)
        }
        .background(hypeTheme.scriptTheme.error.swiftUIColor.opacity(0.08))
        .overlay(Rectangle().frame(height: 1).foregroundColor(Color.red.opacity(0.25)), alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scriptEditor.problems")
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            syntaxStatus
            Spacer()
            if editorController.selectionLength > 0 {
                Text("\(editorController.selectionLength) selected")
                    .foregroundColor(.secondary)
            }
            Text("Ln \(editorController.caretLine), Col \(editorController.caretColumn)")
                .monospacedDigit()
            Text("\(editorController.lineCount) line\(editorController.lineCount == 1 ? "" : "s")")
                .monospacedDigit()
                .foregroundColor(.secondary)
        }
        .font(.system(size: 11))
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(hypeTheme.toolbarBackground.swiftUIColor)
        .environment(\.colorScheme, hypeTheme.toolbarColorScheme)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scriptEditor.statusBar")
    }

    @ViewBuilder
    private var syntaxStatus: some View {
        if let flash = checkFlash {
            Label(flash, systemImage: "checkmark.circle.fill")
                .foregroundColor(.green)
                .accessibilityIdentifier("scriptEditor.syntaxStatus")
        } else if !diagnostics.isEmpty {
            Button {
                showsInlineDiagnostics = true
                showProblems.toggle()
                if showProblems, let first = diagnostics.first {
                    editorController.goToLine(first.line, column: first.column, length: first.length)
                }
            } label: {
                Label(
                    "\(diagnostics.count) syntax error\(diagnostics.count == 1 ? "" : "s")",
                    systemImage: "xmark.octagon.fill"
                )
                .foregroundColor(.red)
            }
            .buttonStyle(.borderless)
            .help(showProblems ? "Hide the problem list" : "Show the problem list")
            .accessibilityIdentifier("scriptEditor.syntaxStatus")
        } else if hasLiveResult && !scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Label("No syntax errors", systemImage: "checkmark.circle")
                .foregroundColor(.secondary)
                .accessibilityIdentifier("scriptEditor.syntaxStatus")
        }
    }

    // MARK: - Command Palette

    private var commandPalette: some View {
        VStack(spacing: 0) {
            Text("Commands")
                .font(.system(size: 11, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(hypeTheme.toolbarBackground.swiftUIColor)
                .environment(\.colorScheme, hypeTheme.toolbarColorScheme)

            List {
                ForEach(categoryOrder, id: \.self) { category in
                    Section(header: Text(category).font(.system(size: 10, weight: .bold))) {
                        ForEach(templatesForCategory(category)) { template in
                            Button(action: { insertTemplate(template) }) {
                                Text(template.name)
                                    .font(.system(size: 11))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 1)
                            .accessibilityIdentifier(HypeAccessibilityID.scriptTemplate(template.name))
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .accessibilityIdentifier(HypeAccessibilityID.scriptEditorCommands)
        }
    }

    private func templatesForCategory(_ category: String) -> [ScriptTemplate] {
        scriptTemplates.filter { $0.category == category }
    }

    /// Insert a palette template at the cursor as one undoable edit. An
    /// empty script is replaced outright; otherwise the template goes on
    /// its own line(s) at the caret, matching the current line's indent.
    private func insertTemplate(_ template: ScriptTemplate) {
        let trimmed = scriptText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if !editorController.replaceAll(with: template.code, actionName: "Insert \(template.name)") {
                scriptText = template.code
            }
            return
        }
        let ns = scriptText as NSString
        let selection = editorController.selection
        guard selection.location <= ns.length else { return }
        let lineRange = ns.lineRange(for: NSRange(location: selection.location, length: 0))
        let currentLine = ns.substring(with: lineRange).trimmingCharacters(in: .newlines)
        let indent = String(currentLine.prefix(while: { $0 == " " }))
        let indented = template.code
            .components(separatedBy: "\n")
            .map { $0.isEmpty ? $0 : indent + $0 }
            .joined(separator: "\n")

        let lineEnd = lineRange.location + (currentLine as NSString).length
        if currentLine.trimmingCharacters(in: .whitespaces).isEmpty {
            // Blank line: fill it in place (its newline is kept).
            let range = NSRange(location: lineRange.location, length: lineEnd - lineRange.location)
            if !editorController.replace(range: range, with: indented, actionName: "Insert \(template.name)",
                                         select: NSRange(location: range.location + (indented as NSString).length, length: 0)) {
                scriptText = ns.replacingCharacters(in: range, with: indented)
            }
            return
        }
        // Otherwise insert on a new line after the caret's line.
        let location = lineEnd
        let insertion = "\n" + indented
        if !editorController.replace(range: NSRange(location: location, length: 0), with: insertion,
                                     actionName: "Insert \(template.name)",
                                     select: NSRange(location: location + (insertion as NSString).length, length: 0)) {
            scriptText = ns.replacingCharacters(in: NSRange(location: location, length: 0), with: insertion)
        }
    }

    // MARK: - Script Operations

    private func sceneScript(partId: UUID, sceneId: UUID) -> String {
        guard let part = document.document.parts.first(where: { $0.id == partId }),
              let areaSpec = part.spriteAreaSpecModel,
              let entry = areaSpec.scenes.first(where: { $0.id == sceneId }) else {
            return ""
        }
        return entry.scene.script
    }

    private func nodeScript(partId: UUID, nodeId: UUID) -> String {
        guard let part = document.document.parts.first(where: { $0.id == partId }),
              let areaSpec = part.spriteAreaSpecModel else {
            return ""
        }
        for entry in areaSpec.scenes {
            if let node = entry.scene.node(id: nodeId) {
                return node.script
            }
        }
        return ""
    }

    private func nodeInfo(partId: UUID, nodeId: UUID) -> (sceneId: UUID, node: HypeNodeSpec)? {
        guard let part = document.document.parts.first(where: { $0.id == partId }),
              let areaSpec = part.spriteAreaSpecModel else {
            return nil
        }
        for entry in areaSpec.scenes {
            if let node = entry.scene.node(id: nodeId) {
                return (entry.id, node)
            }
        }
        return nil
    }

    private func updateSceneScript(partId: UUID, sceneId: UUID, script: String) {
        document.document.updatePart(id: partId) { part in
            part.updateSpriteAreaSpec { areaSpec in
                guard let index = areaSpec.scenes.firstIndex(where: { $0.id == sceneId }) else { return }
                areaSpec.scenes[index].scene.script = script
                if areaSpec.scenes[index].id == areaSpec.activeSceneID {
                    areaSpec.setActiveScene(areaSpec.scenes[index].scene)
                }
            }
        }
    }

    private func updateNodeScript(partId: UUID, nodeId: UUID, script: String) {
        document.document.updatePart(id: partId) { part in
            part.updateSpriteAreaSpec { areaSpec in
                for index in areaSpec.scenes.indices {
                    var scene = areaSpec.scenes[index].scene
                    if scene.updateNode(id: nodeId, { $0.script = script }) {
                        areaSpec.scenes[index].scene = scene
                        return
                    }
                }
            }
        }
    }

    private func loadScript() {
        guard let t = resolvedTarget else { scriptText = ""; return }
        switch t {
        case .part(let id):
            scriptText = document.document.parts.first(where: { $0.id == id })?.script ?? ""
        case .card(let id):
            scriptText = document.document.cards.first(where: { $0.id == id })?.script ?? ""
        case .background(let id):
            scriptText = document.document.backgrounds.first(where: { $0.id == id })?.script ?? ""
        case .scene(let partId, let sceneId):
            scriptText = sceneScript(partId: partId, sceneId: sceneId)
        case .node(let partId, let nodeId):
            scriptText = nodeScript(partId: partId, nodeId: nodeId)
        case .stack:
            scriptText = document.document.stack.script
        case .hype:
            scriptText = hypeAppScript
        }
        scriptText = scriptEditorDisplayedScriptText(storedScript: scriptText)
    }

    private func toggleComment() {
        editorController.apply(
            ScriptEditorText.toggleComment(text: scriptText, selection: editorController.selection),
            actionName: "Comment"
        )
    }

    private func shiftIndent(right: Bool) {
        editorController.apply(
            ScriptEditorText.shiftIndent(text: scriptText, selection: editorController.selection, right: right),
            actionName: right ? "Shift Right" : "Shift Left"
        )
    }

    private func reformatScript() {
        let formatted = ScriptEditorText.reformat(scriptText)
        guard formatted != scriptText else { return }
        if !editorController.replaceAll(with: formatted, actionName: "Format Script") {
            scriptText = formatted
        }
    }

    private func defaultTemplate(for target: ScriptTarget?) -> String {
        guard let t = target else { return "" }
        switch t {
        case .part(let id):
            let part = document.document.parts.first(where: { $0.id == id })
            if part?.partType == .button {
                return "on mouseUp\n  \n  pass mouseUp\nend mouseUp"
            } else if part?.partType == .field {
                return "on enterKey\n  \nend enterKey"
            } else if part?.partType == .spriteArea {
                return "on sceneDidLoad\n  \nend sceneDidLoad"
            }
            return ""
        case .card:
            return "on openCard\n  \n  pass openCard\nend openCard"
        case .background:
            return "on openCard\n  \n  pass openCard\nend openCard"
        case .scene:
            return "on sceneDidLoad\n  \nend sceneDidLoad"
        case .node(let partId, let nodeId):
            let type = nodeInfo(partId: partId, nodeId: nodeId)?.node.nodeType
            switch type {
            case .sprite, .shape, .label:
                return "on mouseDown\n  \n  pass mouseDown\nend mouseDown"
            case .audio, .video:
                return "on openScene\n  \nend openScene"
            default:
                return "on mouseDown\n  \nend mouseDown"
            }
        case .stack:
            return "on openStack\n  \nend openStack"
        case .hype:
            return "-- Global Hype app-level script\n-- Stored in this Mac's app preferences, not in the current stack.\n-- For portable stack behavior, put handlers in this stack's script instead.\n"
        }
    }

    // MARK: - Syntax checking

    /// Check Syntax: run the HypeTalk checker, highlight every error
    /// inline, list them, and jump to the first.
    private func checkSyntax() {
        liveCheckTask?.cancel()
        let found = HypeTalkSyntaxChecker.check(scriptText)
        diagnostics = found
        hasLiveResult = true
        if let first = found.first {
            showsInlineDiagnostics = true
            showProblems = true
            editorController.goToLine(first.line, column: first.column, length: first.length)
        } else {
            showsInlineDiagnostics = false
            showProblems = false
            flash(scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  ? "Script is empty"
                  : "No syntax errors")
        }
    }

    /// Debounced re-check while typing. Keeps the gutter and status bar
    /// current; inline highlights (if a check turned them on) follow along
    /// and switch off once everything is fixed.
    private func scheduleLiveCheck() {
        liveCheckTask?.cancel()
        liveCheckTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            runLiveCheck()
        }
    }

    private func runLiveCheck() {
        diagnostics = HypeTalkSyntaxChecker.check(scriptText)
        hasLiveResult = true
        if diagnostics.isEmpty {
            showsInlineDiagnostics = false
            showProblems = false
        }
    }

    private func resetDiagnostics() {
        diagnostics = []
        showsInlineDiagnostics = false
        showProblems = false
        hasLiveResult = false
    }

    private func flash(_ message: String) {
        flashTask?.cancel()
        checkFlash = message
        flashTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            checkFlash = nil
        }
    }

    // MARK: - AI integration

    /// Put an AI-authored script in the editor as one undoable edit.
    private func applyAIScript(_ script: String, verified: Bool) {
        if !editorController.replaceAll(with: script, actionName: "AI Script") {
            scriptText = script
        }
        if verified {
            liveCheckTask?.cancel()
            diagnostics = HypeTalkSyntaxChecker.check(script)
            hasLiveResult = true
            showsInlineDiagnostics = false
            showProblems = false
            flash("AI script verified — no syntax errors")
        } else {
            let found = HypeTalkSyntaxChecker.check(script)
            diagnostics = found
            hasLiveResult = true
            showsInlineDiagnostics = !found.isEmpty
            showProblems = !found.isEmpty
            if let first = found.first {
                editorController.goToLine(first.line, column: first.column, length: first.length)
            }
        }
    }

    /// Insert an example snippet from Script AI at the cursor (undoable).
    private func insertSnippet(_ snippet: String) {
        let selection = editorController.selection
        let ns = scriptText as NSString
        guard selection.location <= ns.length else { return }
        let replaced = editorController.replace(
            range: selection,
            with: snippet,
            actionName: "Insert Example",
            select: NSRange(location: selection.location + (snippet as NSString).length, length: 0)
        )
        if !replaced {
            scriptText = ns.replacingCharacters(in: selection, with: snippet)
        }
    }

    /// The script currently stored in the document for this target.
    private var storedScript: String {
        guard let t = resolvedTarget else { return scriptText }
        switch t {
        case .part(let id):
            return document.document.parts.first(where: { $0.id == id })?.script ?? ""
        case .card(let id):
            return document.document.cards.first(where: { $0.id == id })?.script ?? ""
        case .background(let id):
            return document.document.backgrounds.first(where: { $0.id == id })?.script ?? ""
        case .scene(let partId, let sceneId):
            return sceneScript(partId: partId, sceneId: sceneId)
        case .node(let partId, let nodeId):
            return nodeScript(partId: partId, nodeId: nodeId)
        case .stack:
            return document.document.stack.script
        case .hype:
            return hypeAppScript
        }
    }

    private func applyScript() {
        guard let t = resolvedTarget else { return }
        switch t {
        case .part(let id):
            document.document.updatePart(id: id) { $0.script = scriptText }
        case .card(let id):
            if let idx = document.document.cards.firstIndex(where: { $0.id == id }) {
                document.document.cards[idx].script = scriptText
            }
        case .background(let id):
            if let idx = document.document.backgrounds.firstIndex(where: { $0.id == id }) {
                document.document.backgrounds[idx].script = scriptText
            }
        case .scene(let partId, let sceneId):
            updateSceneScript(partId: partId, sceneId: sceneId, script: scriptText)
        case .node(let partId, let nodeId):
            updateNodeScript(partId: partId, nodeId: nodeId, script: scriptText)
        case .stack:
            document.document.stack.script = scriptText
        case .hype:
            hypeAppScript = scriptText
        }
    }
}
