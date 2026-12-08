// Whether to greet with the welcome window. A menu bar icon alone was so easy
// to miss that a tester thought Squawk had not started, but someone who
// already uses Squawk must never get it just because they updated.

public enum FirstLaunch {
    /// `completed` is the stored flag: nil before any launch that knew about
    /// it, false while the welcome is still to be dismissed, true after
    /// "Got it". `modelOnDisk` is whether the speech model was already
    /// downloaded before this launch, which only an earlier run does.
    public static func shouldWelcome(completed: Bool?, modelOnDisk: Bool) -> Bool {
        guard let completed else { return !modelOnDisk }
        return !completed
    }
}
