import Foundation

/// Lifecycle for standalone shells. Card IDs and handler effects always come
/// from the runtime actor, never a stale copy of the initial stack.
public enum DeploymentLifecycle {
    public enum Failure: LocalizedError {
        case missingCard, redirectLoop
        public var errorDescription: String? {
            switch self {
            case .missingCard: "The stack has no available card."
            case .redirectLoop: "Card handlers kept redirecting. Check the openCard scripts."
            }
        }
    }

    public static func start(_ runtime: StackRuntime, initialCardId: UUID? = nil) async throws -> UUID {
        let document = await runtime.currentDocument()
        guard let first = initialCardId ?? document.sortedCards.first?.id,
              document.cards.contains(where: { $0.id == first }) else { throw Failure.missingCard }
        let target = try await send("openStack", to: document.stack.id, card: first, runtime: runtime)
        return try await navigate(runtime, from: nil, to: target ?? first)
    }

    public static func navigate(_ runtime: StackRuntime, from previous: UUID?, to destination: UUID) async throws -> UUID {
        var departing = previous
        var arriving = destination
        for _ in 0..<32 {
            let document = await runtime.currentDocument()
            guard let card = document.cards.first(where: { $0.id == arriving }) else { throw Failure.missingCard }
            if arriving == departing { return arriving }
            let old = document.cards.first { $0.id == departing }
            if let old {
                _ = try await send("closeCard", to: old.id, card: old.id, runtime: runtime)
                if old.backgroundId != card.backgroundId {
                    _ = try await send("closeBackground", to: old.backgroundId, card: old.id, runtime: runtime)
                }
            }
            if old?.backgroundId != card.backgroundId {
                _ = try await send("openBackground", to: card.backgroundId, card: arriving, runtime: runtime)
            }
            guard let next = try await send("openCard", to: arriving, card: arriving, runtime: runtime),
                  next != arriving else { return arriving }
            departing = arriving
            arriving = next
        }
        throw Failure.redirectLoop
    }

    private static func send(_ name: String, to target: UUID, card: UUID, runtime: StackRuntime) async throws -> UUID? {
        let result = await runtime.dispatchAndWait(name, params: [], targetId: target, currentCardId: card)
        if let error = result.error { throw error }
        return result.navigationTarget
    }
}
