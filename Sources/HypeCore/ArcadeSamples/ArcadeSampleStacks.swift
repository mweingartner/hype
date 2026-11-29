import Foundation
#if canImport(AppKit)
import AppKit
#endif
#if canImport(ImageIO)
import ImageIO
#endif

/// The three arcade sample games that ship as reference stacks.
///
/// Each is an original game (names, characters, levels and art are
/// Hype's own) in a classic arcade style:
/// - `lanternMaze` — maze chase (grid movement, four distinct enemy AIs,
///   power-up reversal, tunnels, lives and levels).
/// - `gearworksClimb` — platform climbing (kinematic gravity/jumping,
///   ladders, rolling hazards that drop between girders, power-up,
///   bonus timer).
/// - `skyshield` — missile defense (mouse/keyboard aiming, interceptors
///   with expanding blasts, chain reactions, splitting meteors, waves).
///
/// The game logic is plain HypeTalk in each stack's scene script, so the
/// stacks double as validated references for people and for Hype's AI.
public enum ArcadeSampleGame: String, CaseIterable, Sendable {
    case lanternMaze
    case gearworksClimb
    case skyshield

    public var stackName: String {
        switch self {
        case .lanternMaze: return "Lantern Maze"
        case .gearworksClimb: return "Gearworks Climb"
        case .skyshield: return "Skyshield"
        }
    }

    /// File name used by the samples builder (`TestStacks/<name>.hype`).
    public var fileName: String {
        switch self {
        case .lanternMaze: return "LanternMaze.hype"
        case .gearworksClimb: return "GearworksClimb.hype"
        case .skyshield: return "Skyshield.hype"
        }
    }

    /// Name of the sprite area part on the game's card.
    public var spriteAreaName: String {
        switch self {
        case .lanternMaze: return "lanternMaze"
        case .gearworksClimb: return "gearworks"
        case .skyshield: return "skyshield"
        }
    }
}

/// One piece of game art: the repository asset name, the in-game pixel
/// size it is stored at, the prompt used to generate it with
/// `generate_sprite_asset` (OpenAI images, transparent background), and a
/// procedural fallback drawing used when no generated PNG is available.
public struct ArcadeArtSpec: Sendable {
    public var name: String
    public var width: Int
    public var height: Int
    public var prompt: String
    /// For tile sheets (`*_tiles`, one row of square tiles): one prompt per
    /// tile. Each tile is generated on its own (`<name>_<index>.png`) and
    /// the builder composes the sheet, because image models do not lay
    /// out exact tile grids reliably.
    public var tilePrompts: [String]

    public init(name: String, width: Int, height: Int, prompt: String, tilePrompts: [String] = []) {
        self.name = name
        self.width = width
        self.height = height
        self.prompt = prompt
        self.tilePrompts = tilePrompts
    }
}

public enum ArcadeSampleError: Error, CustomStringConvertible {
    case imageEncodingFailed(String)
    case missingSpriteArea

    public var description: String {
        switch self {
        case .imageEncodingFailed(let name): return "Could not encode art \"\(name)\"."
        case .missingSpriteArea: return "The sample's sprite area was not created."
        }
    }
}

