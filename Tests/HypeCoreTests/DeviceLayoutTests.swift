import Foundation
import SwiftUI
import Testing
@testable import HypeCore

@Suite("Device layout")
struct DeviceLayoutTests {
    @Test func allPoliciesRespectSafeAreaAndPins() throws {
        let catalog = HypeDeviceProfileCatalog.standardProfiles
        #expect(Set(catalog.map(\.id)).count == catalog.count)
        let button = Part(partType: .button, name: "Save", left: 620, top: 540, width: 160, height: 44)
        let pins = [
            LayoutConstraint(sourcePartId: button.id, sourceEdge: .right, targetType: .canvas, targetEdge: .right, distance: -20),
            LayoutConstraint(sourcePartId: button.id, sourceEdge: .bottom, targetType: .canvas, targetEdge: .bottom, distance: -16)
        ]
        for profile in catalog {
            if profile.inputModel == .touch {
                #expect(profile.rotated?.rotated == profile)
                #expect(profile.rotated?.width == profile.height)
            }
            for policy in TargetLayoutPolicy.allCases {
                let result = LayoutResolver().resolve(parts: [button], constraints: pins, profile: profile,
                                                       sourceCanvasWidth: 800, sourceCanvasHeight: 600, policy: policy)
                let g = try #require(result.geometries[button.id])
                #expect(abs(g.left + g.width + 20 + profile.safeArea.right - Double(profile.width)) < 0.001)
                #expect(abs(g.top + g.height + 16 + profile.safeArea.bottom - Double(profile.height)) < 0.001)
                #expect(button.top == 540)
                if policy == .adaptive {
                    #expect(g.height >= HIGLayoutCatalog.metrics(for: profile).minimumHitHeight)
                    #expect(g.width == 160)
                }
            }
        }
    }

    @Test func fourDistinctProjectionsOnPhone() throws {
        let profile = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        #expect(profile.usableWidth == 402)
        #expect(profile.usableHeight == 778)
        let centered = Part(partType: .button, name: "Hello", left: 350, top: 290, width: 100, height: 20)
        func frame(_ policy: TargetLayoutPolicy) throws -> PartResolvedGeometry {
            let result = LayoutResolver().resolve(parts: [centered], constraints: [], profile: profile,
                                                   sourceCanvasWidth: 800, sourceCanvasHeight: 600, policy: policy)
            return try #require(result.geometries[centered.id])
        }
        let fixed = try frame(.fixed)
        #expect(fixed.left == 350 && fixed.top == 352 && fixed.width == 100)
        let fit = try frame(.scaleToFit)
        #expect(abs(fit.width - 50.25) < 0.001 && abs(fit.height - 10.05) < 0.001)
        let stretch = try frame(.stretchToFill)
        #expect(abs(stretch.width - 50.25) < 0.001 && abs(stretch.height - 25.93333) < 0.001)
        let adaptive = try frame(.adaptive)
        #expect(adaptive.width == 100 && adaptive.height == 44)
        #expect(adaptive.left == 151 && adaptive.top == 429)
        #expect(TargetLayoutPolicy.parse("Adaptive") == .adaptive)
    }

