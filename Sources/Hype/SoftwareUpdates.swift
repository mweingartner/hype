import Combine
import Sparkle
import SwiftUI

/// One session for every stack window. Sparkle owns the preferences and handles
/// normal AppKit termination, including cancelled quits and installation on quit.
@MainActor
final class SoftwareUpdates: ObservableObject {
    static let shared = SoftwareUpdates()

    private var controller: SPUStandardUpdaterController?
    @Published private(set) var canCheck = false
    @Published private(set) var automaticChecks = false
    @Published private(set) var automaticDownloads = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var startupError: String?

    func start() {
        guard controller == nil else { return }
        // SwiftPM tests and swift run have no installable application bundle.
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            startupError = "Open Hype.app to check for software updates."
            return
        }

        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
        )
        let updater = controller.updater
        do {
            try updater.start()
        } catch {
            startupError = error.localizedDescription
            return
        }
        self.controller = controller
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
        updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automaticChecks)
        updater.publisher(for: \.automaticallyDownloadsUpdates).assign(to: &$automaticDownloads)
        updater.publisher(for: \.lastUpdateCheckDate).assign(to: &$lastCheck)
    }

    func checkNow() {
        guard canCheck else { return }
        controller?.checkForUpdates(nil)
    }

    func setAutomaticChecks(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
    }

    func setAutomaticDownloads(_ enabled: Bool) {
        guard automaticChecks else { return }
        controller?.updater.automaticallyDownloadsUpdates = enabled
    }
}

struct CheckForUpdatesButton: View {
    @ObservedObject private var updates = SoftwareUpdates.shared

    var body: some View {
        Button("Check for Updates…", action: updates.checkNow)
            .disabled(!updates.canCheck)
    }
}

struct SoftwareUpdateSettings: View {
    @ObservedObject private var updates = SoftwareUpdates.shared

    var body: some View {
        Section("Software Updates") {
            LabeledContent("Hype", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Development")
            if let error = updates.startupError {
                Text(error).foregroundStyle(.secondary)
            } else {
                LabeledContent("Last checked", value: updates.lastCheck?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
                CheckForUpdatesButton()
            }
        }
        if updates.startupError == nil {
            Section {
                Toggle("Automatically check for updates", isOn: Binding(
                    get: { updates.automaticChecks }, set: updates.setAutomaticChecks
                ))
                Toggle("Download updates and install when Hype quits", isOn: Binding(
                    get: { updates.automaticChecks && updates.automaticDownloads },
                    set: updates.setAutomaticDownloads
                ))
                .disabled(!updates.automaticChecks)
            } footer: {
                Text(updates.automaticChecks
                    ? "Hype checks GitHub daily for new releases."
                    : "You can still check for updates from the Hype menu.")
            }
        }
    }
}
