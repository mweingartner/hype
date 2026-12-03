import Foundation
import HypeCore

private enum TestbedError: Error, CustomStringConvertible {
    case missingSpriteArea

    var description: String {
        switch self {
        case .missingSpriteArea:
            return "Pac-Man sprite area was not created."
        }
    }
}

private func makePacmanAccessibilityTestbed() throws -> HypeDocument {
    var document = HypeDocument.newDocument(name: "Pac-Man Accessibility Testbed")
    let cardId = document.sortedCards[0].id

    var title = Part(
        partType: .field,
        cardId: cardId,
        name: "instructions",
        left: 24,
        top: 18,
        width: 520,
        height: 38
    )
    title.textContent = "Pac-Man testbed: verify canvas, sprite scene, maze, player, ghosts, and pellets via Accessibility."
    title.lockText = true
    title.fieldStyle = .transparent
    document.addPart(title)

    var startButton = Part(
        partType: .button,
        cardId: cardId,
        name: "startGame",
        left: 568,
        top: 18,
        width: 112,
        height: 38
    )
    startButton.textContent = "Start"
    startButton.script = """
    on mouseUp
      send "sceneDidLoad" to spriteArea "pacmanArea"
    end mouseUp
    """
    document.addPart(startButton)

    let spriteArea = Part(
        partType: .spriteArea,
        cardId: cardId,
        name: "pacmanArea",
        left: 24,
        top: 72,
        width: SpriteGameTemplateBuilder.defaultPacmanSceneSize.width,
        height: SpriteGameTemplateBuilder.defaultPacmanSceneSize.height
    )
    document.addPart(spriteArea)

    guard let areaIndex = document.parts.firstIndex(where: { $0.id == spriteArea.id }) else {
        throw TestbedError.missingSpriteArea
    }
    _ = try SpriteGameTemplateBuilder.applyPacmanTemplate(
        to: &document,
        partIndex: areaIndex,
        spriteAreaName: "pacmanArea"
    )

    return document
}

/// Writes the testbed as a SQLite `.hype` package — the only stack format
/// the app and the debug bridge open. (It used to write a flat JSON file,
/// which the app treated as a HyperCard import and refused.)
private func write(_ document: HypeDocument, to url: URL) throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    var isDirectory: ObjCBool = false
    if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue {
        // Replace a legacy flat-JSON testbed with the package.
        try FileManager.default.removeItem(at: url)
    }
    try HypeSQLiteStackStore().save(document, toPackageAt: url)
}

let workingDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let arguments = Array(CommandLine.arguments.dropFirst())

if arguments.first == "--art-studio", arguments.count > 1 {
    // An empty, agent-owned scratch stack for generating sample art with
    // Hype's image and 3D tools (Meshy opted in for this stack only).
    var studio = HypeDocument.newDocument(
        name: "test arcade art studio",
        deploymentTargets: .macOSDefault(selectionPromptAcknowledged: true)
    )
    studio.stack.meshyEnabled = true
    let url = URL(fileURLWithPath: arguments[1], relativeTo: workingDirectory)
    if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    try write(studio, to: url)
    print("Wrote \(url.path)")
} else if arguments.first == "--art-manifest" {
    // One JSON object per image to generate with `generate_sprite_asset`:
    // the PNG file name the --arcade build looks for, and its prompt.
    var entries: [[String: String]] = []
    for game in ArcadeSampleGame.allCases {
        for spec in ArcadeSampleStacks.artSpecs(for: game) {
            if spec.tilePrompts.isEmpty {
                entries.append(["game": game.rawValue, "file": "\(spec.name).png", "prompt": spec.prompt,
                                "size": "\(spec.width)x\(spec.height)"])
            } else {
                for (index, prompt) in spec.tilePrompts.enumerated() {
                    entries.append(["game": game.rawValue, "file": "\(spec.name)_\(index).png", "prompt": prompt,
                                    "size": "\(spec.height)x\(spec.height)"])
                }
            }
        }
    }
    let json = try JSONSerialization.data(withJSONObject: entries, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: json, as: UTF8.self))
} else if arguments.first == "--arcade" {
    // `HypePacmanTestbedBuilder --arcade [outputDir] [--assets dir]`
    // writes the three arcade sample stacks. Art comes from `<assets
    // dir>/<asset name>.png` (images generated with Hype's image tools;
    // default TestStacks/ArcadeAssets) with procedural fallbacks.
    var rest = Array(arguments.dropFirst())
    var assetPath = "TestStacks/ArcadeAssets"
    if let flag = rest.firstIndex(of: "--assets"), flag + 1 < rest.count {
        assetPath = rest[flag + 1]
        rest.removeSubrange(flag...(flag + 1))
    }
    let outputDirectory = URL(fileURLWithPath: rest.first ?? "TestStacks", relativeTo: workingDirectory)
    let assetDirectory = URL(fileURLWithPath: assetPath, relativeTo: workingDirectory)
    for game in ArcadeSampleGame.allCases {
        let document = try ArcadeSampleStacks.makeDocument(game, assetDirectory: assetDirectory)
        let url = outputDirectory.appendingPathComponent(game.fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        try write(document, to: url)
        let generated = document.assetRepository.assets.filter { $0.tags.contains("ai-generated") }.count
        print("Wrote \(url.path) (\(generated)/\(document.assetRepository.assets.count) generated art assets)")
    }
} else {
    let outputPath = arguments.first ?? "TestStacks/PacmanAccessibilityTestbed.hype"
    let outputURL = URL(fileURLWithPath: outputPath, relativeTo: workingDirectory)
    let document = try makePacmanAccessibilityTestbed()
    try write(document, to: outputURL)
    print("Wrote \(outputURL.path)")
}
