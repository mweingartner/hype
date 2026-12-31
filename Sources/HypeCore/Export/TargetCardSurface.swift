#if canImport(SwiftUI)
import SwiftUI

/// The device preview and generated apps use the same composition, including
/// layer order, paint, safe-area clipping, typography and constraint resolution.
public struct TargetCardSurface<Provider: SystemProvider>: View {
    private let document: HypeDocument
    private let cardId: UUID
    private let profile: HypeDeviceProfile
    private let provider: Provider
    private let preview: Bool
    private let onPartChanged: TargetRuntimePartMutationHandler
    private let onSpriteEvent: TargetSpriteEventHandler?
    private let onMouseUp: @Sendable (Part) async -> Void

    public init(document: HypeDocument, cardId: UUID, profile: HypeDeviceProfile,
                systemProvider: Provider, onPartChanged: @escaping TargetRuntimePartMutationHandler,
                onSpriteEvent: TargetSpriteEventHandler? = nil,
                onMouseUp: @escaping @Sendable (Part) async -> Void) {
        self.document = document
        self.cardId = cardId
        self.profile = profile
        provider = systemProvider
        preview = false
        self.onPartChanged = onPartChanged
        self.onSpriteEvent = onSpriteEvent
        self.onMouseUp = onMouseUp
    }

    public init(preview document: HypeDocument, cardId: UUID, profile: HypeDeviceProfile) where Provider == StubSystemProvider {
        self.document = document
        self.cardId = cardId
        self.profile = profile
        provider = StubSystemProvider()
        preview = true
        onPartChanged = { _, _ in }
        onSpriteEvent = nil
        onMouseUp = { _ in }
    }

    public var body: some View {
        let parts = document.effectivePartsForCard(cardId)
        let layout = LayoutResolver().resolve(document: document, profile: profile, cardId: cardId)
        ZStack(alignment: .topLeading) {
            backgroundColor
            ZStack(alignment: .topLeading) {
                Color.clear
                layer(parts.filter { $0.cardId == nil }, layout)
                if let paint = document.paintLayer(forCardId: cardId), let image = paint.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .frame(width: Double(paint.width) * layout.contentScaleX,
                               height: Double(paint.height) * layout.contentScaleY)
                        .offset(x: layout.contentOffsetX, y: layout.contentOffsetY)
                        .allowsHitTesting(false)
                }
                layer(parts.filter { $0.cardId != nil }, layout)
            }
            .frame(width: layout.safeContentWidth, height: layout.safeContentHeight, alignment: .topLeading)
            .clipped()
            .offset(x: layout.safeContentLeft, y: layout.safeContentTop)
        }
        .frame(width: layout.canvasWidth, height: layout.canvasHeight, alignment: .topLeading)
        .clipped()
        // The default runtime paper is white, including on a dark Mac.
        // Keep unstyled text legible on it while preserving custom themes.
        .environment(\.colorScheme, surfaceAppearance)
        .environment(\.spriteSurface, SpriteSurface(cardId: cardId, scale: profile.scale, dispatch: onSpriteEvent))
        .accessibilityElement(children: .contain)
        .allowsHitTesting(!preview)
    }

    private var surfaceAppearance: ColorScheme {
        guard case .hex(let hex) = document.effectiveTheme(forCard: cardId).cardBackground,
              let rgb = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).prefix(6), radix: 16) else {
            return .light
        }
        let luminance = 299 * Int(rgb >> 16) + 587 * Int((rgb >> 8) & 255) + 114 * Int(rgb & 255)
        return luminance < 128_000 ? .dark : .light
    }

    private var backgroundColor: Color {
        let color = document.effectiveTheme(forCard: cardId).cardBackground
        if case .hex = color { return color.swiftUIColor }
        return .white
    }

    private func layer(_ parts: [Part], _ layout: LayoutResolution) -> some View {
        ForEach(parts.filter(\.visible)) { part in
            if let geometry = layout.geometries[part.id] {
                TargetRuntimePartView(
                    part: part, geometry: geometry.relativeToSafeArea(layout),
                    document: document, systemProvider: provider, textScale: layout.textScale,
                    preview: preview, onPartChanged: onPartChanged, onMouseUp: onMouseUp
                )
            }
        }
    }
}

private extension PartResolvedGeometry {
    func relativeToSafeArea(_ layout: LayoutResolution) -> Self {
        Self(partId: partId, left: left - layout.safeContentLeft, top: top - layout.safeContentTop,
             width: width, height: height)
    }
}

private extension CardPaintLayer {
    var image: CGImage? {
        guard width > 0, height > 0, width <= rgbaData.count / 4 / height,
              width * height * 4 == rgbaData.count,
              let provider = CGDataProvider(data: rgbaData as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
#endif
