/// One transport replacement per playback reader. The reader serializes calls under winCond.
/// A trickle may advance a few KB without actually restoring playback.
struct VODSessionRecovery {
    private var stalledFrontier: Int64?
    private(set) var used = false

    mutating func resetStreak() {
        stalledFrontier = nil
    }

    mutating func shouldReplaceSession(
        stalled: Bool, frontier: Int64, minimumProgress: Int64, status: Int, retryAfter: Double
    ) -> Bool {
        guard !used, stalled, frontier > 0, retryAfter == 0, status == 0 || status == 206 else {
            resetStreak()
            return false
        }
        guard let previous = stalledFrontier, frontier >= previous, frontier - previous < minimumProgress else {
            stalledFrontier = frontier
            return false
        }
        used = true
        return true
    }
}
