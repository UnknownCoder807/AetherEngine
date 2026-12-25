import Testing
@testable import AetherEngine

/// A 24/7 channel that sends its audio twice can drop one copy at an episode change. A session
/// playing the dropped copy kept its picture and had no sound until the viewer left (report of
/// 25 Dec 2026: 8 minutes). The reader now names the stored track that goes on.
@Suite("Live audio hand-over when the played track leaves the source")
struct LiveAudioHandOverTests {
    private static let step = 0.021

    /// Feeds `seconds` of packets, from `start`, of every stream in `streams`, interleaved.
    private static func feed(_ handOver: inout LiveAudioHandOver, streams: [Int32], from start: Double,
                             seconds: Double, playing: Int32) -> [Int32] {
        var asked: [Int32] = []
        var t = start
        while t < start + seconds {
            for stream in streams {
                if let next = handOver.observe(stream: stream, seconds: t, playing: playing) { asked.append(next) }
            }
            t += step
        }
        return asked
    }

    @Test("two copies that both arrive never hand over")
    func bothCopiesPlaying() {
        var handOver = LiveAudioHandOver(languages: [1: "eng", 2: "eng"])
        #expect(Self.feed(&handOver, streams: [1, 2], from: 0, seconds: 120, playing: 1).isEmpty)
    }

    @Test("the played copy stops: the other is named once, after 3 s of it")
    func playedCopyStops() {
        var handOver = LiveAudioHandOver(languages: [1: "eng", 2: "eng"])
        #expect(Self.feed(&handOver, streams: [1, 2], from: 0, seconds: 30, playing: 1).isEmpty)
        #expect(Self.feed(&handOver, streams: [2], from: 30, seconds: 2.9, playing: 1).isEmpty)
        #expect(Self.feed(&handOver, streams: [2], from: 32.9, seconds: 60, playing: 1) == [2])
    }

    @Test("a short gap in the played copy does not hand over")
    func shortGap() {
        var handOver = LiveAudioHandOver(languages: [1: "eng", 2: "eng"])
        var asked: [Int32] = []
        for burst in 0..<20 {
            let start = Double(burst) * 4
            asked += Self.feed(&handOver, streams: [2], from: start, seconds: 2.5, playing: 1)
            asked += Self.feed(&handOver, streams: [1, 2], from: start + 2.5, seconds: 1.5, playing: 1)
        }
        #expect(asked.isEmpty)
    }

    @Test("after the switch the new track is the played one, and the old one coming back changes nothing")
    func afterTheSwitch() {
        var handOver = LiveAudioHandOver(languages: [1: "eng", 2: "eng"])
        #expect(Self.feed(&handOver, streams: [2], from: 0, seconds: 10, playing: 1) == [2])
        #expect(Self.feed(&handOver, streams: [1, 2], from: 10, seconds: 60, playing: 2).isEmpty)
    }

    @Test("a copy in the played language is preferred to another language that is also arriving")
    func sameLanguageFirst() {
        var handOver = LiveAudioHandOver(languages: [1: "eng", 2: "spa", 3: "eng"])
        #expect(Self.feed(&handOver, streams: [2, 3], from: 0, seconds: 10, playing: 1) == [3])
    }

    @Test("with only another language left, that one is named: sound beats silence")
    func otherLanguageWhenAlone() {
        var handOver = LiveAudioHandOver(languages: [1: "eng", 2: "spa"])
        #expect(Self.feed(&handOver, streams: [2], from: 0, seconds: 10, playing: 1) == [2])
    }

    @Test("no audio being played names nothing")
    func nothingPlayed() {
        var handOver = LiveAudioHandOver()
        #expect(Self.feed(&handOver, streams: [2], from: 0, seconds: 10, playing: -1).isEmpty)
    }

    @Test("the Apple player path: a track that played beside the bound one waits for 3 s of silence")
    func nativeFollowWaitsForATrackThatPlayedBeside() {
        #expect(HLSSegmentProducer.audioFollowWaitsForLongSilence(packetsBesideBound: 48, boundSilentSeconds: 1.5))
        #expect(!HLSSegmentProducer.audioFollowWaitsForLongSilence(packetsBesideBound: 48, boundSilentSeconds: 3))
        // An ad's audio, which only appears at the seam, is still followed at once.
        #expect(!HLSSegmentProducer.audioFollowWaitsForLongSilence(packetsBesideBound: 0, boundSilentSeconds: 0.2))
    }
}
