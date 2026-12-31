import HypeCore
import SwiftUI

extension HypeTargetPlatform {
    var deviceLabel: String {
        switch self {
        case .macOS: "Mac"
        case .iPhone: "iPhone"
        case .iPad: "iPad"
        case .tvOS: "Apple TV"
        }
    }

    var deviceSymbol: String {
        switch self {
        case .macOS: "desktopcomputer"
        case .iPhone: "iphone"
        case .iPad: "ipad"
        case .tvOS: "appletv"
        }
    }
}

extension TargetLayoutPolicy {
    var title: String {
        switch self {
        case .fixed: "Fixed"
        case .scaleToFit: "Fit"
        case .stretchToFill: "Stretch"
        case .adaptive: "Adaptive"
        }
    }

    var explanation: String {
        switch self {
        case .fixed: "Keep positions and sizes. Parts outside the safe area are clipped."
        case .scaleToFit: "Scale everything evenly. Extra space stays blank and buttons can get smaller."
        case .stretchToFill: "Fill the safe area. Shapes can become wider or taller."
        case .adaptive: "Keep control sizes where possible and move them with the edges. Check for overlaps on smaller screens."
        }
    }
}

struct StackTargetSelectionSheet: View {
    @Binding var document: HypeDocumentWrapper
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StackDesignDraft
    let cancelNew: () -> Void

    init(document: Binding<HypeDocumentWrapper>, cancelNew: @escaping () -> Void = {}) {
        _document = document
        _draft = State(initialValue: StackDesignDraft(stack: document.wrappedValue.document.stack))
        self.cancelNew = cancelNew
    }

