import Testing

@testable import SquawkCore

@Suite struct FirstLaunchTests {
    @Test func aFreshInstallIsWelcomed() {
        // A tester saw only the crow in the menu bar and thought Squawk had not started.
        #expect(FirstLaunch.shouldWelcome(completed: nil, modelOnDisk: false))
    }

    @Test func updatingFromAVersionWithoutTheFlagIsNotWelcomed() {
        #expect(!FirstLaunch.shouldWelcome(completed: nil, modelOnDisk: true))
    }

    @Test func quittingBeforeGotItWelcomesAgainEvenWithTheModelDownloaded() {
        #expect(FirstLaunch.shouldWelcome(completed: false, modelOnDisk: true))
    }

    @Test func gotItIsFinal() {
        #expect(!FirstLaunch.shouldWelcome(completed: true, modelOnDisk: false))
        #expect(!FirstLaunch.shouldWelcome(completed: true, modelOnDisk: true))
    }
}
