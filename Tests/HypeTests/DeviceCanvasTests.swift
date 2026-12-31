import AppKit
import HypeCore
import SwiftUI
import Testing
@testable import Hype

@MainActor
@Suite("Device canvas rendering", .serialized)
struct DeviceCanvasTests {
    @Test func previewRendersTheResolvedFrameAboveTheBackground() throws {
        _ = NSApplication.shared
        var doc = HypeDocument.newDocument()
        let id = doc.cards[0].id
        var green = Part(partType: .shape, cardId: id, left: 20, top: 20, width: 100, height: 100)
        green.fillColor = "#139958"
        green.strokeWidth = 0
        var orange = Part(partType: .shape, backgroundId: doc.cards[0].backgroundId,
                          left: 0, top: 60, width: 800, height: 20)
        orange.fillColor = "#FA8852"
        orange.strokeWidth = 0
        doc.addPart(green)
        doc.addPart(orange)
        for name in ["iphone-17-portrait", "iphone-17-landscape", "ipad-pro-11-m5-portrait",
                     "ipad-pro-11-m5-landscape", "tvos-1080p"] {
            let profile = try #require(HypeDeviceProfileCatalog.profile(id: name))
            for policy in TargetLayoutPolicy.allCases {
                doc.stack.deploymentTargets.layoutPolicy = policy
                let layout = LayoutResolver().resolve(document: doc, profile: profile, cardId: id)
                let frame = try #require(layout.geometries[green.id])
                let renderer = ImageRenderer(content: TargetPreviewCanvasView(document: doc, cardId: id, profile: profile))
                renderer.scale = 1
                let image = try #require(renderer.cgImage)
                #expect(image.width == profile.width && image.height == profile.height)
                let bitmap = NSBitmapImageRep(cgImage: image)
                func isGreen(_ x: Double, _ y: Double) -> Bool {
                    guard let color = bitmap.colorAt(x: Int(x), y: Int(y))?.usingColorSpace(.sRGB) else { return false }
                    return color.greenComponent > 0.45 && color.redComponent < 0.20
                }
                let midX = frame.left + frame.width / 2
                let midY = frame.top + frame.height / 2
                #expect(isGreen(midX, midY))
                #expect(isGreen(frame.left + 2, frame.top + 2))
                #expect(isGreen(frame.left + frame.width - 2, frame.top + frame.height - 2))
                #expect(!isGreen(frame.left - 2, midY))
                #expect(!isGreen(midX, frame.top - 2))
            }
        }
    }

    @Test func spritePreviewFitsTheAuthoredSceneAndKeepsTheBackground() throws {
        _ = NSApplication.shared
        var document = HypeDocument.newDocument()
        let card = document.cards[0].id
        document.stack.deploymentTargets.layoutPolicy = .adaptive
        // A wide scene in a tall frame. Its blue sprite sits off center so
        // the test detects stretching, vertical flips and a missing scene.
        let sprite = HypeNodeSpec(position: PointSpec(x: 50, y: 25), size: SizeSpec(width: 18, height: 18))
        let scene = SceneSpec(size: SizeSpec(width: 200, height: 100), backgroundColor: "#FF0000", nodes: [sprite])
        var area = Part(partType: .spriteArea, cardId: card, left: 50, top: 60, width: 200, height: 260)
        area.setSpriteAreaSpec(SpriteAreaSpec(scene: scene, fallbackSize: scene.size))
        for name in ["iphone-17-portrait", "iphone-17-landscape", "ipad-pro-11-m5-portrait", "ipad-pro-11-m5-landscape"] {
            let profile = try #require(HypeDeviceProfileCatalog.profile(id: name))
            for transparent in [false, true] {
                area.transparentBackground = transparent
                document.parts = [area]
                let layout = LayoutResolver().resolve(document: document, profile: profile, cardId: card)
                let g = try #require(layout.geometries[area.id])
                let view = TargetPreviewCanvasView(document: document, cardId: card, profile: profile)
                let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
                let scale = min(g.width / 200, g.height / 100)
                let x = Int(g.left + g.width / 2 - 50 * scale)
                let y = Int(g.top + g.height / 2 - 25 * scale)
                let node = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                #expect(node.blueComponent > 0.8 && node.redComponent < 0.5)
                for sampleY in [Int(g.top + 4), Int(g.top + g.height / 2)] {
                    let pixel = try #require(bitmap.colorAt(x: x, y: sampleY)?.usingColorSpace(.sRGB))
                    #expect(pixel.redComponent > 0.9)
                    #expect(transparent ? pixel.greenComponent > 0.9 : pixel.greenComponent < 0.2, "transparent=\(transparent) at \(sampleY) got \(pixel)")
                }
            }
        }
    }

