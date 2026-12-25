import Testing
import Foundation
@testable import AetherEngine

/// A 24/7 channel that sends its audio twice restarts its clock at every episode. The live reader
/// plays one copy and only stores the other (AE#1100). The stored copy can reach the restart first.
/// On the played copy's offset its packets went into the DVR ring a whole restart ahead, and the ring
/// evicted everything real as too old (report of 24 Dec 2026: a 26 h jump, 11 evictions, two freezes
/// and a reopen). Each stored track now finds the restart itself.
@Suite("A stored audio track crossing a clock restart")
struct StoredAudioTrackClockRestartTests {
    /// The report's numbers: the old episode ends near 1344 s, the new one starts near 95445 s.
    private static let restart = 94_100.0
    private static let videoStep = 1.0 / 24
    private static let audioStep = 0.021

    private struct Read {
        let stream: LiveTimelineFold.Stream
        let raw: Double
    }

    /// Video, the played audio and one stored copy, each crossing the restart when its own read
    /// position reaches it. A stream with a negative lead crosses that much earlier in the byte stream.
    private static func reads(storedLead: Double) -> [Read] {
        var out: [(order: Double, read: Read)] = []
        for (stream, step, lead) in [(LiveTimelineFold.Stream.video, videoStep, 0.0),
                                     (.audio, audioStep, 0.0),
                                     (.alternate(2), audioStep, storedLead)] {
            var t = 1_340.0
            while t < 1_350 {
                let order = t - lead
                out.append((order, Read(stream: stream, raw: t >= 1_344.4 ? t + restart : t)))
                t += step
            }
        }
        return out.sorted { $0.order < $1.order }.map(\.read)
    }

    private static func folded(_ reads: [Read]) -> [LiveTimelineFold.Stream: [Double]] {
        var fold = LiveTimelineFold()
        var out: [LiveTimelineFold.Stream: [Double]] = [:]
        for read in reads {
            fold.observe(read.stream, rawSeconds: read.raw)
            out[read.stream, default: []].append(read.raw - fold.offsetSeconds(for: read.stream))
        }
        return out
    }

    @Test("the stored copy never lands a restart ahead, whichever stream crosses first",
          arguments: [0.5, 0.0, -0.5])
    func storedCopyStaysOnTheTimeline(storedLead: Double) {
        let folded = Self.folded(Self.reads(storedLead: storedLead))
        let stored = folded[.alternate(2)] ?? []
        #expect(!stored.isEmpty)
        // Before the fix the first stored packets past the restart came out 94100 s ahead.
        #expect(stored.allSatisfy { $0 > 1_339 && $0 < 1_352 }, "stored copy left the timeline: \(stored.max() ?? 0)")
        for stream in [LiveTimelineFold.Stream.video, .audio] {
            #expect((folded[stream] ?? []).allSatisfy { $0 > 1_339 && $0 < 1_352 })
        }
    }

    @Test("once every stream has crossed, the stored copy is on the played streams' offset",
          arguments: [0.5, -0.5])
    func storedCopyEndsOnTheSharedOffset(storedLead: Double) {
        var fold = LiveTimelineFold()
        for read in Self.reads(storedLead: storedLead) { fold.observe(read.stream, rawSeconds: read.raw) }
        #expect(fold.offsetSeconds(for: .alternate(2)) == fold.offsetSeconds(for: .audio))
    }

    @Test("a jump on the stored copy alone does not move the played streams")
    func storedSpikeLeavesPlayedStreamsAlone() {
        var fold = LiveTimelineFold()
        for i in 0..<200 {
            let t = Double(i) * Self.audioStep
            fold.observe(.video, rawSeconds: t)
            fold.observe(.audio, rawSeconds: t)
            fold.observe(.alternate(2), rawSeconds: i >= 100 ? t + 500 : t)
        }
        #expect(fold.offsetSeconds(for: .video) == 0)
        #expect(fold.offsetSeconds(for: .audio) == 0)
        #expect(abs(fold.offsetSeconds(for: .alternate(2)) - 500) < 0.1)
    }

    @Test("a stored packet far ahead does not evict the played packets from the ring")
    func storedPacketDoesNotMoveTheRingEdge() throws {
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("stored-audio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        for advancesEdge in [false, true] {
            let ring = try PacketRingBuffer(windowSeconds: 1_800, scratch: scratch.appendingPathComponent("\(advancesEdge)"))
            defer { ring.close() }
            try FileManager.default.createDirectory(at: scratch.appendingPathComponent("\(advancesEdge)"),
                                                    withIntermediateDirectories: true)
            for second in 0..<60 {
                try ring.append(pts: Double(second), isKeyframe: true, isVideo: true, streamIndex: 0, bytes: Data([1]))
            }
            let before = ring.seqBounds.first
            try ring.append(pts: 60 + Self.restart, isKeyframe: false, isVideo: false, streamIndex: 2,
                            advancesEdge: advancesEdge, bytes: Data([2]))
            try ring.append(pts: 60, isKeyframe: true, isVideo: true, streamIndex: 0, bytes: Data([1]))
            // A played stream's packet still moves the edge and evicts, as before.
            #expect((ring.seqBounds.first == before) == !advancesEdge)
        }
    }
}