    private var device: HypeDeviceProfile { draft.profile }
    private var macOnly: Bool { draft.platforms == [.macOS] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(draft.isNew ? "New Stack" : "Stack Settings").font(.title.bold())
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Design for").font(.headline)
                    HStack(spacing: 6) {
                        ForEach(HypeTargetPlatform.allCases) { platform in
                            choice(platform.deviceLabel, symbol: platform.deviceSymbol,
                                   selected: !draft.custom && platform == device.platform) {
                                guard draft.custom || platform != device.platform else { return }
                                let defaults: [HypeTargetPlatform: String] = [.iPhone: "iphone-18-pro-portrait", .iPad: "ipad-pro-11-m5-portrait"]
                                let profile = defaults[platform].flatMap { HypeDeviceProfileCatalog.profile(id: $0) }
                                draft.select(profile ?? HypeDeviceProfileCatalog.defaultProfile(for: platform))
                            }
                        }
                        choice("Custom", symbol: "ruler", selected: draft.custom) {
                            draft.select(HypeDeviceProfileCatalog.defaultProfile(for: .macOS), custom: true)
                        }
                    }
                    sizeControls
                    if !draft.isNew {
                        Picker("Canvas", selection: $draft.resize) {
                            ForEach(StackDesignDraft.Resize.allCases, id: \.self) { action in
                                Text(action.rawValue).tag(action)
                            }
                        }
                        Text(resizeDetail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Divider()
                    Text("Also support").font(.headline)
                    HStack(spacing: 15) {
                        ForEach(HypeTargetPlatform.allCases.filter { $0 != device.platform }) { platform in
                            Toggle(platform.deviceLabel, isOn: Binding(
                                get: { draft.additional.contains(platform) },
                                set: { enabled in
                                    if enabled { draft.additional.insert(platform) }
                                    else { draft.additional.remove(platform) }
                                }
                            ))
                        }
                    }
                    Divider()
                    Text("Layout on other screen sizes").font(.headline)
                    HStack(spacing: 7) {
                        ForEach(TargetLayoutPolicy.allCases, id: \.self) { policy in
                            choice(policy.title, symbol: symbol(for: policy), selected: policy == draft.effectivePolicy) {
                                draft.choosePolicy(policy)
                            }
                            .disabled(macOnly && policy != .fixed)
                            .help(policy.explanation)
                        }
                    }
                    Text(macOnly ? "Mac uses a fixed canvas. Add another device to choose a responsive layout." : draft.effectivePolicy.explanation)
                        .foregroundStyle(.secondary).frame(height: 40, alignment: .topLeading)
                }
                .frame(width: 423)
                preview
            }
            Divider()
            HStack {
                if !draft.isValid {
                    Label("Enter dimensions from 64 to 8,192 points.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                } else {
                    Text("Canvas  \(canvasWidth) × \(canvasHeight) pt").monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", action: cancel)
                .keyboardShortcut(.cancelAction)
                Button(draft.isNew ? "Create Stack" : "Apply") {
                    var copy = document
                    copy.document = draft.applying(to: copy.document)
                    document = copy
                    dismiss()
                }
                .disabled(!draft.isValid)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 715)
        .interactiveDismissDisabled()
        .onExitCommand(perform: cancel)
    }

    private func cancel() {
        if draft.isNew { cancelNew() }
        dismiss()
    }

    private var canvasWidth: Int { draft.resize == .keep ? draft.originalWidth : draft.width }
    private var canvasHeight: Int { draft.resize == .keep ? draft.originalHeight : draft.height }

    private var resizeDetail: String {
        switch draft.resize {
        case .keep: return "Keep the current \(draft.originalWidth) × \(draft.originalHeight) canvas and all part positions."
        case .canvas: return "Change canvas size only. Parts and paint outside the edges will be clipped."
        case .fit: return "Fit all cards’ parts and text proportionally. Canvas pins and paint stay unchanged."
        }
    }

    @ViewBuilder private var sizeControls: some View {
        if draft.custom {
            HStack {
                TextField("Width", text: $draft.widthText)
                Text("×")
                TextField("Height", text: $draft.heightText)
                Text("pt")
            }
            .disabled(draft.resize == .keep)
        } else if let rotated = device.rotated {
            HStack {
                Picker("", selection: Binding(
                    get: { device.id },
                    set: { id in
                        if let next = HypeDeviceProfileCatalog.profile(id: id) { draft.select(next) }
                    }
                )) {
                    ForEach(HypeDeviceProfileCatalog.profiles(for: [device.platform]).filter { $0.orientation == device.orientation }) {
                        Text($0.deviceName).tag($0.id)
                    }
                }
                .labelsHidden().accessibilityLabel("Device")
                Picker("", selection: Binding(
                    get: { device.orientation },
                    set: { if $0 != device.orientation { draft.select(rotated) } }
                )) {
                    Text("Portrait").tag(HypeTargetOrientation.portrait)
                    Text("Landscape").tag(HypeTargetOrientation.landscape)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 177).accessibilityLabel("Orientation")
            }
        } else {
            Text(device.platform == .tvOS ? "1080p  ·  1920 × 1080 pt" : "Standard card  ·  800 × 600 pt")
                .foregroundStyle(.secondary).frame(height: 22)
        }
    }

    private func symbol(for policy: TargetLayoutPolicy) -> String {
        switch policy {
        case .fixed: "pin"
        case .scaleToFit: "arrow.down.right.and.arrow.up.left"
        case .stretchToFill: "arrow.up.left.and.arrow.down.right"
        case .adaptive: "rectangle.3.group"
        }
    }

    private func choice(_ name: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 19)).frame(height: 24)
                Text(name).font(.system(size: 12, weight: .medium))
            }
            .frame(maxWidth: .infinity).frame(height: 61)
            .background(selected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? Color.accentColor : .secondary.opacity(0.22), lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var preview: some View {
        let profile = previewProfile
        let factor = min(181 / CGFloat(profile.width), 246 / CGFloat(profile.height))
        let isSample = document.document.parts.isEmpty && document.document.paintLayers.isEmpty
        let card = isSample ? example : draft.applying(to: document.document)
        return VStack(spacing: 12) {
            Text(isSample ? "Example layout" : "First card").font(.headline)
            ZStack {
                if let id = card.sortedCards.first?.id {
                    TargetPreviewCanvasView(document: card, cardId: id, profile: profile)
                        .accessibilityHidden(true)
                        .overlay(alignment: .topLeading) {
                            Rectangle().strokeBorder(Color.blue, style: StrokeStyle(lineWidth: 1 / factor, dash: [4 / factor, 3 / factor]))
                                .frame(width: CGFloat(profile.usableWidth), height: CGFloat(profile.usableHeight))
                                .offset(x: profile.safeArea.left, y: profile.safeArea.top)
                        }
                        .scaleEffect(factor)
                        .frame(width: CGFloat(profile.width) * factor, height: CGFloat(profile.height) * factor)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.45)))
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                }
            }.frame(height: 246)
            Text("\(profile.width) × \(profile.height) pt").monospacedDigit()
            Label("Safe area  \(profile.usableWidth) × \(profile.usableHeight)", systemImage: "rectangle.dashed")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 224).padding(.vertical, 18)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
    }

    private var previewProfile: HypeDeviceProfile {
        guard device.platform == .macOS, draft.isValid else { return device }
        var result = device
        result.width = max(1, canvasWidth)
        result.height = max(1, canvasHeight)
        return result
    }

    private var example: HypeDocument {
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = draft.effectivePolicy
        let id = doc.cards[0].id
        for (x, y, w, h, color) in [(32, 36, 170, 85, "#1466CF"), (32, 160, 736, 258, "#BFD9FD"), (32, 452, 290, 40, "#6C869E")] {
            var shape = Part(partType: .shape, cardId: id, left: Double(x), top: Double(y), width: Double(w), height: Double(h))
            shape.fillColor = color
            shape.strokeWidth = 0
            doc.addPart(shape)
        }
        var button = Part(partType: .button, cardId: id, name: "Next", left: 588, top: 498, width: 180, height: 68)
        button.textSize = 31
        doc.addPart(button)
        return doc
    }
}
