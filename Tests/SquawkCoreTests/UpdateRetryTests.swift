import Testing

@testable import SquawkCore

@Suite struct UpdateRetryTests {
    @Test func firstFailureRetriesInMinutesNotTomorrow() {
        // 0.2.1 waited a full day after one failed check and never offered 0.3.0.
        #expect(UpdateRetry.delay(afterFailures: 1) == 5 * 60)
    }

    @Test func eachFurtherFailureWaitsTwiceAsLong() {
        #expect(UpdateRetry.delay(afterFailures: 2) == 10 * 60)
        #expect(UpdateRetry.delay(afterFailures: 3) == 20 * 60)
    }

    @Test func aLongOutageSettlesAtSixHoursSoTheDailyCheckStillLeads() {
        #expect(UpdateRetry.delay(afterFailures: 8) == 6 * 60 * 60)
        #expect(UpdateRetry.delay(afterFailures: 500) == 6 * 60 * 60)
    }
}
