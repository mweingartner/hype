import Foundation
import Testing
@testable import HypeCore

@Suite("Generated applications")
struct DeploymentLifecycleTests {
    @Test func openAndNavigateInOrder() async throws {
        var doc = HypeDocument.newDocument(name: "Startup")
        let first = doc.cards[0].id
        let next = doc.addCard(backgroundId: doc.cards[0].backgroundId)
        let log = Part(partType: .field, backgroundId: doc.cards[0].backgroundId, name: "Log")
        doc.addPart(log)
        doc.stack.script = "on openStack\n put \"stack\" into field \"Log\"\nend openStack"
        doc.cards[0].script = "on openCard\n put \" open\" after field \"Log\"\nend openCard\non closeCard\n put \" close\" after field \"Log\"\nend closeCard"
        doc.cards[1].script = "on openCard\n put \" next\" after field \"Log\"\nend openCard"
        let runtime = StackRuntime(document: doc, configuration: .init())
        let start = try await DeploymentLifecycle.start(runtime)
        #expect(start == first)
        let end = try await DeploymentLifecycle.navigate(runtime, from: first, to: next.id)
        #expect(end == next.id)
        let updated = await runtime.currentDocument()
        #expect(updated.part(byId: log.id)?.textContent == "stack open close next")
        #expect(doc.part(byId: log.id)?.textContent == "")
        await runtime.shutdown()
    }

    @Test func generatedShellStartsRuntimeOnEveryPlatform() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let doc = HypeDocument.newDocument(name: "123 Start", deploymentTargets: .automationDefault(selectedPlatforms: HypeTargetPlatform.allCases))
        let packages = try TargetRuntimePackageBuilder().buildPackages(for: doc, at: root)
        #expect(packages.map(\.manifest.platform) == HypeTargetPlatform.allCases)
        for package in packages {
            let shell = package.packageURL.appendingPathComponent("RuntimeShell")
            let source = try String(contentsOf: shell.appendingPathComponent("Sources/HypeRuntimeApp.swift"), encoding: .utf8)
            #expect(source.contains("try await DeploymentLifecycle.start(runtime)"))
            #expect(source.contains("try await DeploymentLifecycle.navigate("))
            let project = try String(contentsOf: shell.appendingPathComponent("HypeRuntimeApp.xcodeproj/project.pbxproj"), encoding: .utf8)
            #expect(project.contains("relativePath = HypeSource"))
            if package.manifest.platform == .macOS {
                #expect(project.contains("SDKROOT = macosx;"))
                #expect(project.contains("MACOSX_DEPLOYMENT_TARGET = 15.0;"))
                #expect(package.manifest.simulatorBuildScriptPath == nil)
            }
        }
    }

    // mpd enables these compile probes. No signing, device boot, installation
    // or accounts required. A source-string assertion cannot catch SDK drift.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HYPE_COMPILE_EXPORTS"] == "1"))
    func compileStandaloneApplications() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let doc = HypeDocument.newDocument(name: "Test Runtime", deploymentTargets: .automationDefault(selectedPlatforms: HypeTargetPlatform.allCases))
        for package in try TargetRuntimePackageBuilder().buildPackages(for: doc, at: root) {
            let platform = package.manifest.platform
            let destination: String
            switch platform {
            case .macOS: destination = "platform=macOS"
            case .iPhone, .iPad: destination = "generic/platform=iOS Simulator"
            case .tvOS: destination = "generic/platform=tvOS Simulator"
            }
            let shell = package.packageURL.appendingPathComponent("RuntimeShell")
            let scheme = try #require(package.manifest.appTargetName)
            let command = HypeSimulatorCommand(
                executableURL: URL(fileURLWithPath: "/usr/bin/xcrun"),
                arguments: ["xcodebuild", "-quiet", "-project", "HypeRuntimeApp.xcodeproj", "-scheme", scheme,
                            "-destination", destination, "-derivedDataPath", root.appendingPathComponent(platform.rawValue).path,
                            "CODE_SIGNING_ALLOWED=NO", "ONLY_ACTIVE_ARCH=YES", "build"],
                workingDirectory: shell)
            let result = try await HypeSimulatorProcessRunner().run(command)
            #expect(result.terminationStatus == 0, "\(platform): \(result.clippedOutput())")
        }
    }
}
