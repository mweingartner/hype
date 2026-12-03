import Foundation

/// Executor branches for the arcade-game authoring tools:
/// `simulate_sprite_scene` (headless play-test of a scene's HypeTalk) and
/// `render_3d_model_to_sprite` (3D model asset → sprite image assets).
package enum ArcadeExecutorBranches {

    // MARK: simulate_sprite_scene

    /// Play a sprite scene headlessly on a copy of the document and report
    /// what happened. Never mutates the document.
    package static func executeSimulateSpriteScene(
        arguments: [String: String],
        document: HypeDocument
    ) async -> String {
        let areaName = arguments["sprite_area_name"] ?? ""
        guard var sim = SpriteSceneSimulator(document: document, spriteAreaName: areaName) else {
            return "Sprite area '\(areaName)' not found"
        }
        sim.wallClockBudget = 20
        let frames = max(0, min(3600, Int(arguments["frames"] ?? "") ?? 120))
        let dt = max(1.0 / 240, min(0.1, Double(arguments["dt"] ?? "") ?? 1.0 / 60))
        let keys = (arguments["hold_keys"] ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let messages = (arguments["send_first"] ?? "sceneDidLoad")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let watch = (arguments["watch_nodes"] ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        for message in messages {
            // "keyDown:space" sends a parameter; "mouseDown@320,200" a click.
            if let at = message.firstIndex(of: "@") {
                let name = String(message[..<at])
                let point = message[message.index(after: at)...].split(separator: ",").compactMap { Double($0) }
                await sim.send(name, mouseX: point.first ?? 0, mouseY: point.count > 1 ? point[1] : 0)
            } else if let colon = message.firstIndex(of: ":") {
                await sim.send(String(message[..<colon]), params: [String(message[message.index(after: colon)...])])
            } else {
                await sim.send(message)
            }
        }
        // Positions when the frames start (after the initial messages).
        let startPositions = Dictionary(uniqueKeysWithValues: watch.map { ($0, sim.position(of: $0)) })
        if keys.isEmpty {
            await sim.runFrames(frames, dt: dt)
        } else {
            await sim.runFrames(frames, holding: keys, dt: dt)
        }

        var lines: [String] = []
        lines.append("Simulated \(frames) frame(s) of \(String(format: "%.4f", dt)) s (\(String(format: "%.2f", sim.elapsed)) s) after sending: \(messages.joined(separator: ", "))" + (keys.isEmpty ? "" : "; holding \(keys.joined(separator: "+"))"))
        if sim.stoppedOnBudget {
            lines.append("Stopped early after 20 s of wall-clock time — the frame loop is too slow; simplify per-frame work.")
        }
        if sim.errors.isEmpty {
            lines.append("Runtime errors: none")
        } else {
            lines.append("Runtime errors (dispatch stops at the first, like the app):")
            for error in sim.errors.prefix(5) {
                lines.append("  - \(error.handler) line \(error.line): \(error.message)")
            }
        }
        if let scene = sim.scene {
            lines.append("Nodes now: \(scene.allNodes.count)")
            for name in watch {
                let before = startPositions[name].flatMap { $0 }.map { "\(fmt($0.x)),\(fmt($0.y))" } ?? "absent"
                if let node = scene.node(named: name) {
                    var detail = "  \(name): \(before) -> \(fmt(node.position.x)),\(fmt(node.position.y))"
                    if let image = node.assetRef?.name { detail += " image=\(image)" }
                    if node.isHidden { detail += " hidden" }
                    lines.append(detail)
                } else {
                    lines.append("  \(name): \(before) -> (removed)")
                }
            }
            let labels = scene.allNodes.filter { $0.nodeType == .label && !($0.text ?? "").isEmpty }
            if !labels.isEmpty {
                lines.append("Labels:")
                for label in labels.prefix(12) {
                    lines.append("  \(label.name): \(label.text ?? "")")
                }
            }
        }
        let globals = sim.document.scriptGlobals
            .filter { !$0.key.hasPrefix("__") }
            .sorted { $0.key < $1.key }
        if !globals.isEmpty {
            lines.append("Globals:")
            for (key, value) in globals.prefix(40) {
                let flat = value.replacingOccurrences(of: "\r", with: "⏎").replacingOccurrences(of: "\n", with: "⏎")
                lines.append("  \(key) = \(flat.count > 120 ? String(flat.prefix(120)) + "…" : flat)")
            }
        }
        lines.append("Note: scripted motion is simulated exactly; SpriteKit physics (gravity, collisions, beginContact) is not.")
        return lines.joined(separator: "\n")
    }

    private static func fmt(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    // MARK: render_3d_model_to_sprite

    package static func executeRender3DModelToSprite(
        arguments: [String: String],
        document: inout HypeDocument
    ) -> String {
        let modelName = (arguments["model_asset_name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let assetName = (arguments["asset_name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !modelName.isEmpty, !assetName.isEmpty else {
            return "Error: model_asset_name and asset_name are required"
        }
        guard let model = document.assetRepository.asset(byName: modelName, kind: .model3D) else {
            return "Error: no 3D model named '\(modelName)' in the Asset Repository (see list_3d_models)"
        }
        let size = Int(arguments["size"] ?? "") ?? 256
        let yaw = Double(arguments["yaw"] ?? "") ?? 30
        let pitch = Double(arguments["pitch"] ?? "") ?? -15
        let frames = Int(arguments["frames"] ?? "") ?? 1
        let images: [Data]
        do {
            images = try Scene3DSpriteRenderer.render(
                model: model,
                repository: document.assetRepository,
                size: size,
                yawDegrees: yaw,
                pitchDegrees: pitch,
                frames: frames
            )
        } catch let error as Scene3DSpriteRenderer.RenderError {
            return "Error: \(error.description)"
        } catch {
            return "Error: \(error.localizedDescription)"
        }
        let pixelSize = max(16, min(Scene3DSpriteRenderer.maxSize, size))
        var names: [String] = []
        for (index, png) in images.enumerated() {
            let name = images.count == 1 ? assetName : "\(assetName)_\(index + 1)"
            let asset = Asset(
                name: name,
                kind: .imageTexture,
                mimeType: "image/png",
                data: png,
                width: pixelSize,
                height: pixelSize,
                tags: ["rendered-from-3d", "source:\(model.name)"]
            )
            _ = SpriteGameTemplateBuilder.upsertAsset(asset, in: &document.assetRepository)
            names.append(name)
        }
        return "Rendered '\(model.name)' to \(names.count) sprite image(s) at \(pixelSize)x\(pixelSize): \(names.joined(separator: ", ")). Use them with `create sprite \"x\" with asset \"\(names[0])\"` (then set the size), or flip through them with `set the image of sprite`."
    }
}
