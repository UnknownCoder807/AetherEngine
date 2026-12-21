import Testing
@testable import AetherEngine

@Suite("Bounded VOD session recovery")
struct VODSessionRecoveryTests {
    private func replace(_ policy: inout VODSessionRecovery, at offset: Int64,
                         stalled: Bool = true, status: Int = 206, retryAfter: Double = 0) -> Bool {
        policy.shouldReplaceSession(stalled: stalled, frontier: offset, minimumProgress: 512 * 1024,
                                    status: status, retryAfter: retryAfter)
    }

    @Test("Only the second stalled range gets a short delivery check")
    func secondCheck() {
        var policy = VODSessionRecovery()
        func interval(_ received: Int64, status: Int = 206, retryAfter: Double = 0) -> Double {
            policy.checkInterval(normal: 20, minimumProgress: 512 * 1024, received: received,
                                 status: status, retryAfter: retryAfter)
        }
        #expect(interval(0) == 20)
        #expect(!replace(&policy, at: 493_330_432))
        #expect(interval(0, status: 0) == 5)
        #expect(interval(4096) == 5)
        #expect(interval(512 * 1024) == 20)
        #expect(interval(0, status: 429) == 20)
        #expect(interval(0, retryAfter: 10) == 20)
        #expect(replace(&policy, at: 493_334_528))
        #expect(interval(0) == 20)
    }

    @Test("A 4 KB trickle does not mask the second stall, and a seek cannot renew the budget")
    func trickle() {
        var policy = VODSessionRecovery()
        #expect(!replace(&policy, at: 493_330_432))
        #expect(replace(&policy, at: 493_334_528))
        policy.resetStreak()
        for _ in 0..<5 {
            #expect(!replace(&policy, at: 482_344_960, status: 0))
        }
    }

    @Test("Progress, planned refills and repositioning break a streak")
    func progress() {
        var policy = VODSessionRecovery()
        #expect(!replace(&policy, at: 1_000_000))
        #expect(!replace(&policy, at: 1_000_000 + 512 * 1024))
        #expect(!replace(&policy, at: 900_000))
        policy.resetStreak()
        #expect(!replace(&policy, at: 900_000))
        #expect(!replace(&policy, at: 900_000, stalled: false))
        #expect(!replace(&policy, at: 900_000, status: 0))
        #expect(replace(&policy, at: 900_000, status: 0))
    }

    @Test("Refusals and Retry-After stay on the ordinary ladder", arguments: [200, 401, 403, 404, 416, 429, 503, 509])
    func refusal(status: Int) {
        var policy = VODSessionRecovery()
        #expect(!replace(&policy, at: 100))
        #expect(!replace(&policy, at: 100, status: status))
        #expect(!replace(&policy, at: 100))
        #expect(!replace(&policy, at: 100, retryAfter: 10))
        #expect(!replace(&policy, at: 100))
    }
}
