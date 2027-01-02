import SwiftUI
import HypeCore

/// A static preview can safely scale as a unit. Magnifying an NSHostingView
/// containing SwiftUI drawing layers can cull parts of a shape at small zooms.
struct PreviewViewport: View {
    let document: HypeDocument
    let cardId: UUID
    let profile: HypeDeviceProfile
    let viewport: CGSize
    let zoom: CGFloat

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            TargetPreviewCanvasView(document: document, cardId: cardId, profile: profile)
                .scaleEffect(zoom)
                .frame(width: CGFloat(profile.width) * zoom, height: CGFloat(profile.height) * zoom)
                .frame(minWidth: viewport.width, minHeight: viewport.height)
        }
        .id(profile.id)
    }
}

/// Preview is an inert view of the current card. Runtime scripts, remote
/// content and media start only when the author actually runs the stack.
struct TargetPreviewCanvasView: View {
    let document: HypeDocument
    let cardId: UUID
    let profile: HypeDeviceProfile

    var body: some View {
        TargetCardSurface(preview: document, cardId: cardId, profile: profile)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Read-only \(profile.displayName) preview. Choose Run to interact or Edit to return to the canvas.")
            .accessibilityAddTraits(.isStaticText)
    }
}