public enum ArcadeSampleStacks {
    /// Build the sample stack. When `assetDirectory` contains
    /// `<asset name>.png` files (art generated with Hype's image tools),
    /// they are scaled to each spec's in-game size and embedded; any art
    /// without a PNG uses the procedural fallback.
    public static func makeDocument(_ game: ArcadeSampleGame, assetDirectory: URL? = nil) throws -> HypeDocument {
        var document = HypeDocument.newDocument(
            name: game.stackName,
            deploymentTargets: .macOSDefault(selectionPromptAcknowledged: true)
        )
        document.stack.width = 720
        document.stack.height = 760
        let cardId = document.sortedCards[0].id

        for spec in artSpecs(for: game) {
            let asset = try makeAsset(spec, game: game, assetDirectory: assetDirectory)
            _ = SpriteGameTemplateBuilder.upsertAsset(asset, in: &document.assetRepository)
        }

        let sceneSize = sceneSize(for: game)
        var title = Part(partType: .field, cardId: cardId, name: "title", left: 24, top: 12, width: 672, height: 34)
        title.textContent = game.stackName
        title.lockText = true
        title.fieldStyle = .transparent
        title.textSize = 24
        title.textStyle = "bold"
        title.textAlign = .center
        document.addPart(title)

        // Scale the scene to fit a 672-wide, 620-tall area while keeping
        // its aspect ratio; the scene itself keeps its design size.
        let scale = min(672.0 / sceneSize.width, 620.0 / sceneSize.height, 1.0)
        let areaWidth = (sceneSize.width * scale).rounded()
        let areaHeight = (sceneSize.height * scale).rounded()
        var area = Part(
            partType: .spriteArea,
            cardId: cardId,
            name: game.spriteAreaName,
            left: ((720 - areaWidth) / 2).rounded(),
            top: 54,
            width: areaWidth,
            height: areaHeight
        )
        var areaSpec = SpriteAreaSpec(defaultSceneNamed: "main", fallbackSize: sceneSize)
        var scene = SceneSpec(
            name: "main",
            size: sceneSize,
            backgroundColor: backgroundColor(for: game),
            gravity: VectorSpec(dx: 0, dy: 0),
            scaleMode: .aspectFit
        )
        scene.nodes = try sceneNodes(for: game, repository: document.assetRepository)
        scene.script = sceneScript(for: game)
        areaSpec.scaleMode = .aspectFit
        areaSpec.setActiveScene(scene)
        area.setSpriteAreaSpec(areaSpec)
        document.addPart(area)

        var help = Part(
            partType: .field,
            cardId: cardId,
            name: "help",
            left: 24,
            top: 54 + areaHeight + 10,
            width: 672,
            height: 760 - (54 + areaHeight + 10) - 12
        )
        help.textContent = helpText(for: game)
        help.lockText = true
        help.fieldStyle = .transparent
        help.textSize = 13
        help.textAlign = .center
        document.addPart(help)

        return document
    }

    public static func sceneSize(for game: ArcadeSampleGame) -> SizeSpec {
        switch game {
        case .lanternMaze: return SizeSpec(width: 608, height: 528)
        case .gearworksClimb: return SizeSpec(width: 560, height: 640)
        case .skyshield: return SizeSpec(width: 640, height: 480)
        }
    }

    public static func sceneScript(for game: ArcadeSampleGame) -> String {
        switch game {
        case .lanternMaze: return LanternMazeSample.script
        case .gearworksClimb: return GearworksClimbSample.script
        case .skyshield: return SkyshieldSample.script
        }
    }

    public static func artSpecs(for game: ArcadeSampleGame) -> [ArcadeArtSpec] {
        switch game {
        case .lanternMaze: return LanternMazeSample.art
        case .gearworksClimb: return GearworksClimbSample.art
        case .skyshield: return SkyshieldSample.art
        }
    }

    static func backgroundColor(for game: ArcadeSampleGame) -> String {
        switch game {
        case .lanternMaze: return "#070B1A"
        case .gearworksClimb: return "#1B1410"
        case .skyshield: return "#050818"
        }
    }

    static func helpText(for game: ArcadeSampleGame) -> String {
        switch game {
        case .lanternMaze:
            return "Arrows or WASD steer the Wisp. Eat every glowseed; a lantern lets you chase the Shades for a few seconds. Space starts, P pauses."
        case .gearworksClimb:
            return "Left/Right or A/D walk, Up/Down or W/S climb ladders, Space jumps. Leap the cogs, grab the wrench to smash them, reach the spring key. Space starts."
        case .skyshield:
            return "Click to fire the nearest battery at that spot, or steer the crosshair with the arrows and fire with Space (1/2/3 pick a battery). Protect the domes. Space starts."
        }
    }

