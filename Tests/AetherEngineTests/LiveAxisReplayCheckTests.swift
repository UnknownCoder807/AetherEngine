import Foundation
import Testing
@testable import AetherEngine

struct LiveAxisReplayCheckTests {
    private func video(_ frame: Int, dts: Int64) -> LivePacketReplayGuard.Signature {
        .init(stream: .video, dts: dts, pts: dts, payload: Data([UInt8(frame)]))
    }

    @Test("A renumbered run matches inside the old timeline even with interleaved audio")
    func renumberedReplay() {
        var guardState = LivePacketReplayGuard()
        for index in 0..<30 {
            let stamp = Int64(100_000_000 + index * 3600)
            guardState.record(video(index, dts: stamp), sourceSeconds: Double(stamp) / 90_000)
        }
        var check = LiveAxisReplayCheck()
        check.begin(history: guardState.videoHistory())
        guardState.reset()
        for index in 0..<8 {
            let stamp = HLSSegmentProducer.mpegTSWrapTicks + Int64(index * 3600)
            let audio = LivePacketReplayGuard.Signature(stream: .audio, dts: stamp, pts: stamp, payload: Data([0]))
            let audioMatch = check.confirmsReplay(audio)
            #expect(!audioMatch)
            let matched = check.confirmsReplay(video(index + 5, dts: stamp))
            #expect(matched == (index == 7))
        }
    }

    @Test("A common opening picture, shuffled frames or black screen cannot prove replay")
    func ambiguousResets() {
        for frames in [[0, 1, 2, 3, 8, 9, 10, 11], [0, 1, 2, 3, 5, 4, 6, 7], [0, 1, 2, 1, 3, 1, 4, 1], Array(repeating: 0, count: 8)] {
            var check = LiveAxisReplayCheck()
            let history = Array(0..<8) + [0, 1, 2, 1, 3, 1, 4, 1] + Array(repeating: 0, count: 8)
            check.begin(history: history.map { video($0, dts: 0).digest })
            for frame in frames + Array(0..<8) {
                let matched = check.confirmsReplay(video(frame, dts: HLSSegmentProducer.mpegTSWrapTicks))
                #expect(!matched)
            }
        }
    }
}
