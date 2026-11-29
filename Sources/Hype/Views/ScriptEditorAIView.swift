import SwiftUI
import HypeCore

/// The Script Editor's AI pane.
///
/// Requests that change the script run through `ScriptAIVerificationLoop`:
/// every draft the model writes is checked with Hype's real HypeTalk parser,
/// problems are sent back to the model (with line numbers and source) until
/// the draft is clean, and only a verified script is applied to the editor —
/// as a single undoable edit. Questions get a normal answer; their example
/// code can be inserted at the cursor on request.
struct ScriptEditorAIView: View {
    @Binding var document: HypeDocumentWrapper
    @Binding var scriptText: String
    @Binding var selectedRange: NSRange
    let target: ScriptTarget?
    /// Applies a script to the editor. `verified == false` means the user
    /// chose "Use Anyway" on a draft that still has errors.
    var onApplyScript: (_ script: String, _ verified: Bool) -> Void = { _, _ in }
    /// Inserts a snippet at the editor's cursor (undoable).
    var onInsertSnippet: (_ snippet: String) -> Void = { _ in }
    /// A prompt queued by the editor (e.g. "Fix with AI" in the problem
    /// list). Consumed and cleared when sent.
    @Binding var queuedPrompt: String?

    @Environment(\.hypeTheme) private var hypeTheme
    @StateObject private var speechCapture = AISpeechCapture()
    @State private var prompt = ""
    @State private var promptContentHeight: CGFloat = 18
    @State private var messages: [ScriptAIMessage] = []
    @State private var isProcessing = false
    @State private var progressText = "Working…"
    @State private var activeRequestTask: Task<Void, Never>?
    @State private var historyIndex: Int = -1
    /// Live progress of the request in flight (streamed from the model).
    @State private var liveProgress: LiveProgress?
    @State private var requestStarted = Date()

    struct LiveProgress: Equatable {
        var draft: Int
        var reasoningCharacters: Int
        var content: String
    }
    @FocusState private var isPromptFocused: Bool

    struct ScriptAIMessage: Identifiable, Equatable {
        enum Kind: Equatable {
            case user
            case answer
            case status
            case verified
            case unverified
            case error
        }

