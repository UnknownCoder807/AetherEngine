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