    // MARK: - Scene nodes

    static func sceneNodes(for game: ArcadeSampleGame, repository: AssetRepository) throws -> [HypeNodeSpec] {
        switch game {
        case .lanternMaze: return LanternMazeSample.nodes(repository: repository)
        case .gearworksClimb: return GearworksClimbSample.nodes(repository: repository)
        case .skyshield: return SkyshieldSample.nodes(repository: repository)
        }
    }

    /// A sprite node bound to a repository asset by name.
    static func spriteNode(
        _ name: String,
        asset assetName: String,
        repository: AssetRepository,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        z: Double = 5,
        hidden: Bool = false
    ) -> HypeNodeSpec {
        var node = HypeNodeSpec(
            name: name,
            nodeType: .sprite,
            position: PointSpec(x: x, y: y),
            zPosition: z,
            isHidden: hidden,
            size: SizeSpec(width: width, height: height)
        )
        if let asset = repository.asset(byName: assetName) {
            node.assetRef = repository.assetRef(for: asset)
        }
        return node
    }

    static func labelNode(
        _ name: String,
        text: String,
        x: Double,
        y: Double,
        size: Double,
        color: String,
        z: Double = 50
    ) -> HypeNodeSpec {
        var node = HypeNodeSpec(name: name, nodeType: .label, position: PointSpec(x: x, y: y), zPosition: z)
        node.text = text
        node.fontName = "Menlo-Bold"
        node.fontSize = size
        node.fontColor = color
        return node
    }

    /// A tile-map node using a tile-sheet asset (tiles laid out in one row).
    static func tileMapNode(
        _ name: String,
        sheet assetName: String,
        repository: AssetRepository,
        tileData: [[Int]],
        tileSize: Double,
        sheetColumns: Int
    ) -> HypeNodeSpec {
        let rows = tileData.count
        let columns = tileData.first?.count ?? 0
        var spec = TileMapSpec(columns: columns, rows: rows, tileWidth: tileSize, tileHeight: tileSize)
        spec.tileData = tileData
        spec.tileSetColumns = sheetColumns
        if let asset = repository.asset(byName: assetName) {
            spec.tileSetAssetRef = repository.assetRef(for: asset)
        }
        var node = HypeNodeSpec(name: name, nodeType: .tileMap, position: PointSpec(x: 0, y: 0), zPosition: 0)
        node.tileMapSpec = spec
        return node
    }

    // MARK: - Art

    static func makeAsset(_ spec: ArcadeArtSpec, game: ArcadeSampleGame, assetDirectory: URL?) throws -> Asset {
        let isSheet = spec.name.hasSuffix("_tiles")
        var data: Data?
        var generated = false
        if let assetDirectory {
            if isSheet, !spec.tilePrompts.isEmpty {
                let tiles = spec.tilePrompts.indices.compactMap {
                    try? Data(contentsOf: assetDirectory.appendingPathComponent("\(spec.name)_\($0).png"))
                }
                if tiles.count == spec.tilePrompts.count {
                    data = composedTileSheet(tiles, tileSize: spec.height)
                    generated = data != nil
                }
            }
            let url = assetDirectory.appendingPathComponent("\(spec.name).png")
            if data == nil, let bytes = try? Data(contentsOf: url) {
                data = scaledPNG(bytes, width: spec.width, height: spec.height)
                generated = data != nil
            }
        }
        if data == nil {
            data = try drawFallback(spec, game: game)
        }
        guard let png = data else { throw ArcadeSampleError.imageEncodingFailed(spec.name) }
        var tags = ["arcade-sample", game.rawValue]
        tags.append(generated ? "ai-generated" : "procedural")
        var asset = Asset(
            name: spec.name,
            kind: isSheet ? .tileSet : .imageTexture,
            mimeType: "image/png",
            data: png,
            width: spec.width,
            height: spec.height,
            tags: tags
        )
        if isSheet {
            asset.tileWidth = spec.height
            asset.tileHeight = spec.height
            asset.tileColumns = max(1, spec.width / max(1, spec.height))
            asset.tileRows = 1
        }
        return asset
    }