        let id = UUID()
        let kind: Kind
        let content: String
        var script: String? = nil
        var details: [String] = []
        var snippets: [String] = []
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if messages.isEmpty {
                            emptyState
                        }
                        ForEach(messages) { message in
                            messageView(message)
                                .id(message.id)
                        }
                        if isProcessing {
                            liveProgressCard
                                .id("progress")
                        }
                    }
                    .padding(8)
                }
                .onChange(of: messages) { _, _ in
                    if let last = messages.last {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: liveProgress?.content.count) { _, _ in
                    proxy.scrollTo("progress", anchor: .bottom)
                }
            }

            inputBar
        }
        .background(hypeTheme.inspectorBackground.swiftUIColor)
        .environment(\.colorScheme, hypeTheme.chromeColorScheme)
        .onChange(of: queuedPrompt) { _, newValue in
            guard let newValue, !newValue.isEmpty else { return }
            queuedPrompt = nil
            guard !isProcessing else { return }
            prompt = newValue
            sendPrompt()
        }
    }

    // MARK: - Header / empty state

    private var header: some View {
        HStack {
            Image(systemName: "wand.and.sparkles")
            Text("Script AI")
                .font(.headline)
            Spacer()
            AIThinkingMenu(isDisabled: isProcessing)
            if !messages.isEmpty {
                Button {
                    messages.removeAll()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Clear Script AI chat")
                .disabled(isProcessing)
            }
        }
        .padding(8)
        .background(hypeTheme.toolbarBackground.swiftUIColor)
        .environment(\.colorScheme, hypeTheme.toolbarColorScheme)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Describe what this script should do, or ask a HypeTalk question.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Text("Scripts the AI writes are syntax-checked with Hype's interpreter and sent back for fixes automatically. Only error-free scripts are put in the editor (⌘Z undoes it).")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Live progress

    private var liveProgressCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(liveStatusText)
                    .font(.system(size: 11, weight: .medium))
                Spacer()
                TimelineView(.periodic(from: requestStarted, by: 1)) { context in
                    Text(Self.elapsed(since: requestStarted, now: context.date))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }
            if let live = liveProgress, !live.content.isEmpty {
                Text(Self.tail(of: live.content, lines: 10))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
                    .accessibilityLabel("Reply so far")
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.2)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scriptAI.progress")
    }

    private var liveStatusText: String {
        guard let live = liveProgress else { return progressText }
        let draft = live.draft > 1 ? "Draft \(live.draft): " : ""
        if live.content.isEmpty {
            if live.reasoningCharacters == 0 { return draft + "Reading the request…" }
            // ~4 characters per token.
            let tokens = live.reasoningCharacters / 4
            return draft + "Thinking… \(tokens.formatted()) tokens"
        }
        let lines = live.content.components(separatedBy: "\n").count
        return draft + "Writing… \(lines) line\(lines == 1 ? "" : "s")"
    }

    static func elapsed(since start: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        return seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m \(String(format: "%02d", seconds % 60))s"
    }

    static func tail(of text: String, lines count: Int) -> String {
        text.components(separatedBy: "\n").suffix(count).joined(separator: "\n")
    }

    // MARK: - Messages

    @ViewBuilder
    private func messageView(_ message: ScriptAIMessage) -> some View {
        switch message.kind {
        case .user:
            bubble(role: "You", text: message.content, background: hypeTheme.accent.swiftUIColor.opacity(0.15))

        case .answer:
            VStack(alignment: .leading, spacing: 4) {
                bubble(role: "Script AI", text: message.content, background: hypeTheme.inspectorBackground.swiftUIColor.opacity(0.8))
                if let snippet = message.snippets.first {
                    Button {
                        onInsertSnippet(snippet)
                    } label: {
                        Label("Insert Example at Cursor", systemImage: "text.insert")
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
                    .help("Insert the first code example into the script at the cursor")
                }
            }

        case .status:
            VStack(alignment: .leading, spacing: 3) {
                Label(message.content, systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                ForEach(Array(message.details.prefix(4).enumerated()), id: \.offset) { _, detail in
                    Text(detail)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.red)
                        .lineLimit(2)
                        .padding(.leading, 18)
                }
                if message.details.count > 4 {
                    Text("+\(message.details.count - 4) more")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .padding(.leading, 18)
                }
            }
            .accessibilityElement(children: .combine)

        case .verified:
            resultCard(
                icon: "checkmark.seal.fill",
                tint: .green,
                title: message.content,
                message: message,
                actions: {
                    copyButton(message.script)
                }
            )

        case .unverified:
            resultCard(
                icon: "exclamationmark.triangle.fill",
                tint: .orange,
                title: message.content,
                message: message,
                actions: {
                    if let script = message.script {
                        Button("Use Anyway") { onApplyScript(script, false) }
                            .help("Put this draft in the editor with its remaining errors highlighted")
                        copyButton(script)
                    }
                }
            )

        case .error:
            Label(message.content, systemImage: "xmark.octagon.fill")
                .font(.system(size: 11))
                .foregroundColor(.red)
                .textSelection(.enabled)
        }
    }

    private func bubble(role: String, text: String, background: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(role)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary)
            Text(text)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(background)
                .cornerRadius(8)
        }
    }

    private func resultCard<Actions: View>(
        icon: String,
        tint: Color,
        title: String,
        message: ScriptAIMessage,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(tint)
            ForEach(Array(message.details.enumerated()), id: \.offset) { _, detail in
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let script = message.script {
                DisclosureGroup("Show script (\(script.components(separatedBy: "\n").count) lines)") {
                    Text(script)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
                .font(.system(size: 11))
            }
            HStack(spacing: 8) {
                actions()
            }
            .font(.system(size: 11))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(0.35)))
        .cornerRadius(8)
    }

    private func copyButton(_ script: String?) -> some View {
        Button("Copy") {
            guard let script else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(script, forType: .string)
        }
        .help("Copy the script to the clipboard")
    }

    // MARK: - Input

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ZStack(alignment: .topLeading) {
                if prompt.isEmpty {
                    Text("Ask Script AI to write or fix HypeTalk…")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                        .padding(8)
                        .allowsHitTesting(false)
                }

                AIChatInputView(
                    text: $prompt,
                    contentHeight: $promptContentHeight,
                    isEnabled: !isProcessing,
                    onSubmit: { sendPrompt() },
                    onHistoryUp: { recallHistory(direction: .up) },
                    onHistoryDown: { recallHistory(direction: .down) }
                )
                .padding(8)
                .focused($isPromptFocused)
            }
            .frame(height: min(max(promptContentHeight + 16, 32), 320))
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.3))
            )

            HStack(spacing: 4) {
                if isProcessing {
                    Button("Stop") { haltCurrentTask() }
                        .foregroundColor(.red)
                        .help("Stop the current model request")
                } else {
                    Button("Submit") { sendPrompt() }
                        .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Submit to Script AI (Return)")
                }

                Button {
                    speechCapture.toggle()
                } label: {
                    Image(systemName: speechCapture.isTranscribing ? "waveform.circle" : (speechCapture.isListening ? "mic.fill" : "mic"))
                        .foregroundColor(speechCapture.isListening ? .red : .primary)
                }
                .buttonStyle(.borderless)
                .help(speechCapture.isTranscribing ? "Transcribing..." : "Voice prompt")
            }
            .padding(.bottom, 6)
        }
        .padding(8)
        .onAppear {
            isPromptFocused = true
        }
        .onChange(of: speechCapture.transcript) { _, newValue in
            if speechCapture.isListening {
                prompt = newValue
            }
        }
        .onReceive(speechCapture.transcriptDidFinalize) { finalText in
            let cleaned = finalText
                .lowercased()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let cancelPhrases = ["cancel operation", "cancel the operation", "stop", "halt"]
            if isProcessing && cancelPhrases.contains(where: { cleaned.contains($0) }) {
                haltCurrentTask()
                prompt = ""
                return
            }
            guard !cleaned.isEmpty else { return }
            prompt = finalText
            sendPrompt()
        }
        .onDisappear {
            speechCapture.stop()
            haltCurrentTask(appendStoppedMessage: false)
        }
    }

    // MARK: - Request pipeline

    private func sendPrompt() {
        let request = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty, !isProcessing else { return }

        document.document.aiPromptHistory = AIChatPromptHistory.appending(
            request,
            to: document.document.aiPromptHistory
        )
        historyIndex = -1

        messages.append(ScriptAIMessage(kind: .user, content: request))
        prompt = ""
        isProcessing = true
        progressText = "Writing…"
        requestStarted = Date()
        liveProgress = LiveProgress(draft: 1, reasoningCharacters: 0, content: "")

        let currentScript = scriptText
        let conversation = [
            OllamaMessage(role: "system", content: ScriptEditorAIPrompts.systemPrompt),
            OllamaMessage(role: "user", content: userPrompt(for: request)),
        ]
        let loop = ScriptAIVerificationLoop(maxAttempts: ScriptEditorAIPrompts.maxVerificationAttempts)

        activeRequestTask = Task {
            do {
                let client = try HypeAIConfiguration.makeClient()
                let outcome = try await loop.run(
                    conversation: conversation,
                    request: request,
                    currentScript: currentScript,
                    respond: { messages in
                        // Each assistant turn in the conversation is one finished draft.
                        let draft = messages.filter { $0.role == "assistant" }.count + 1
                        await MainActor.run {
                            liveProgress = LiveProgress(draft: draft, reasoningCharacters: 0, content: "")
                        }
                        return try await ScriptEditorAIPrompts.respond(client: client, messages: messages) { update in
                            await MainActor.run {
                                liveProgress = LiveProgress(
                                    draft: draft,
                                    reasoningCharacters: update.reasoningCharacters,
                                    content: update.content
                                )
                            }
                        }
                    },
                    progress: { event in
                        await MainActor.run { record(event) }
                    }
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    handle(outcome)
                    finishProcessing()
                }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else {
                    await MainActor.run { finishProcessing() }
                    return
                }
                await MainActor.run {
                    messages.append(ScriptAIMessage(kind: .error, content: "Error: \(error.localizedDescription)"))
                    finishProcessing()
                }
            }
        }
    }

    private func record(_ event: ScriptAIVerificationEvent) {
        switch event {
        case .requestingFix(let attempt, let maxAttempts, let problems):
            let count = problems.count
            messages.append(ScriptAIMessage(
                kind: .status,
                content: "Draft \(attempt) has \(count) problem\(count == 1 ? "" : "s") — asking the AI to fix \(count == 1 ? "it" : "them") (draft \(attempt + 1) of \(maxAttempts))…",
                details: problems
            ))
            progressText = "Fixing draft \(attempt)…"
        }
    }

    private func handle(_ outcome: ScriptAIVerificationOutcome) {
        switch outcome {
        case .answer(let reply):
            messages.append(ScriptAIMessage(
                kind: .answer,
                content: reply.text.isEmpty ? "(The model returned an empty reply.)" : reply.text,
                snippets: reply.codeBlocks
            ))

        case .verified(let result):
            onApplyScript(result.script, true)
            var details: [String] = []
            details.append(result.attempts == 1
                ? "Passed the HypeTalk syntax check on the first draft."
                : "Passed the HypeTalk syntax check after \(result.attempts) drafts.")
            if !result.preservedHandlers.isEmpty {
                details.append("Kept existing handler\(result.preservedHandlers.count == 1 ? "" : "s") the reply left out: \(result.preservedHandlers.joined(separator: ", ")).")
            }
            if !result.explanation.isEmpty {
                details.append(result.explanation)
            }
            messages.append(ScriptAIMessage(
                kind: .verified,
                content: "Verified script applied to the editor",
                script: result.script,
                details: details
            ))

        case .unverified(let result):
            var details = ["The editor was left unchanged. Remaining problems:"]
            details += result.lastCheck.diagnostics.map(\.formatted)
            details += result.lastCheck.generalIssues
            messages.append(ScriptAIMessage(
                kind: .unverified,
                content: "No error-free script after \(result.attempts) drafts",
                script: result.script,
                details: details
            ))
        }
    }

    private func haltCurrentTask(appendStoppedMessage: Bool = true) {
        guard isProcessing || activeRequestTask != nil else { return }
        activeRequestTask?.cancel()
        activeRequestTask = nil
        isProcessing = false
        liveProgress = nil
        isPromptFocused = true
        speechCapture.stop()
        if appendStoppedMessage {
            messages.append(ScriptAIMessage(kind: .status, content: "Stopped. The editor was not changed."))
        }
    }

    private func finishProcessing() {
        isProcessing = false
        liveProgress = nil
        activeRequestTask = nil
        isPromptFocused = true
    }

    private func recallHistory(direction: AIChatPromptHistoryDirection) {
        if let recalled = AIChatPromptHistory.recall(
            direction: direction,
            from: document.document.aiPromptHistory,
            index: &historyIndex
        ) {
            prompt = recalled
        }
    }

    private func userPrompt(for request: String) -> String {
        ScriptEditorAIPrompts.userPrompt(
            request: request,
            targetDescription: targetDescription,
            selectedText: selectedText,
            scriptText: scriptText
        )
    }

    private var selectedText: String {
        let ns = scriptText as NSString
        guard selectedRange.location >= 0,
              selectedRange.location <= ns.length,
              selectedRange.location + selectedRange.length <= ns.length,
              selectedRange.length > 0 else {
            return ""
        }
        return ns.substring(with: selectedRange)
    }

    private var targetDescription: String {
        guard let target else { return "Unknown target" }
        switch target {
        case .part(let id):
            if let part = document.document.parts.first(where: { $0.id == id }) {
                return "\(part.partType.rawValue) \"\(part.name)\""
            }
            return "Part \(id.uuidString)"
        case .card(let id):
            let name = document.document.cards.first(where: { $0.id == id })?.name ?? id.uuidString
            return "Card \"\(name)\""
        case .background(let id):
            let name = document.document.backgrounds.first(where: { $0.id == id })?.name ?? id.uuidString
            return "Background \"\(name)\""
        case .scene(let partId, let sceneId):
            let partName = document.document.parts.first(where: { $0.id == partId })?.name ?? partId.uuidString
            return "Sprite scene \(sceneId.uuidString) in sprite area \"\(partName)\""
        case .node(let partId, let nodeId):
            let partName = document.document.parts.first(where: { $0.id == partId })?.name ?? partId.uuidString
            return "Sprite node \(nodeId.uuidString) in sprite area \"\(partName)\""
        case .stack:
            return "Stack \"\(document.document.stack.name)\""
        case .hype:
            return "Hype application script"
        }
    }
}

