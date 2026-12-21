/// One transport replacement per playback reader. The reader serializes calls under winCond.
/// A trickle may advance a few KB without actually restoring playback.
struct VODSessionRecovery {
    private var stalledFrontier: Int64?
    private(set) var used = false

    /// Give only the immediate successor of a stalled request an early
    /// check. A normal first request and the fresh session get full budgets.
    func checkInterval(normal: Double, minimumProgress: Int64, received: Int64,
                       status: Int, retryAfter: Double) -> Double {
        guard !used, stalledFrontier != nil, received < minimumProgress,
              retryAfter == 0, status == 0 || status == 206 else { return normal }
        return min(normal, 5)
    }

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
