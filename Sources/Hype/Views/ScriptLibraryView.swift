import SwiftUI
import AppKit
import HypeCore

/// The Script Editor's snippet library (replaces the old flat "Commands"
/// list). Modeled on Xcode's library and VS Code's snippet picker:
///
/// - a search field that filters the whole catalog as you type (⇧⌘L),
/// - "Suggested" snippets for the kind of object being scripted,
/// - collapsible categories with icons and one-line descriptions,
/// - a preview of the selected snippet with syntax colors, placeholder
///   tokens, and a note on where it will go,
/// - insert with double-click, Return, the Insert button, or drag it into
///   the script at the exact spot.
///
/// Insertion is planned by `HypeTalkSnippetInsertion`, so handlers never
/// land inside other handlers, statements are indented to their block, and
/// the caret ends on the first placeholder.
struct ScriptLibraryView: View {
    let targetKind: HypeTalkSnippetCatalog.TargetKind
    /// Insert a snippet at the editor's caret.
    var onInsert: (HypeTalkSnippet) -> Void
    /// Incremented by the editor to focus the search field (⇧⌘L).
    var focusRequest: Int = 0

    @Environment(\.hypeTheme) private var hypeTheme
    @State private var query = ""
    @State private var selection: String?
    @AppStorage("scriptLibrary.expandedCategories") private var expandedRaw = ""
    @FocusState private var searchFocused: Bool

    private var expanded: Set<String> {
        Set(expandedRaw.split(separator: "|").map(String.init))
    }

    private func isExpanded(_ category: String) -> Binding<Bool> {
        Binding(
            get: { !query.isEmpty || expanded.contains(category) },
            set: { open in
                var set = expanded
                if open { set.insert(category) } else { set.remove(category) }
                expandedRaw = set.sorted().joined(separator: "|")
            }
        )
    }

    private var suggested: [HypeTalkSnippet] {
        HypeTalkSnippetCatalog.suggestedIDs(for: targetKind).compactMap(HypeTalkSnippetCatalog.snippet(id:))
    }

    private var results: [HypeTalkSnippet] {
        HypeTalkSnippetCatalog.search(query)
    }

    private var selectedSnippet: HypeTalkSnippet? {
        selection.flatMap(HypeTalkSnippetCatalog.snippet(id:))
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider().opacity(0.5)
            list
            if let snippet = selectedSnippet {
                Divider().opacity(0.5)
                ScriptSnippetPreview(snippet: snippet, onInsert: { onInsert(snippet) })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.15), value: selection)
        .background(hypeTheme.inspectorBackground.swiftUIColor)
        .onChange(of: focusRequest) { _, _ in searchFocused = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Snippet Library")
        .accessibilityIdentifier(HypeAccessibilityID.scriptEditorCommands)
    }

