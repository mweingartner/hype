import Foundation
import Testing
@testable import HypeCore

@Suite("Adaptive drawings and fields")
struct AdaptiveArtworkTests {
    private func shape(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Part {
        Part(partType: .shape, left: x, top: y, width: w, height: h)
    }

    private func resolve(_ parts: [Part], _ id: String, constraints: [LayoutConstraint] = [],
                         policy: TargetLayoutPolicy = .adaptive) throws -> [CGRect] {
        let profile = try #require(HypeDeviceProfileCatalog.profile(id: id))
        let layout = LayoutResolver().resolve(parts: parts, constraints: constraints, profile: profile,
                                               sourceCanvasWidth: 800, sourceCanvasHeight: 600, policy: policy)
        return try parts.map { part in
            let g = try #require(layout.geometries[part.id])
            return CGRect(x: g.left, y: g.top, width: g.width, height: g.height)
        }
    }

    @Test(arguments: ["iphone-17-portrait", "iphone-17-landscape", "ipad-pro-11-m5-portrait", "ipad-pro-11-m5-landscape"])
    func nearbyShapesMoveTogetherWithoutScalingButtons(profile: String) throws {
        let parts = [shape(380, 156, 40, 40), shape(316, 204, 168, 108), shape(245, 294, 310, 164),
                     shape(318, 327, 168, 4), shape(375, 454, 50, 66), shape(336, 485, 128, 128),
                     Part(partType: .button, left: 56, top: 88, width: 112, height: 32),
                     Part(partType: .spriteArea, left: 616, top: 29, width: 480, height: 360)]
        let frames = try resolve(parts, profile)
        let scale = frames[0].width / 40
        #expect(scale > 0 && scale <= 1)
        for i in 0..<6 {
            let f = frames[i], p = parts[i]
            #expect(abs(f.width - p.width * scale) < 0.001)
            #expect(abs(f.height - p.height * scale) < 0.001)
            #expect(abs(f.minX - frames[0].minX - (p.left - 380) * scale) < 0.001)
            #expect(abs(f.minY - frames[0].minY - (p.top - 156) * scale) < 0.001)
            #expect(!f.intersects(frames[6]) && !f.intersects(frames[7]))
        }
        #expect(frames[6].width >= 44 && frames[6].height == 44)
        let reversed = try resolve(parts.reversed(), profile)
        #expect(Array(reversed.reversed()) == frames)
    }

    @Test func intentionalLayerBoundariesStayIndependent() throws {
        let profile = "iphone-17-portrait"
        let a = shape(100, 100, 90, 70)
        let b = shape(180, 150, 60, 50)
        var background = b, grouped = b, hidden = b
        background.backgroundId = UUID()
        grouped.groupId = UUID()
        hidden.visible = false
        for other in [background, grouped, hidden, shape(0, 150, 800, 10)] {
            let frames = try resolve([a, other], profile)
            #expect(frames[0].width == 90)
        }
        let pin = LayoutConstraint(sourcePartId: a.id, sourceEdge: .left, targetType: .canvas,
                                   targetEdge: .left, distance: 16)
        let pinned = try resolve([a, b], profile, constraints: [pin])
        #expect(pinned[0].minX == 16 && pinned[0].width == 90 && pinned[1].width == 60)
        let fixed = try resolve([a, b], profile, policy: .fixed)
        #expect(fixed[0].width == 90 && fixed[1].minX - fixed[0].minX == 80)
    }

    @Test func narrowParagraphCanUseAdditionalHeight() throws {
        var instructions = Part(partType: .field, left: 20, top: 12, width: 760, height: 90)
        instructions.textContent = String(repeating: "A paragraph of instructions. ", count: 11)
        instructions.lockText = true
        let button = Part(partType: .button, left: 20, top: 112, width: 140, height: 30)
        let phone = try resolve([instructions, button], "iphone-17-portrait")
        #expect(phone[0].height > 110 && phone[0].maxY < phone[1].minY)
        #expect(phone[1].height == 44)
        let tablet = try resolve([instructions, button], "ipad-pro-11-m5-portrait")
        #expect(tablet[0].height == 90)
        instructions.dontWrap = true
        let singleLine = try resolve([instructions, button], "iphone-17-portrait")
        #expect(singleLine[0].height == 90)
    }
}