enum ScriptEditorAIPrompts {
    /// Drafts the verification loop may request before giving up.
    static let maxVerificationAttempts = 5

    static var systemPrompt: String {
        """
        You are Hype's Script Editor AI. Help write and revise HypeTalk only.
        HypeTalk is not JavaScript, Swift, Python, or Lua.

        WHEN THE USER ASKS YOU TO WRITE, CHANGE, FIX, OR ADD CODE:
        - Reply with the COMPLETE updated script for this object — every handler, including the ones you did not change — inside ONE fenced block that opens with ```\(ScriptAIReplyParser.scriptFenceTag) and closes with ```.
        - Keep any explanation to a few sentences outside that block. Never put line numbers in the script.
        - Every handler starts with `on <name>` (or `function <name>`) and ends with `end <name>`. Close every multi-line `if … then` with `end if` and every `repeat` with `end repeat`.
        - Hype checks your script with its real HypeTalk parser before using it. If it has errors you will be sent each error with its line number; fix all of them and reply again with the complete script in the same kind of block.

        WHEN THE USER ASKS A QUESTION:
        - Answer concisely. Use ordinary ```hypetalk fences for short examples — never ```\(ScriptAIReplyParser.scriptFenceTag), which replaces the user's script.

        \(HypeTalkGuide.llmContext)
        """
    }

