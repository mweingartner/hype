import Foundation
import Testing
@testable import HypeCore

@Suite("Adaptive spacing")
struct AdaptiveSpacingTests {
    private func button(_ x: Double, _ y: Double, _ width: Double = 160, _ height: Double = 48) -> Part {
        Part(partType: .button, left: x, top: y, width: width, height: height)
    }

    private func project(_ parts: [Part], width: Int, height: Int,
                         constraints: [LayoutConstraint] = [], policy: TargetLayoutPolicy = .adaptive) throws -> [CGRect] {
        var device = HypeDeviceProfileCatalog.defaultProfile(for: .iPhone)
        device.width = width
        device.height = height
        device.safeArea = .init()
        let layout = LayoutResolver().resolve(parts: parts, constraints: constraints, profile: device,
                                              sourceCanvasWidth: 800, sourceCanvasHeight: 600, policy: policy)
        return try parts.map { part in
            let g = try #require(layout.geometries[part.id])
            return CGRect(x: g.left, y: g.top, width: g.width, height: g.height)
        }
    }

    @Test func landscapeExampleKeepsTheStripeAndClearsTheArtwork() throws {
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        let card = doc.cards[0]
        let square = Part(partType: .shape, cardId: card.id, left: 20, top: 20, width: 100, height: 100)
        let stripe = Part(partType: .shape, backgroundId: card.backgroundId, left: 0, top: 60, width: 800, height: 20)
        var ready = button(40, 180, 220, 60)
        ready.cardId = card.id
        var save = button(620, 540, 160, 44)
        save.cardId = card.id
        for part in [stripe, square, ready, save] { doc.addPart(part) }
        doc.constraints = [
            .init(sourcePartId: save.id, sourceEdge: .right, targetType: .canvas, targetEdge: .right, distance: -20),
            .init(sourcePartId: save.id, sourceEdge: .bottom, targetType: .canvas, targetEdge: .bottom, distance: -16)
        ]
        let device = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-landscape"))
        let frames = LayoutResolver().resolve(document: doc, profile: device, cardId: card.id).geometries
        let art = try #require(frames[square.id])
        let action = try #require(frames[ready.id])
        let footer = try #require(frames[save.id])
        #expect(abs(action.top - art.top - art.height - 12) < 0.01)
        #expect(action.width == 220 && action.height == 60)
        #expect(abs(art.top - 11.28) < 0.01)
        #expect(frames[stripe.id]?.width == 750)
        #expect(footer.left + footer.width == 792 && footer.top + footer.height == 366)
        #expect(doc.part(byId: ready.id)?.top == 180)
    }

    @Test func usesSlackBeforeResizingAndKeepsReadingOrder() throws {
        let parts = [button(48, 60), button(226, 60), button(404, 60)]
        let frames = try project(parts, width: 540, height: 600)
        #expect(frames.allSatisfy { $0.width == 160 && $0.minY == 60 })
        #expect(frames[1].minX - frames[0].maxX >= 11.99)
        #expect(frames[2].minX - frames[1].maxX >= 11.99)
        #expect(frames[2].maxX <= 540)
        let reversed = try project(parts.reversed(), width: 540, height: 600)
        #expect(Array(reversed.reversed()) == frames)
    }

    @Test func crowdedRowSharesWidthAndRespectsOppositePins() throws {
        let parts = [button(16, 60, 230), button(280, 60, 230), button(554, 60, 230)]
        let pins = [
            LayoutConstraint(sourcePartId: parts[0].id, sourceEdge: .left, targetType: .canvas, targetEdge: .left, distance: 16),
            LayoutConstraint(sourcePartId: parts[2].id, sourceEdge: .right, targetType: .canvas, targetEdge: .right, distance: -16)
        ]
        let frames = try project(parts, width: 402, height: 600, constraints: pins)
        #expect(frames.first?.minX == 16 && frames.last?.maxX == 386)
        #expect(frames.allSatisfy { $0.width >= 44 && $0.height == 48 && $0.minY == 60 })
        #expect(frames[0].maxX + 11.99 <= frames[1].minX && frames[1].maxX + 11.99 <= frames[2].minX)
        #expect(abs(frames[0].width - frames[2].width) < 0.01)
    }

    @Test func intentionalLayersAndHiddenPartsDoNotTriggerReflow() throws {
        var hidden = button(250, 150)
        hidden.visible = false
        let parts = [button(40, 150), button(55, 160), hidden]
        let frames = try project(parts, width: 270, height: 320)
        for (part, frame) in zip(parts, frames) {
            let alone = try project([part], width: 270, height: 320)
            #expect(frame == alone[0])
        }
        #expect(frames[0].intersects(frames[1]))
    }

    @Test func linkedPartsKeepTheirRelationshipAndFreeNeighborMoves() throws {
        let parts = [button(20, 32), button(192, 32), button(480, 32, 80)]
        let link = LayoutConstraint(sourcePartId: parts[1].id, sourceEdge: .left, targetType: .part,
                                    targetPartId: parts[0].id, targetEdge: .right, distance: 12)
        let frames = try project(parts, width: 450, height: 600, constraints: [link])
        #expect(abs(frames[1].minX - frames[0].maxX - 12) < 0.01)
        #expect(frames[1].maxX <= frames[2].minX && frames[2].maxX <= 450)
    }

