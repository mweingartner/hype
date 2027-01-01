import Foundation

/// One clock per live scene. A script's unit of motion is a simulation step,
/// independent of how often SpriteKit can present the result.
package struct SpriteFrameClock: Sendable {
    package static let interval: TimeInterval = 1.0 / 60
    static let maxSteps = 8
    private var lastTime: TimeInterval?
    private var balance: TimeInterval = 0

    package init() {}

    package mutating func advance(to time: TimeInterval, busy: Bool) -> Int {
        defer { lastTime = time.isFinite ? time : nil }
        guard let lastTime, time.isFinite, time >= lastTime, time - lastTime < 0.5 else {
            // First tick, a clock discontinuity or a suspended view.
            balance = 0
            return 0
        }
        balance += time - lastTime
        // Keep the fractional remainder, even when dropping excess work.
        let due = Int((balance + 1e-9) / Self.interval)
        let count = min(due, Self.maxSteps)
        balance -= Double(due) * Self.interval
        if busy {
            balance += Double(count) * Self.interval
            return 0
        }
        return count
    }
}