    static func userPrompt(
        request: String,
        targetDescription: String,
        selectedText: String,
        scriptText: String
    ) -> String {
        """
        TARGET:
        \(targetDescription)

        SELECTED TEXT:
        \(selectedText.isEmpty ? "(none)" : selectedText)

        CURRENT SCRIPT:
        \(scriptText.isEmpty ? "(empty)" : scriptText)

        USER REQUEST:
        \(request)
        """
    }

    /// Send the conversation to the configured model. Uses multi-turn chat
    /// so fix requests keep the earlier drafts in context. OpenAI-compatible
    /// providers (Ollama included) stream, reporting live progress; if
    /// streaming fails the request is retried once without it, and a
    /// provider whose chat endpoint fails falls back to a single flattened
    /// prompt. An empty reply is returned as is — re-asking would double the
    /// wait for nothing.
    static func respond(
        client: any HypeAIClient,
        messages: [OllamaMessage],
        progress: @escaping @Sendable (OpenAIChatCompletionsClient.CompletionProgress) async -> Void = { _ in }
    ) async throws -> String {
        if let streaming = client as? OpenAIChatCompletionsClient {
            do {
                return try await streaming.streamCompletion(messages: messages, progress: progress)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if Task.isCancelled { throw CancellationError() }
                if Self.isTimeout(error) { throw error }
            }
        }
        do {
            let response = try await client.chat(messages: messages, tools: [], format: nil)
            return response.message.content ?? ""
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            if Self.isTimeout(error) { throw error }
        }
        let system = messages.first(where: { $0.role == "system" })?.content
        return try await client.generate(
            prompt: flattenedPrompt(messages),
            model: nil,
            system: system
        )
    }

    static func isTimeout(_ error: Error) -> Bool {
        (error as? URLError)?.code == .timedOut
    }

    static func flattenedPrompt(_ messages: [OllamaMessage]) -> String {
        let turns = messages.filter { $0.role != "system" }
        if turns.count == 1 { return turns[0].content ?? "" }
        return turns.map { message in
            let label = message.role == "assistant" ? "YOUR PREVIOUS REPLY" : "USER"
            return "\(label):\n\(message.content ?? "")"
        }.joined(separator: "\n\n")
    }
}
