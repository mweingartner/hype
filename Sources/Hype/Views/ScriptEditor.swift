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
    @AppStorage("scriptEditor.showLibrary") private var showLibrary = true
    @AppStorage("scriptEditor.showAI") private var showAI = true
    /// Bumped to focus the library's search field (⇧⌘L).
    @State private var libraryFocusRequest = 0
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
    /// Transient status-bar message ("No syntax errors", where a snippet
    /// went) with its symbol and tint.
    @State private var checkFlash: String?
    @State private var flashSymbol = "checkmark.circle.fill"
    @State private var flashTint: Color = .green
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
            // Left: snippet library (search, suggestions, preview, drag).
            if showLibrary {
                ScriptLibraryView(
                    targetKind: targetKind,
                    onInsert: { insertLibrarySnippet($0) },
                    focusRequest: libraryFocusRequest
                )
                .frame(minWidth: 210, idealWidth: 250, maxWidth: 380)
            }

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
                    controller: editorController,
                    onSnippetDrop: { id, index in
                        guard let snippet = HypeTalkSnippetCatalog.snippet(id: id) else { return }
                        insertLibrarySnippet(snippet, at: NSRange(location: index, length: 0))
                    },
                    completionVocabulary: completionVocabulary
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

            if showAI {
                ScriptEditorAIView(
                    document: $document,
                    scriptText: $scriptText,
                    selectedRange: $selectedRange,
                    target: resolvedTarget,
                    onApplyScript: { script, verified in applyAIScript(script, verified: verified) },
                    onInsertSnippet: { snippet in insertSnippet(snippet) },
                    queuedPrompt: $queuedAIPrompt
                )
                .frame(minWidth: 260, idealWidth: 320, maxWidth: 520)
                .accessibilityIdentifier(HypeAccessibilityID.scriptEditorAI)
            }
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
        HStack(spacing: 8) {
            panelToggle(
                isOn: $showLibrary,
                symbol: "sidebar.left",
                help: "Show or Hide the Snippet Library (⌃⌘L)",
                id: "script.toggleLibrary"
            )
            .keyboardShortcut("l", modifiers: [.command, .control])

            // Hidden button: ⇧⌘L opens the library and focuses its search.
            Button("") {
                showLibrary = true
                libraryFocusRequest += 1
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)

            jumpBar

            Spacer(minLength: 4)

            // Wide editor columns show text labels; narrow ones collapse
            // to icons so nothing is ever truncated.
            ViewThatFits(in: .horizontal) {
                toolbarButtons(compact: false)
                toolbarButtons(compact: true)
            }
            .controlSize(.small)

            panelToggle(
                isOn: $showAI,
                symbol: "sidebar.right",
                help: "Show or Hide Script AI (⌥⌘0)",
                id: "script.toggleAI"
            )
            .keyboardShortcut("0", modifiers: [.command, .option])
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(hypeTheme.toolbarBackground.swiftUIColor)
        .overlay(Rectangle().frame(height: 1).foregroundColor(Color.primary.opacity(0.08)), alignment: .bottom)
        .environment(\.colorScheme, hypeTheme.toolbarColorScheme)
    }

    private func panelToggle(isOn: Binding<Bool>, symbol: String, help: String, id: String) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { isOn.wrappedValue.toggle() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundColor(isOn.wrappedValue ? .accentColor : .secondary)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help.components(separatedBy: " (").first ?? help)
        .accessibilityValue(isOn.wrappedValue ? "shown" : "hidden")
        .accessibilityIdentifier(HypeAccessibilityID.toolbar(id))
    }

    private func toolbarIcon(_ symbol: String, help: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .frame(width: 22, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityIdentifier(HypeAccessibilityID.toolbar(id))
    }

    private func toolbarButtons(compact: Bool) -> some View {
        HStack(spacing: 2) {
            toolbarIcon("magnifyingglass", help: "Find and Replace (⌘F)", label: "Find", id: "script.find") {
                editorController.showFind()
            }
            toolbarIcon("arrow.right.to.line", help: "Go to Line… (⌘L)", label: "Go to Line", id: "script.goToLine") {
                showGoToLine = true
            }
            .keyboardShortcut("l", modifiers: .command)
            .popover(isPresented: $showGoToLine, arrowEdge: .bottom) { goToLinePopover }

            Divider().frame(height: 16).padding(.horizontal, 4)

            toolbarIcon("decrease.indent", help: "Shift Left (⌘[)", label: "Shift Left", id: "script.outdent") {
                shiftIndent(right: false)
            }
            .keyboardShortcut("[", modifiers: .command)
            toolbarIcon("increase.indent", help: "Shift Right (⌘])", label: "Shift Right", id: "script.indent") {
                shiftIndent(right: true)
            }
            .keyboardShortcut("]", modifiers: .command)
            toolbarIcon("text.badge.minus", help: "Comment or Uncomment Selected Lines (⌘/)", label: "Comment", id: "script.comment") {
                toggleComment()
            }
            .keyboardShortcut("/", modifiers: .command)
            toolbarIcon("text.alignleft", help: "Re-indent the Script (⌃I)", label: "Format", id: "script.format") {
                reformatScript()
            }
            .keyboardShortcut("i", modifiers: .control)

            Divider().frame(height: 16).padding(.horizontal, 4)

            Button { checkSyntax() } label: {
                if compact {
                    Image(systemName: "checkmark.seal")
                } else {
                    Label("Check Syntax", systemImage: "checkmark.seal")
                }
            }
            .buttonStyle(.bordered)
            .keyboardShortcut("k", modifiers: .command)
            .help("Check Syntax with the HypeTalk Interpreter (⌘K)")
            .accessibilityLabel("Check Syntax")
            .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.checkSyntax"))
        }
        .fixedSize()
    }

    /// Xcode-style jump bar: the object being scripted › the handler at
    /// the caret. Click it to jump to any handler.
    private var jumpBar: some View {
        Menu {
            if handlerEntries.isEmpty {
                Text("No handlers yet — add one from the Library")
            } else {
                ForEach(handlerEntries) { entry in
                    Button("\(entry.keyword) \(entry.name)  —  line \(entry.line)") {
                        editorController.goToLine(entry.line)
                    }
                }
            }
        } label: {
            // macOS menu labels render a single Text (plus an icon), so
            // the breadcrumb is one concatenated Text.
            Label {
                Text(targetTitle).foregroundColor(.secondary)
                    + Text("  ›  ").foregroundColor(.secondary)
                    + Text(currentHandlerTitle).fontWeight(.semibold)
            } icon: {
                Image(systemName: targetSymbol)
            }
            .font(.system(size: 12))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help("Jump to a handler")
        .accessibilityLabel("Jump to a handler. Current: \(currentHandlerTitle)")
        .accessibilityIdentifier(HypeAccessibilityID.toolbar("script.handlers"))
    }

    /// Name of the handler containing the caret, for the jump bar.
    private var currentHandlerTitle: String {
        let caret = editorController.caretLine
        guard let entry = handlerEntries.last(where: { $0.line <= caret }) else {
            return handlerEntries.isEmpty ? "No handlers" : "Handlers"
        }
        return "\(entry.keyword) \(entry.name)"
    }

    private var targetTitle: String {
        guard let target = resolvedTarget else { return "Script" }
        switch target {
        case .part(let id):
            guard let part = document.document.parts.first(where: { $0.id == id }) else { return "Part" }
            let name = part.name.isEmpty ? "" : " “\(part.name)”"
            return part.partType.rawValue.capitalized + name
        case .card(let id):
            return "Card “\(document.document.cards.first(where: { $0.id == id })?.name ?? "")”"
        case .background(let id):
            return "Background “\(document.document.backgrounds.first(where: { $0.id == id })?.name ?? "")”"
        case .scene: return "Sprite Scene"
        case .node: return "Sprite Node"
        case .stack: return "Stack “\(document.document.stack.name)”"
        case .hype: return "Hype"
        }
    }

    private var targetSymbol: String {
        switch targetKind {
        case .button: return "button.programmable"
        case .field: return "character.textbox"
        case .card: return "rectangle.portrait"
        case .background: return "rectangle.stack"
        case .stack: return "square.stack.3d.up"
        case .spriteArea, .scene: return "gamecontroller"
        case .node: return "circle.dotted"
        case .other: return "doc.text"
        }
    }

    /// What kind of object this script belongs to, for library
    /// suggestions and where statements go by default.
    private var targetKind: HypeTalkSnippetCatalog.TargetKind {
        guard let target = resolvedTarget else { return .other }
        switch target {
        case .part(let id):
            switch document.document.parts.first(where: { $0.id == id })?.partType {
            case .button?: return .button
            case .field?: return .field
            case .spriteArea?: return .spriteArea
            default: return .other
            }
        case .card: return .card
        case .background: return .background
        case .stack: return .stack
        case .scene: return .scene
        case .node: return .node
        case .hype: return .other
        }
    }

    /// Words offered by completion (Esc): HypeTalk vocabulary, snippet
    /// keywords, and this stack's part names.
    private var completionVocabulary: [String] {
        HypeTalkHighlighter.completionVocabulary + partNames.filter { !$0.contains(" ") }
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
                    showAI = true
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
            if scriptText.contains(HypeTalkPlaceholder.open) {
                Text("⇥ next placeholder")
                    .foregroundColor(.secondary)
                    .help("Tab selects the next placeholder; Shift-Tab the previous one. Type to replace it.")
            } else {
                Text("esc completes")
                    .foregroundColor(.secondary.opacity(0.8))
                    .help("Press Esc to complete the word at the cursor")
            }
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
            Label(flash, systemImage: flashSymbol)
                .foregroundColor(flashTint)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(flash)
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

    // MARK: - Library insertion

    /// Insert a library snippet where it belongs relative to the caret (or
    /// `location`, for drag and drop) as one undoable edit, then put the
    /// caret on its first placeholder.
    private func insertLibrarySnippet(_ snippet: HypeTalkSnippet, at location: NSRange? = nil) {
        let selection = location ?? editorController.selection
        let plan = HypeTalkSnippetInsertion.plan(
            snippet,
            in: editorController.textView == nil ? scriptText : editorController.text,
            selection: selection,
            defaultHandler: HypeTalkSnippetCatalog.defaultHandler(for: targetKind)
        )
        if !editorController.apply(plan, actionName: "Insert \(snippet.title)") {
            scriptText = (scriptText as NSString).replacingCharacters(in: plan.range, with: plan.replacement)
        }
        if let note = plan.note {
            flash(note, symbol: "info.circle.fill", tint: .accentColor)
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

    private func flash(_ message: String, symbol: String = "checkmark.circle.fill", tint: Color = .green) {
        flashTask?.cancel()
        flashSymbol = symbol
        flashTint = tint
        checkFlash = message
        flashTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: message.count > 40 ? 5_000_000_000 : 2_500_000_000)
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

    /// Insert an example from Script AI: whole handlers go at the top
    /// level, statements into the handler at the cursor (undoable).
    private func insertSnippet(_ code: String) {
        let firstWord = HypeTalkSyntaxChecker.codeWords(
            code.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        ).first?.lowercased()
        let isHandler = firstWord == "on" || firstWord == "function"
        let unindented = ScriptEditorText.reformat(code)
        let snippet = HypeTalkSnippet(
            id: "ai-example", title: "Example", category: "AI",
            kind: isHandler ? .handler : .statement, summary: "", code: unindented
        )
        insertLibrarySnippet(snippet)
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
