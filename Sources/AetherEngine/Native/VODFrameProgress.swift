import Foundation

/// Watch the renderer's count of frames that have reached their presentation
/// time. A moving synchronizer alone says nothing about new pictures. The
/// count is an estimate, not proof that a pixel reached the screen.
struct VODFrameProgress {
    private var lastCount: Int?
    private var lastProgress: ContinuousClock.Instant?
    private var lastSample: ContinuousClock.Instant?

    mutating func stalled(presented: Int, active: Bool, now: ContinuousClock.Instant = .now) -> Bool {
        guard active, presented > 0 else {
            self = Self()
            return false
        }
        defer { lastSample = now }
        // The host samples at 4 Hz. A suspended process supplied no evidence.
        guard lastCount == presented, let lastSample, now - lastSample <= .seconds(1),
              let lastProgress else {
            lastCount = presented
            lastProgress = now
            return false
        }
        return now - lastProgress >= .seconds(2)
    }
}
