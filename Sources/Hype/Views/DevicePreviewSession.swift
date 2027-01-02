import HypeCore
import SwiftUI

/// One disposable playback per window. Never register the runtime under the
/// author's stack ID or send its document, errors or navigation to the editor.
@MainActor @Observable
final class DevicePreviewSession {
    private(set) var document: HypeDocument {
        didSet {
            // Keep window navigation in sync with scripts without making
            // the entire editor observe every sprite frame.
            if !oldValue.cards.elementsEqual(document.cards, by: {
                $0.id == $1.id && $0.name == $1.name && $0.sortKey == $1.sortKey
            }) {
                sortedCards = document.sortedCards
            }
        }
    }
    private(set) var sortedCards: [Card]
    private(set) var cardId: UUID
    private(set) var ready = false
    private(set) var failure: String?
    private var started = false
    private var stopped = false
    private var navigating = false
    private let runtime: StackRuntime
    let system = AppKitSystemProvider()

    init(document source: HypeDocument, cardId: UUID, dialogs: any DialogProvider) {
        let copy = StackDeploymentPlanner().runtimeDocument(forDeployment: source)
        self.sortedCards = copy.sortedCards
        self.document = copy
        self.cardId = cardId
        let configuration = StackRuntimeConfiguration(
            dialogProvider: dialogs, systemProvider: system,
            approvalPrompter: AppKitNetworkPermissionPrompter(stackName: copy.stack.name)
        )
        runtime = StackRuntime(document: copy, configuration: configuration, notificationCenter: NotificationCenter())
    }

    func start() async {
        guard !started, !stopped else { return }
        started = true
        do {
            let initial = try await DeploymentLifecycle.start(runtime, initialCardId: cardId)
            let snapshot = await runtime.currentDocument()
            guard !stopped else { return }
            document = snapshot
            cardId = initial
            ready = true
        } catch { fail(error) }
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        ready = false
        Task { [runtime] in
            await runtime.cancelRunningScripts()
            await runtime.shutdown()
        }
    }

    private func fail(_ error: Error) {
        guard !stopped else { return }
        failure = (error as? ScriptError)?.message ?? error.localizedDescription
        stop()
    }

    func navigate(_ direction: NavigationDirection) async {
        guard let destination = CardNavigator.navigate(
            direction: direction, currentCardId: cardId, document: document
        ) else { return }
        await navigate(to: destination)
    }

    private func navigate(to destination: UUID) async {
        guard ready, !navigating else { return }
        navigating = true
        defer { navigating = false }
        do {
            let next = try await DeploymentLifecycle.navigate(runtime, from: cardId, to: destination)
            let snapshot = await runtime.currentDocument()
            guard !stopped else { return }
            document = snapshot
            cardId = next
        } catch { fail(error) }
    }

    func interact(with part: Part, on card: UUID, edit: Bool, message: String?) async {
        guard ready, !navigating, card == cardId else { return }
        if edit { await runtime.updatePlaybackPart(part) }
        guard let message else {
            await refresh(card)
            return
        }
        guard ready, card == cardId else { return }
        let result = await runtime.dispatchAndWait(message, params: [], targetId: part.id, currentCardId: card)
        await apply(result, on: card)
    }

    func send(_ event: TargetSpriteEvent) async -> Bool {
        guard ready, event.cardId == cardId else { return false }
        guard !navigating else { return true }
        guard let result = await event.dispatch(in: runtime) else { return false }
        if result.error != nil || result.modifiedDocument != nil || result.navigationTarget != nil {
            await apply(result, on: event.cardId)
        }
        return ready && cardId == event.cardId
    }

    private func apply(_ result: ExecutionResult, on card: UUID) async {
        guard ready, card == cardId else { return }
        if let error = result.error { fail(error) }
        else if let target = result.navigationTarget { await navigate(to: target) }
        else { await refresh(card) }
    }

    private func refresh(_ card: UUID) async {
        let snapshot = await runtime.currentDocument()
        guard ready, !navigating, card == cardId else { return }
        document = snapshot
    }
}

struct DevicePlaybackViewport: View {
    let session: DevicePreviewSession
    let profile: HypeDeviceProfile
    let zoom: CGFloat

    var body: some View {
        Group {
            if let failure = session.failure {
                ContentUnavailableView("Playback stopped", systemImage: "exclamationmark.triangle",
                                       description: Text(failure))
            } else if session.ready {
                let size = CGSize(width: profile.width, height: profile.height)
                DeviceCanvas(size: size, zoom: zoom) {
                    PlaybackCard(session: session, profile: profile)
                        .frame(width: size.width, height: size.height)
                }
            } else {
                ProgressView("Starting preview…")
            }
        }
        .task { await session.start() }
    }
}

/// Only the hosted card observes the per-frame document. Keeping the same
/// host through rotation preserves focus, native controls and SKScene identity.
private struct PlaybackCard: View {
    let session: DevicePreviewSession
    let profile: HypeDeviceProfile

    var body: some View {
        let card = session.cardId
        TargetCardSurface(
            document: session.document, cardId: card, profile: profile, systemProvider: session.system,
            onPartChanged: { part, message in
                await session.interact(with: part, on: card, edit: true, message: message)
            },
            onSpriteEvent: { event in await session.send(event) },
            onMouseUp: { part in
                await session.interact(with: part, on: card, edit: false, message: "mouseUp")
            }
        )
    }
}
