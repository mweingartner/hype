#if canImport(SwiftUI)
import SwiftUI

struct SpriteSurface: Sendable {
    let cardId: UUID
    let scale: Double
    let dispatch: TargetSpriteEventHandler?
}

extension EnvironmentValues {
    @Entry var spriteSurface: SpriteSurface? = nil
}

#if os(iOS) || os(macOS)
struct TargetSpriteAreaView: View {
    @Environment(\.spriteSurface) private var surface
    let part: Part
    let document: HypeDocument
    let size: CGSize

    var body: some View {
        if let area = part.spriteAreaSpecModel, let scene = area.activeScene,
           scene.size.width > 0, scene.size.height > 0 {
            let fitted = Self.projection(scene, in: size)
            content(fitted.scene, area: area, viewport: fitted.size)
                .frame(width: max(0, size.width), height: max(0, size.height))
                .clipped()
                .background(part.transparentBackground ? Color.clear : Color(SceneBridge.color(from: scene.backgroundColor)))
        } else if !part.transparentBackground {
            Color.gray
        }
    }

    /// Fit once in points, then fill that viewport. Fitting a second time
    /// inside a pixel-rounded SKView can add a one-pixel black border, even
    /// for transparent scenes. Only the transient render spec changes.
    static func projection(_ scene: SceneSpec, in bounds: CGSize) -> (scene: SceneSpec, size: CGSize) {
        guard scene.scaleMode == .aspectFit else { return (scene, bounds) }
        let scale = max(0, min(bounds.width / scene.size.width, bounds.height / scene.size.height))
        var fitted = scene
        fitted.scaleMode = .fill
        return (fitted, CGSize(width: scene.size.width * scale, height: scene.size.height * scale))
    }

    @ViewBuilder private func content(_ scene: SceneSpec, area: SpriteAreaSpec, viewport: CGSize) -> some View {
        if let surface, let dispatch = surface.dispatch, let entry = area.activeSceneEntry {
            let route = ScriptDispatchContext.sprite(partId: part.id, sceneId: entry.id, scene: scene)
            let hasFrameHandler = MessageDispatcher().hasHandler(
                message: "frameUpdate", targetId: route.targetId, document: document,
                currentCardId: surface.cardId, scriptContext: route.context
            )
            let usesKeyboard = part.enabled && (MessageDispatcher().hasHandler(
                message: "keyDown", targetId: route.targetId, document: document,
                currentCardId: surface.cardId, scriptContext: route.context
            ) || scene.script.localizedCaseInsensitiveContains("keyIsDown("))
            TargetSpritePlayer(model: TargetLiveSpriteView(
                cardId: surface.cardId, part: part, sceneId: entry.id, spec: scene,
                repository: document.assetRepository, hasFrameHandler: hasFrameHandler, dispatch: dispatch
            ), usesKeyboard: usesKeyboard, area: size, viewport: viewport)
            .id(entry.id)
            .id(surface.cardId)
        } else {
            #if os(macOS)
            if let image = SpritePreviewRenderer.shared?.image(
                scene, repository: document.assetRepository, transparent: part.transparentBackground,
                size: viewport, scale: surface?.scale ?? 1
            ) {
                Image(decorative: image, scale: 1).resizable()
                    .frame(width: viewport.width, height: viewport.height)
            } else {
                Text("Sprite preview unavailable").font(.caption)
            }
            #endif
        }
    }
}
#endif
#endif
