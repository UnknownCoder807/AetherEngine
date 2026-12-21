import Testing
@testable import AetherEngine

@Suite("Software VOD frame progress")
struct VODFrameProgressTests {
    @Test("The renderer can dry up while audio is playing, and one new picture clears the stall")
    func frameStarvation() {
        var progress = VODFrameProgress()
        let start = ContinuousClock.now
        for tick in 0...12 {
            let frozen = progress.stalled(presented: 41, active: true, now: start + .milliseconds(250 * tick))
            #expect(frozen == (tick >= 8))
        }
        let stalled = progress.stalled(presented: 42, active: true, now: start + .milliseconds(3250))
        #expect(!stalled)
    }

    @Test("Startup, pause, seek, tail and timer gaps cannot inherit a freeze")
    func discontinuity() {
        var progress = VODFrameProgress()
        let start = ContinuousClock.now
        for tick in 0...3 {
            let stalled = progress.stalled(presented: 0, active: true, now: start + .seconds(tick))
            #expect(!stalled)
        }
        for tick in 4...10 {
            let stalled = progress.stalled(presented: 12, active: tick % 3 != 0, now: start + .seconds(tick))
            #expect(!stalled)
        }
        let stalled = progress.stalled(presented: 12, active: true, now: start + .seconds(30))
        #expect(!stalled)
    }
}
