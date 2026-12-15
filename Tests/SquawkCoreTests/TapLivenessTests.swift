import Testing

@testable import SquawkCore

@Suite struct TapLivenessTests {
    @Test func aRunningEngineWithNoAudioPastTheGraceWindowIsSilent() {
        var liveness = TapLiveness()
        liveness.started(at: 10.0)
        #expect(!liveness.isSilent(at: 10.2))
        #expect(liveness.isSilent(at: 10.25))
    }

    @Test func oneBufferIsEnoughToCountAsLive() {
        var liveness = TapLiveness()
        liveness.started(at: 10.0)
        liveness.heard()
        #expect(!liveness.isSilent(at: 12.0))
    }

    @Test func aStoppedEngineIsNeverSilent() {
        var liveness = TapLiveness()
        #expect(!liveness.isSilent(at: 100.0))
        liveness.started(at: 10.0)
        liveness.stopped()
        #expect(!liveness.isSilent(at: 100.0))
    }

    @Test func restartingForgetsAudioHeardBefore() {
        var liveness = TapLiveness()
        liveness.started(at: 10.0)
        liveness.heard()
        liveness.started(at: 20.0)
        #expect(liveness.isSilent(at: 20.3))
    }
}
