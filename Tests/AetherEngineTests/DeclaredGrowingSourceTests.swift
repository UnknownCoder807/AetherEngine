import Testing
import Foundation
@testable import AetherEngine

/// Snappier: catch-up of a programme still on air. The provider's archive grows as the programme
/// airs and marks nothing on its answers, so the host declares the file growing until the
/// programme's end (`SourceOpenPolicy.growingUntil`). The reader then reads on past the size it
/// had at open, in the same session, instead of ending there (1 Dec 2026 report: each end was a
/// new source and a black frame).
@Suite("Declared growing sources read on", .offCooperativePool)
struct DeclaredGrowingSourceTests {
    private static let initialSize: Int64 = 1024 * 1024
    private static let grownSize: Int64 = 2 * 1024 * 1024

    private func drain(_ reader: AVIOReader) -> (bytes: Int64, last: Int32) {
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64 * 1024)
        defer { buf.deallocate() }
        var total: Int64 = 0
        while true {
            let n = reader.read(into: buf, size: 64 * 1024)
            if n <= 0 { return (total, n) }
            total += Int64(n)
        }
    }

    private func readAll(growingUntil: Date?, prefetch: Bool) throws -> (bytes: Int64, last: Int32) {
        let origin = try #require(ThrottledOriginServer(totalSize: Self.initialSize, throttleUs: 0))
        defer { origin.stop() }
        let reader = AVIOReader(url: URL(string: "http://127.0.0.1:\(origin.port)/timeshift.ts")!,
                                chunkSize: 256 * 1024, prefetchEnabled: prefetch,
                                sourceOpenPolicy: SourceOpenPolicy(growingUntil: growingUntil))
        defer { reader.markClosed(); reader.close() }
        try reader.open()
        // The programme airs on: the archive doubles a moment after the open.
        Thread.detachNewThread {
            Thread.sleep(forTimeInterval: 0.5)
            origin.setTotalSize(Self.grownSize)
        }
        return drain(reader)
    }

    @Test("a declared growing file reads on past its size at open, then ends after its end time",
          .timeLimit(.minutes(1)), arguments: [true, false])
    func readsOnPastTheSizeAtOpen(prefetch: Bool) throws {
        let result = try readAll(growingUntil: Date().addingTimeInterval(3), prefetch: prefetch)
        #expect(result.bytes == Self.grownSize)
        #expect(result.last == FFmpegErr.eof)
    }

    @Test("an ordinary file still ends at its size at open", .timeLimit(.minutes(1)), arguments: [true, false])
    func ordinaryFileEndsAtItsSize(prefetch: Bool) throws {
        let result = try readAll(growingUntil: nil, prefetch: prefetch)
        #expect(result.bytes == Self.initialSize)
        #expect(result.last == FFmpegErr.eof)
    }

    @Test func growingUntilSurvivesProfileCopies() {
        let until = Date(timeIntervalSince1970: 1_796_000_000)
        let policy = SourceOpenPolicy(firstByteTimeout: 5, sizeProbeTimeout: 8, growingUntil: until)
        #expect(LoadOptions(sourceOpenPolicy: policy).sourceOpenPolicy.growingUntil == until)
        #expect(DemuxerOpenProfile.playback.withSourceOpenPolicy(policy).sourceOpenPolicy == policy)
        #expect(SourceOpenPolicy().growingUntil == nil)
    }
}
