// Tells whether a running audio engine is actually delivering audio. After the
// Mac sleeps, an engine built before the sleep can start without an error and
// still never call its tap, so every dictation comes back empty. The device
// sends a buffer every 20 ms or so once it is running; a quarter second with
// none means the engine is dead and has to be rebuilt.

import Foundation

public struct TapLiveness {
    /// How long a started engine may go without a single buffer.
    public static let grace: TimeInterval = 0.25

    private var startedAt: TimeInterval?
    private var buffers = 0

    public init() {}

    public mutating func started(at time: TimeInterval) {
        startedAt = time
        buffers = 0
    }

    /// Call for every buffer the tap receives.
    public mutating func heard() {
        buffers += 1
    }

    public mutating func stopped() {
        startedAt = nil
    }

    public func isSilent(at now: TimeInterval) -> Bool {
        guard let startedAt else { return false }
        return buffers == 0 && now - startedAt >= Self.grace
    }
}