    @Test func standaloneMacDoesNotClaimEditorOnlyControls() throws {
        var doc = HypeDocument.newDocument(name: "Audio")
        doc.addPart(Part(partType: .audioRecorder, cardId: doc.cards[0].id, name: "Mic"))
        let report = try #require(StackDeploymentPlanner().validationReports(for: doc).first)
        #expect(report.issues.map(\.partName) == ["Mic"])
        #expect(PartAvailabilityCatalog.supports(.audioRecorder, across: [.macOS]))
    }
    @Test func creationAndEditingHaveDifferentResizeDefaults() throws {
        let phone = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        let empty = HypeDocument.newDocument()
        var draft = StackDesignDraft(stack: empty.stack)
        draft.select(phone)
        let created = draft.applying(to: empty)
        #expect(created.stack.width == 402 && created.stack.height == 778)
        #expect(created.stack.deploymentTargets.selectedPlatforms == [.iPhone])
        #expect(created.stack.deploymentTargets.layoutPolicy == .adaptive)
        #expect(created.stack.deploymentTargets.selectionPromptAcknowledged)
        #expect(empty.stack.width == 800 && empty.stack.height == 600)

        var existing = created
        existing.stack.width = 911
        let id = existing.cards[0].id
        existing.addPart(Part(partType: .button, cardId: id, left: 10, top: 20, width: 100, height: 50))
        var edit = StackDesignDraft(stack: existing.stack)
        edit.select(try #require(phone.rotated))
        edit.choosePolicy(.stretchToFill)
        let kept = edit.applying(to: existing)
        #expect(kept.stack.width == 911 && kept.parts[0].left == 10)
        #expect(StackDeploymentPlanner().plans(for: kept).first?.profile.id == "iphone-17-landscape")
        edit.resize = .canvas
        let resized = edit.applying(to: existing)
        #expect(resized.stack.width == 750 && resized.stack.height == 382)
        #expect(resized.parts[0].width == 100)
        edit.resize = .fit
        let scaled = edit.applying(to: existing)
        #expect(scaled.parts[0].width < 100 && scaled.parts[0].width == scaled.parts[0].height * 2)
        #expect(existing.stack.width == 911 && existing.parts[0].width == 100)
    }

    @Test func invalidCustomSizeAndMacOnly() {
        let doc = HypeDocument.newDocument()
        var draft = StackDesignDraft(stack: doc.stack)
        draft.select(draft.profile, custom: true)
        draft.widthText = "-1"
        draft.heightText = "700"
        #expect(!draft.isValid)
        #expect(!draft.applying(to: doc).stack.deploymentTargets.selectionPromptAcknowledged)
        draft.widthText = "1024"
        draft.additional.insert(.iPad)
        draft.choosePolicy(.scaleToFit)
        #expect(draft.effectivePolicy == .scaleToFit)
        draft.additional.remove(.iPad)
        let result = draft.applying(to: doc)
        #expect(result.stack.width == 1024 && result.stack.height == 700)
        #expect(result.stack.deploymentTargets.layoutPolicy == .fixed)
    }

    @Test func preferredSimulatorMatchesPreviewEvenWhenAnotherIsBooted() throws {
        let profile = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-landscape"))
        let devices = ["iPhone Air", "iPhone 17"].enumerated().map { index, name in
            HypeSimulatorDevice(name: name, udid: String(index), platform: .iPhone, runtimeIdentifier: "iOS",
                                runtimeName: "iOS", deviceTypeIdentifier: name, state: index == 0 ? "Booted" : "Shutdown")
        }
        let choice = HypeSimulatorRuntimeLauncher.preferredDevice(from: devices, for: .iPhone, matching: profile)
        #expect(choice?.udid == "1")
    }

    @Test func layoutIssuesReflectProjectedControls() throws {
        var doc = HypeDocument.newDocument()
        let phone = try #require(HypeDeviceProfileCatalog.profile(id: "iphone-17-portrait"))
        let id = doc.cards[0].id
        doc.addPart(Part(partType: .button, cardId: id, name: "Save", left: 600, top: 12, width: 160, height: 44))
        func issues() -> [HIGLayoutIssue] { HIGLayoutCatalog.issues(document: doc, cardId: id, profile: phone) }
        #expect(issues().contains { $0.message.contains("safe") })
        doc.stack.deploymentTargets.layoutPolicy = .scaleToFit
        #expect(issues().contains { $0.message.contains("hit area") })
        doc.stack.deploymentTargets.layoutPolicy = .adaptive
        #expect(!issues().contains { $0.severity == .error })
        doc.parts[0].visible = false
        #expect(issues().isEmpty)
    }
}