    /// Scale PNG/JPEG bytes to `width`×`height` (aspect-fit, centered,
    /// transparent padding). Returns nil when the bytes aren't an image.
    public static func scaledPNG(_ data: Data, width: Int, height: Int) -> Data? {
        #if canImport(AppKit) && canImport(ImageIO)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        context.interpolationQuality = .high
        let sourceWidth = Double(image.width)
        let sourceHeight = Double(image.height)
        let fit = min(Double(width) / sourceWidth, Double(height) / sourceHeight)
        let drawWidth = sourceWidth * fit
        let drawHeight = sourceHeight * fit
        context.draw(image, in: CGRect(
            x: (Double(width) - drawWidth) / 2,
            y: (Double(height) - drawHeight) / 2,
            width: drawWidth,
            height: drawHeight
        ))
        guard let scaled = context.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: scaled)
        return rep.representation(using: .png, properties: [:])
        #else
        return nil
        #endif
    }

    /// Lay square tile images out left to right, each scaled to `tileSize`.
    public static func composedTileSheet(_ tiles: [Data], tileSize: Int) -> Data? {
        #if canImport(AppKit) && canImport(ImageIO)
        guard !tiles.isEmpty,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: tileSize * tiles.count,
                height: tileSize,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        context.interpolationQuality = .high
        for (index, tile) in tiles.enumerated() {
            guard let source = CGImageSourceCreateWithData(tile as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                return nil
            }
            context.draw(image, in: CGRect(x: index * tileSize, y: 0, width: tileSize, height: tileSize))
        }
        guard let sheet = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: sheet).representation(using: .png, properties: [:])
        #else
        return nil
        #endif
    }

    static func drawFallback(_ spec: ArcadeArtSpec, game: ArcadeSampleGame) throws -> Data {
        #if canImport(AppKit)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: spec.width,
            pixelsHigh: spec.height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw ArcadeSampleError.imageEncodingFailed(spec.name)
        }
        rep.size = NSSize(width: spec.width, height: spec.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let rect = CGRect(x: 0, y: 0, width: spec.width, height: spec.height)
        NSColor.clear.setFill()
        rect.fill()
        switch game {
        case .lanternMaze: LanternMazeSample.drawFallback(spec.name, in: rect)
        case .gearworksClimb: GearworksClimbSample.drawFallback(spec.name, in: rect)
        case .skyshield: SkyshieldSample.drawFallback(spec.name, in: rect)
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw ArcadeSampleError.imageEncodingFailed(spec.name)
        }
        return data
        #else
        throw ArcadeSampleError.imageEncodingFailed(spec.name)
        #endif
    }

    #if canImport(AppKit)
    static func color(_ hex: String, alpha: CGFloat = 1) -> NSColor {
        var value = hex
        if value.hasPrefix("#") { value.removeFirst() }
        let rgb = UInt64(value, radix: 16) ?? 0xFFFFFF
        return NSColor(
            calibratedRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }

    static func fillOval(_ rect: CGRect, _ hex: String, alpha: CGFloat = 1) {
        color(hex, alpha: alpha).setFill()
        NSBezierPath(ovalIn: rect).fill()
    }

    static func fillRect(_ rect: CGRect, _ hex: String, radius: CGFloat = 0, alpha: CGFloat = 1) {
        color(hex, alpha: alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    static func glow(_ rect: CGRect, _ hex: String) {
        let gradient = NSGradient(colors: [color(hex, alpha: 0.9), color(hex, alpha: 0)])
        gradient?.draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
    }
    #endif
}