    // MARK: Search

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 11))
            TextField("Search snippets", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($searchFocused)
                .onSubmit { insertSelectedOrFirst() }
                .onKeyPress(.downArrow) { moveSelection(1); return .handled }
                .onKeyPress(.upArrow) { moveSelection(-1); return .handled }
                .onKeyPress(.escape) {
                    if query.isEmpty { return .ignored }
                    query = ""
                    return .handled
                }
                .accessibilityIdentifier("scriptLibrary.search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.primary.opacity(0.06))
        )
        .padding(8)
        .help("Search snippets (⇧⌘L). ↑↓ to choose, Return to insert.")
    }

    /// Snippets in the order the list shows them (for arrow keys).
    private var visibleOrder: [HypeTalkSnippet] {
        if !query.isEmpty { return results }
        var order = suggested
        for category in HypeTalkSnippetCatalog.categories where expanded.contains(category) {
            order += HypeTalkSnippetCatalog.snippets(in: category)
        }
        return order
    }

    private func moveSelection(_ delta: Int) {
        let order = visibleOrder
        guard !order.isEmpty else { return }
        if let current = selection, let index = order.firstIndex(where: { $0.id == current }) {
            selection = order[max(0, min(order.count - 1, index + delta))].id
        } else {
            selection = (delta > 0 ? order.first : order.last)?.id
        }
    }

    private func insertSelectedOrFirst() {
        if let snippet = selectedSnippet ?? (query.isEmpty ? nil : results.first) {
            onInsert(snippet)
        }
    }

    // MARK: List

    private var list: some View {
        List(selection: $selection) {
            if query.isEmpty {
                Section {
                    ForEach(suggested) { row($0) }
                } header: {
                    Text("Suggested").libraryHeader()
                }
                ForEach(HypeTalkSnippetCatalog.categories, id: \.self) { category in
                    Section(isExpanded: isExpanded(category)) {
                        ForEach(HypeTalkSnippetCatalog.snippets(in: category)) { row($0) }
                    } header: {
                        Label {
                            Text(category)
                        } icon: {
                            Image(systemName: Self.icon(for: category))
                                .foregroundColor(.accentColor)
                        }
                        .libraryHeader()
                    }
                }
            } else if results.isEmpty {
                Text("No snippets match “\(query)”.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            } else {
                Section {
                    ForEach(results) { row($0) }
                } header: {
                    Text("\(results.count) match\(results.count == 1 ? "" : "es")").libraryHeader()
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first, let snippet = HypeTalkSnippetCatalog.snippet(id: id) {
                Button("Insert “\(snippet.title)”") { onInsert(snippet) }
                Button("Copy Code") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(HypeTalkPlaceholder.filled(snippet.code) { $0 }, forType: .string)
                }
            }
        } primaryAction: { ids in
            // Double-click or Return.
            if let id = ids.first, let snippet = HypeTalkSnippetCatalog.snippet(id: id) {
                onInsert(snippet)
            }
        }
    }

    private func row(_ snippet: HypeTalkSnippet) -> some View {
        ScriptSnippetRow(snippet: snippet)
            .tag(snippet.id)
            .onDrag {
                let provider = NSItemProvider(object: HypeTalkPlaceholder.filled(snippet.code) { $0 } as NSString)
                provider.registerDataRepresentation(
                    forTypeIdentifier: HypeTalkCodeTextView.snippetPasteboardType.rawValue,
                    visibility: .ownProcess
                ) { completion in
                    completion(snippet.id.data(using: .utf8), nil)
                    return nil
                }
                return provider
            }
            .accessibilityIdentifier(HypeAccessibilityID.scriptTemplate(snippet.title))
    }

    static func icon(for category: String) -> String {
        switch category {
        case "Events": return "bolt.fill"
        case "Control": return "arrow.triangle.branch"
        case "Variables": return "shippingbox"
        case "Text": return "textformat"
        case "Math": return "function"
        case "Navigation": return "rectangle.stack"
        case "Objects": return "square.on.circle"
        case "Dialogs": return "text.bubble"
        case "Commands": return "terminal"
        case "Drawing": return "scribble.variable"
        case "Sound & Speech": return "speaker.wave.2"
        case "Sprites": return "gamecontroller"
        case "Networking": return "network"
        case "AI": return "sparkles"
        case "Operators": return "plus.forwardslash.minus"
        default: return "square.grid.2x2"
        }
    }
}

private extension View {
    func libraryHeader() -> some View {
        self.font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
    }
}

// MARK: - Row

/// Snippet kind badge colors and symbols, shared by rows and the preview.
extension HypeTalkSnippet.Kind {
    var symbol: String {
        switch self {
        case .handler: return "curlybraces"
        case .statement: return "text.alignleft"
        case .expression: return "function"
        }
    }

    var tint: Color {
        switch self {
        case .handler: return .purple
        case .statement: return .blue
        case .expression: return .teal
        }
    }

    var label: String {
        switch self {
        case .handler: return "Handler"
        case .statement: return "Statement"
        case .expression: return "Expression"
        }
    }

    var placementHint: String {
        switch self {
        case .handler: return "Added as its own handler, after the one the cursor is in."
        case .statement: return "Inserted on its own line inside the handler at the cursor, indented to fit."
        case .expression: return "Inserted at the cursor, replacing any selection."
        }
    }
}

struct ScriptSnippetRow: View {
    let snippet: HypeTalkSnippet

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: snippet.kind.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(snippet.kind.tint)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(snippet.kind.tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 1) {
                Text(snippet.title)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(1)
                Text(snippet.summary)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.vertical, 2)
        .help(snippet.summary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(snippet.title). \(snippet.kind.label). \(snippet.summary)")
    }
}

// MARK: - Preview

struct ScriptSnippetPreview: View {
    let snippet: HypeTalkSnippet
    var onInsert: () -> Void

    @Environment(\.hypeTheme) private var hypeTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(snippet.title)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                Text(snippet.kind.label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(snippet.kind.tint)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(snippet.kind.tint.opacity(0.14)))
                Spacer(minLength: 0)
            }
            Text(snippet.summary)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(Self.highlighted(snippet.code, theme: hypeTheme.scriptTheme))
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(9)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(hypeTheme.scriptTheme.background.swiftUIColor)
                )
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.1)))
            Text(snippet.canWrapSelection
                 ? snippet.kind.placementHint + " Select lines first to wrap them."
                 : snippet.kind.placementHint)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Double-click or drag into the script")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Insert", action: onInsert)
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("scriptLibrary.insert")
            }
        }
        .padding(10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scriptLibrary.preview")
    }

    /// Snippet code colored like the editor, with placeholders shown as
    /// tinted tokens (delimiters hidden).
    static func highlighted(_ code: String, theme: HypeScriptTheme) -> AttributedString {
        let display = HypeTalkPlaceholder.filled(code) { "\u{2039}\($0)\u{203A}" }
        let ns = display as NSString
        var colors = [Color?](repeating: nil, count: ns.length)
        for token in HypeTalkHighlighter().highlight(display) {
            let range = NSRange(token.range, in: display)
            let color: Color?
            switch token.category {
            case .keyword: color = theme.keyword.swiftUIColor
            case .command: color = theme.command.swiftUIColor
            case .objectType: color = theme.property.swiftUIColor
            case .constant, .numberLiteral: color = theme.numberLiteral.swiftUIColor
            case .stringLiteral: color = theme.stringLiteral.swiftUIColor
            case .comment: color = theme.comment.swiftUIColor
            case .operator_: color = theme.operatorSymbol.swiftUIColor
            case .plain: color = nil
            }
            for i in range.location..<min(NSMaxRange(range), ns.length) { colors[i] = color }
        }
        var result = AttributedString()
        var index = 0
        let base = theme.foreground.swiftUIColor
        // Walk runs of equal color; placeholders get a tinted background.
        let placeholderRanges = Self.placeholderRanges(in: display)
        while index < ns.length {
            let inPlaceholder = placeholderRanges.first { NSLocationInRange(index, $0) }
            var end = index + 1
            if let placeholder = inPlaceholder {
                end = NSMaxRange(placeholder)
            } else {
                while end < ns.length, colors[end] == colors[index],
                      !placeholderRanges.contains(where: { NSLocationInRange(end, $0) }) { end += 1 }
            }
            var run = AttributedString(ns.substring(with: NSRange(location: index, length: end - index)))
            if inPlaceholder != nil {
                run.foregroundColor = base
                run.backgroundColor = Color.accentColor.opacity(0.22)
            } else {
                run.foregroundColor = colors[index] ?? base
            }
            result += run
            index = end
        }
        return result
    }

    private static func placeholderRanges(in display: String) -> [NSRange] {
        let ns = display as NSString
        var ranges: [NSRange] = []
        var start = 0
        while start < ns.length {
            let open = ns.range(of: "\u{2039}", range: NSRange(location: start, length: ns.length - start))
            guard open.location != NSNotFound else { break }
            let close = ns.range(of: "\u{203A}", range: NSRange(location: open.location, length: ns.length - open.location))
            guard close.location != NSNotFound else { break }
            ranges.append(NSRange(location: open.location, length: NSMaxRange(close) - open.location))
            start = NSMaxRange(close)
        }
        return ranges
    }
}
