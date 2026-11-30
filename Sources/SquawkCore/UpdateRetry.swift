// How soon to try again after an update check fails. A failed check used to
// wait for the next daily one, so a single bad moment on the network could
// hide a release for a day, or for good if it kept landing on the bad moment.

import Foundation

public enum UpdateRetry {
    /// Five minutes after the first failure, doubling, never more than six hours.
    public static func delay(afterFailures failures: Int) -> TimeInterval {
        let first: TimeInterval = 5 * 60
        let ceiling: TimeInterval = 6 * 60 * 60
        let doublings = min(max(failures - 1, 0), 16)
        return min(first * pow(2, Double(doublings)), ceiling)
    }
}
