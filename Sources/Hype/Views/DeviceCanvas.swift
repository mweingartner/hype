import HypeCore
import SwiftUI

/// Magnify the AppKit document view, so mouse conversion, drag handles,
/// native fields and accessibility frames stay in authored coordinates.
private final class CenteredClipView: NSClipView {
    override var isFlipped: Bool { true }

    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let frame = documentView?.frame else { return rect }
        if rect.width > frame.width { rect.origin.x = (frame.width - rect.width) / 2 }
        if rect.height > frame.height { rect.origin.y = (frame.height - rect.height) / 2 }
        return rect
    }
}

struct DeviceCanvas<Content: View>: NSViewRepresentable {
    let size: CGSize
    let zoom: CGFloat
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.contentView = CenteredClipView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.minMagnification = 0.001
        scroll.maxMagnification = 4
        scroll.allowsMagnification = false
        let host = NSHostingView(rootView: content())
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        scroll.documentView = host
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let host = scroll.documentView as? NSHostingView<Content> else { return }
        host.rootView = content()
        let resized = host.frame.size != size
        if resized { host.setFrameSize(size) }
        if resized || abs(scroll.magnification - zoom) > 0.00001 {
            scroll.setMagnification(zoom, centeredAt: NSPoint(x: size.width / 2, y: size.height / 2))
            if resized {
                // Start at the leading edge only on scrollable axes. A raw
                // zero origin pins a fitted card to the corner on rotation.
                let clip = scroll.contentView
                let start = NSRect(origin: .zero, size: clip.bounds.size)
                clip.scroll(to: clip.constrainBoundsRect(start).origin)
            }
        }
    }
}

struct DevicePreviewMenu: View {
    let targets: StackDeploymentTargets
    let selected: HypeDeviceProfile?
    var select: (HypeDeviceProfile?) -> Void

    var body: some View {
        Button("Edit Canvas") { select(nil) }
        Divider()
        ForEach(targets.selectedPlatforms) { platform in
            let profiles = HypeDeviceProfileCatalog.profiles(for: [platform])
            if profiles.count == 1, let only = profiles.first {
                Button(platform.deviceLabel) { select(only) }
            } else {
                Menu(platform.deviceLabel) {
                    ForEach(profiles.filter { $0.orientation == .portrait }) { device in
                        Button(device.deviceName) {
                            let current = selected ?? targets.primaryProfile
                            let wide = current.inputModel == .touch && current.orientation == .landscape
                            select(wide ? device.rotated ?? device : device)
                        }
                    }
                }
            }
        }
    }
}

struct LayoutIssueButton: View {
    let document: HypeDocument
    let profiles: [HypeDeviceProfile]
    var currentCard: UUID?
    @State private var showing = false

    static func messages(_ document: HypeDocument, profiles: [HypeDeviceProfile], card: UUID? = nil) -> [String] {
        var messages: [String] = []
        for current in document.sortedCards where card == nil || current.id == card {
            for profile in profiles {
                let issues = HIGLayoutCatalog.issues(document: document, cardId: current.id, profile: profile)
                for issue in issues {
                    let part = issue.partName.isEmpty ? issue.partType.rawValue : issue.partName
                    messages.append("\(current.name) · \(profile.displayName) · \(part)\n\(issue.message)")
                }
            }
        }
        return messages
    }

    var body: some View {
        let messages = Self.messages(document, profiles: profiles, card: currentCard)
        if !messages.isEmpty {
            Button {
                showing = true
            } label: {
                Label("\(messages.count)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            .help("Review layout issues")
            .accessibilityLabel("Review \(messages.count) layout issues")
            .popover(isPresented: $showing) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Layout issues").font(.headline)
                    Text(document.stack.deploymentTargets.layoutPolicy == .adaptive
                         ? "Review the affected parts in Edit. Check the result in each orientation."
                         : "Adjust the parts in Edit or try Adaptive in Stack Settings. Check each orientation before shipping.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(messages.indices, id: \.self) { index in
                                Text(messages[index]).fixedSize(horizontal: false, vertical: true)
                                Divider()
                            }
                        }
                    }.frame(maxHeight: 270)
                }
                .textSelection(.enabled).padding().frame(width: 360)
            }
        }
    }
}

struct DeviceCanvasToolbar: View {
    let document: HypeDocument
    let cardId: UUID
    let profile: HypeDeviceProfile?
    @Binding var zoom: CGFloat
    let playing: Bool
    var togglePlayback: () -> Void
    var choose: (HypeDeviceProfile?) -> Void
    var settings: () -> Void
    var simulate: () -> Void

    private var targets: StackDeploymentTargets { document.stack.deploymentTargets }

    var body: some View {
        HStack(spacing: 8) {
            if let profile {
                Button("Edit") { choose(nil) }.fixedSize().help("Return to the editable canvas")
                Button(playing ? "Stop" : "Run", systemImage: playing ? "stop.fill" : "play.fill",
                       action: togglePlayback)
                    .buttonStyle(.borderedProminent)
                    .tint(playing ? .red : .accentColor)
                    .fixedSize()
                    .accessibilityIdentifier("devicePreview.playback")
                    .help(playing ? "Stop playback and discard temporary changes"
                                  : "Run this card on a temporary copy. Scripts and media can start.")
                if let rotated = profile.rotated {
                    Button("Rotate", systemImage: "rotate.right") { choose(rotated) }
                        .labelStyle(.iconOnly).help("Rotate to \(rotated.orientation.rawValue)")
                }
            } else {
                Button("Preview", systemImage: "eye") { choose(targets.primaryProfile) }
                    .help("Preview the current card on \(targets.primaryProfile.displayName)")
            }
            let device = (profile ?? targets.primaryProfile).sizedForCanvas(document.stack)
            ViewThatFits(in: .horizontal) {
                if let profile {
                    HStack(spacing: 8) {
                        deviceMenu(device.deviceName)
                        Text("\(profile.width) × \(profile.height)  ·  \(targets.layoutPolicy.title)")
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                deviceMenu(device.deviceName)
                deviceMenu(device.platform.deviceLabel)
            }
            .lineLimit(1)
            if let profile, !playing {
                LayoutIssueButton(document: document, profiles: [profile], currentCard: cardId)
            }
            Spacer(minLength: 0)
            if targets.selectedPlatforms.contains(where: { $0 != .macOS }) {
                Button("Test in Simulator", systemImage: "play.rectangle", action: simulate)
                    .labelStyle(.iconOnly).help("Test Stack in Simulator")
            }
            Picker("Zoom", selection: $zoom) {
                Text("Fit").tag(CGFloat.zero)
                ForEach([25, 50, 75, 100, 150, 200], id: \.self) { value in
                    Text("\(value)%").tag(CGFloat(value) / 100)
                }
            }
            .labelsHidden().frame(width: 77).help("Fit to window or zoom to a percentage")
            Button("Stack Settings", systemImage: "slider.horizontal.3", action: settings)
                .labelStyle(.iconOnly).help("Stack Settings")
        }
        .controlSize(.small)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.bar)
    }

    private func deviceMenu(_ title: String) -> some View {
        Menu(title) {
            DevicePreviewMenu(targets: targets, selected: profile, select: choose)
            Divider()
            Button("Stack Settings…", action: settings)
        }
        .fixedSize()
        .help((profile ?? targets.primaryProfile).displayName)
    }
}
