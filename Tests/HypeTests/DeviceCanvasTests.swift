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