    @Test func adaptivePreviewShowsMultilineContentWithoutANativeEditor() throws {
        _ = NSApplication.shared
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        let card = doc.cards[0].id
        var field = Part(partType: .field, cardId: card, left: 40, top: 20, width: 240, height: 120)
        field.fillColor = "#FFFFFF"
        field.fontColor = "#000000"
        field.textContent = String(repeating: "A line of text that wraps. ", count: 40)
        let profile = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        for locked in [true, false] {
            field.lockText = locked
            doc.parts = [field]
            let layout = LayoutResolver().resolve(document: doc, profile: profile, cardId: card)
            let g = try #require(layout.geometries[field.id])
            let view = TargetPreviewCanvasView(document: doc, cardId: card, profile: profile)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            // Check ink on the first line and plain paper just below the field.
            func ink(at offset: Int) throws -> Int {
                var count = 0
                for y in (offset + 4)..<(offset + 26) {
                    for x in 10..<160 {
                        let color = try #require(bitmap.colorAt(x: Int(g.left) + x, y: Int(g.top) + y)?.usingColorSpace(.sRGB))
                        if color.redComponent < 0.6 && color.greenComponent < 0.6 && color.blueComponent < 0.6 {
                            count += 1
                        }
                    }
                }
                return count
            }
            #expect(try ink(at: 0) > 30)
            #expect(try ink(at: Int(g.height)) == 0)
        }
    }

    @Test func inertKeyboardPreviewUsesResolvedKeyPositions() throws {
        _ = NSApplication.shared
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        let card = doc.cards[0].id
        var keyboard = Part(partType: .pianoKeyboard, cardId: card, left: 96, top: 784, width: 664, height: 152)
        doc.addPart(keyboard)
        let profile = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        let layout = LayoutResolver().resolve(document: doc, profile: profile, cardId: card)
        let frame = try #require(layout.geometries[keyboard.id])
        keyboard.left = 0
        keyboard.top = 0
        keyboard.width = frame.width
        keyboard.height = frame.height
        let keys = MusicControlInteraction.keyboardLayout(for: keyboard)
        let renderer = ImageRenderer(content: TargetPreviewCanvasView(document: doc, cardId: card, profile: profile))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        #expect(keys.blackKeys.count > 4)
        for key in keys.blackKeys {
            let pixel = bitmap.colorAt(x: Int(frame.left + key.frame.midX), y: Int(frame.top + key.frame.midY))
            let color = try #require(pixel?.usingColorSpace(.sRGB))
            #expect(color.redComponent < 0.05 && color.greenComponent < 0.05 && color.blueComponent < 0.05)
        }
    }

    @Test func staticSecureFieldsMaskLockedAndEditableValues() throws {
        _ = NSApplication.shared
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        let card = doc.cards[0].id
        let profile = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        var field = Part(partType: .field, cardId: card, left: 30, top: 20, width: 120, height: 50)
        field.fieldStyle = .secure
        func render(_ value: String, locked: Bool) throws -> Data {
            field.lockText = locked
            field.textContent = value
            doc.parts = [field]
            let view = TargetPreviewCanvasView(document: doc, cardId: card, profile: profile)
            let image = try #require(ImageRenderer(content: view).cgImage)
            return try #require(image.dataProvider?.data) as Data
        }
        for locked in [true, false] {
            let sample = try render("llll", locked: locked)
            #expect(try render("WWWW", locked: locked) == sample)
            #expect(try render("", locked: locked) != sample)
        }
    }

    @Test func zoomPreservesAuthoredPointerCoordinates() async throws {
        _ = NSApplication.shared
        let size = CGSize(width: 402, height: 874)
        for zoom: CGFloat in [0.5, 1, 1.5] {
            let canvas = DeviceCanvas(size: size, zoom: zoom) { Color.white.frame(width: 402, height: 874) }
            let host = NSHostingView(rootView: canvas.frame(width: 780, height: 586))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 780, height: 586),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            window.orderBack(nil)
            defer { window.orderOut(nil) }
            func findScroll(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                for child in view.subviews {
                    if let scroll = findScroll(child) { return scroll }
                }
                return nil
            }
            host.layoutSubtreeIfNeeded()
            for _ in 0..<30 where findScroll(host)?.documentView == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            let scroll = try #require(findScroll(host))
            let target = try #require(scroll.documentView)
            #expect(target.frame.size == size)
            #expect(abs(scroll.magnification - zoom) < 0.001)
            let origin = target.convert(NSPoint.zero, to: nil)
            let input = NSPoint(x: origin.x + 80 * zoom, y: origin.y - 160 * zoom)
            let local = target.convert(input, from: nil)
            #expect(abs(local.x - 80) < 0.01 && abs(local.y - 160) < 0.01)
        }
    }
}