    @Test func narrowScreenCanBreakARowRatherThanLoseTapTargets() throws {
        let frames = try project([button(20, 20), button(230, 20), button(450, 20)], width: 86, height: 320)
        #expect(frames.allSatisfy { $0.width >= 44 && $0.height >= 44 && $0.minY >= 0 && $0.maxY <= 320 })
        #expect(frames[0].maxY <= frames[1].minY && frames[1].maxY <= frames[2].minY)
    }

    @Test func infeasiblePinsExplainTheConflictWithoutMovingEitherControl() throws {
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        let id = doc.cards[0].id
        for (x, name) in [(10.0, "North"), (420.0, "South")] {
            let p = Part(partType: .button, cardId: id, name: name, left: x, top: 20, width: 160, height: 44)
            doc.addPart(p)
            for edge in [ConstraintEdge.left, .top] {
                doc.constraints.append(.init(sourcePartId: p.id, sourceEdge: edge, targetType: .canvas,
                                             targetEdge: edge, distance: 20))
            }
        }
        let device = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        let result = LayoutResolver().resolve(document: doc, profile: device, cardId: id)
        #expect(result.geometries.values.allSatisfy { $0.left == 20 && $0.top == 82 && $0.width == 160 })
        let issues = HIGLayoutCatalog.issues(document: doc, cardId: id, profile: device)
        #expect(issues.contains { $0.partName.contains("North") && $0.partName.contains("South") && $0.message.contains("overlap") })
    }

    @Test func wideToolbarWrapsIntoBalancedLinesWithoutCoveringTheNextRow() throws {
        let parts = (0..<8).map { button(Double($0 * 96), 40, 88) }
        let frames = try project(parts.reversed(), width: 240, height: 200).reversed()
        let f = Array(frames)
        #expect(f[0].minY == f[3].minY && f[4].minY == f[7].minY)
        #expect(f[3].maxY < f[4].minY && f[0].minX == f[4].minX)
        #expect(f.allSatisfy { $0.width >= 44 && $0.height == 48 && $0.minX >= 0 && $0.maxX <= 240 })
        for i in [0, 1, 2, 4, 5, 6] { #expect(f[i].maxX <= f[i + 1].minX) }
    }

    @Test func gridFitsWheneverTheMinimumCellsFit() throws {
        var parts: [Part] = []
        for row in 0..<3 {
            for column in 0..<4 {
                parts.append(button(Double(column * 200 + 10), Double(row * 180 + 20), 170, 90))
            }
        }
        for width in [106, 137, 262, 350, 402, 620, 800] {
            for height in [100, 140, 200, 370, 600] where (width / 44) * (height / 44) >= parts.count {
                let frames = try project(parts, width: width, height: height)
                for (i, frame) in frames.enumerated() {
                    if i > 0 {
                        let previous = frames[i - 1]
                        #expect(frame.minY > previous.minY || (frame.minY == previous.minY && frame.minX > previous.minX))
                    }
                    #expect(frame.minX >= -0.001 && frame.minY >= -0.001)
                    #expect(frame.maxX <= Double(width) + 0.001 && frame.maxY <= Double(height) + 0.001)
                    #expect(frame.width >= 43.999 && frame.height >= 43.999)
                    for other in frames.dropFirst(i + 1) {
                        let r = frame.intersection(other)
                        #expect(r.width < 0.001 || r.height < 0.001)
                    }
                }
            }
        }
    }

    @Test func onlyAdaptiveAvoidsOverlapAndWideLayoutsRetainOriginalFrames() throws {
        let parts = [button(40, 20), button(216, 20), button(392, 20)]
        let source = try project(parts, width: 800, height: 600)
        #expect(source == parts.map { CGRect(x: $0.left, y: $0.top, width: $0.width, height: $0.height) })
        for policy in [TargetLayoutPolicy.fixed, .scaleToFit, .stretchToFill] {
            for (p, frame) in zip(parts, try project(parts, width: 250, height: 480, policy: policy)) {
                let alone = try project([p], width: 250, height: 480, policy: policy)
                #expect(frame == alone[0])
            }
        }
    }

    @Test func diagonalNeighborsSeparateAlongTheShorterAxis() throws {
        let parts = [button(50, 10, 180, 50), button(240, 84, 180, 50)]
        let frames = try project(parts, width: 380, height: 386)
        let second = try project([parts[1]], width: 380, height: 386)
        #expect(frames[0].maxY + 11.99 <= frames[1].minY)
        #expect(frames[1].minX == second[0].minX)
    }

    @Test func unresolvableArtworkConflictNamesBothPartsAndIgnoresHiddenParts() throws {
        var doc = HypeDocument.newDocument()
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        let id = doc.cards[0].id
        let art = Part(partType: .shape, cardId: id, name: "Logo", left: 10, top: 20, width: 180, height: 120)
        let button = Part(partType: .button, cardId: id, name: "Play", left: 10, top: 160, width: 90, height: 50)
        for p in [art, button] {
            doc.addPart(p)
            for edge in [ConstraintEdge.left, .top] {
                doc.constraints.append(.init(sourcePartId: p.id, sourceEdge: edge,
                                             targetType: .canvas, targetEdge: edge, distance: 20))
            }
        }
        let device = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        func conflicts() -> [HIGLayoutIssue] {
            HIGLayoutCatalog.issues(document: doc, cardId: id, profile: device).filter { $0.message.contains("overlap") }
        }
        #expect(conflicts().count == 1)
        #expect(conflicts().first?.partName == "Logo / Play")
        let index = try #require(doc.parts.firstIndex { $0.id == art.id })
        doc.parts[index].visible = false
        #expect(conflicts().isEmpty)
    }
}
