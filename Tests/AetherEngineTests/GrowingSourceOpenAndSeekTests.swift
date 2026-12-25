import Testing
import Foundation
@testable import AetherEngine

/// Snappier: a recording still being written. A read that plays forward waits at the end for
/// more bytes. The duration pass at open and a timestamp seek also read the end, and must not
/// wait there (report of 23 Dec 2026: each skip sat 2 to 6 s on the last byte with no picture,
/// and the host opened the file again for every skip past the length it had at open).
@Suite("Growing sources: open and seek do not wait at the end", .offCooperativePool)
struct GrowingSourceOpenAndSeekTests {
    private static let initialSize: Int64 = 1024 * 1024
    private static let grownSize: Int64 = 2 * 1024 * 1024

    private func read(_ reader: AVIOReader, upTo target: Int64) -> Int64 {
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64 * 1024)
        defer { buf.deallocate() }
        var total: Int64 = 0
        while total < target {
            let n = reader.read(into: buf, size: Int32(min(64 * 1024, target - total)))
            if n <= 0 { break }
            total += Int64(n)
        }
        return total
    }

    private func readOnce(_ reader: AVIOReader) -> Int32 {
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64 * 1024)
        defer { buf.deallocate() }
        return reader.read(into: buf, size: 64 * 1024)
    }

    @Test("a held reader answers the end at once, and waits for growth again once released",
          .timeLimit(.minutes(1)), arguments: [true, false])
    func heldReaderDoesNotWaitAtTheEnd(prefetch: Bool) throws {
        let origin = try #require(ThrottledOriginServer(totalSize: Self.initialSize, throttleUs: 0))
        defer { origin.stop() }
        let reader = AVIOReader(url: URL(string: "http://127.0.0.1:\(origin.port)/recording.ts")!,
                                chunkSize: 256 * 1024, prefetchEnabled: prefetch,
                                sourceOpenPolicy: SourceOpenPolicy(growingUntil: Date().addingTimeInterval(30)))
        defer { reader.markClosed(); reader.close() }
        try reader.open()
        #expect(read(reader, upTo: Self.initialSize) == Self.initialSize)
        #expect(reader.growingSourceSize == Self.initialSize)

        // What the duration pass and a timestamp seek do: read at the end. The file has not
        // grown and will not for 30 s, so anything but an immediate end is the wait.
        reader.holdGrowthWait()
        let started = Date()
        let atEnd = readOnce(reader)
        let waited = Date().timeIntervalSince(started)
        reader.releaseGrowthWait()
        #expect(atEnd == FFmpegErr.eof)
        #expect(waited < 0.5, "a held read waited \(waited) s at the end")

        // Playback reading forward still waits, and reads on when the file grows.
        Thread.detachNewThread {
            Thread.sleep(forTimeInterval: 0.5)
            origin.setTotalSize(Self.grownSize)
        }
        #expect(read(reader, upTo: Self.grownSize - Self.initialSize) == Self.grownSize - Self.initialSize)
        #expect(reader.growingSourceSize == Self.grownSize)
    }

    @Test("an ordinary file reports no growing size")
    func ordinaryFileHasNoGrowingSize() throws {
        let origin = try #require(ThrottledOriginServer(totalSize: Self.initialSize, throttleUs: 0))
        defer { origin.stop() }
        let reader = AVIOReader(url: URL(string: "http://127.0.0.1:\(origin.port)/film.ts")!,
                                chunkSize: 256 * 1024, prefetchEnabled: false)
        defer { reader.markClosed(); reader.close() }
        try reader.open()
        #expect(reader.growingSourceSize == nil)
    }

    @Test("the length of a growing file follows its size")
    func lengthFollowsSize() {
        // 3835 s in 2.474 GB at open, 2.842 GB ten minutes later: the report's two sessions.
        let grown = Demuxer.growingDuration(atOpen: 3835.7, openSize: 2_474_127_188, size: 2_841_693_884)
        #expect(grown.map { abs($0 - 4405.5) < 1 } == true)
        #expect(Demuxer.growingDuration(atOpen: 3835.7, openSize: 2_474_127_188, size: 2_474_127_188) == nil)
        #expect(Demuxer.growingDuration(atOpen: 0, openSize: 1_000, size: 2_000) == nil)
        #expect(Demuxer.growingDuration(atOpen: 60, openSize: 0, size: 2_000) == nil)
    }
}
