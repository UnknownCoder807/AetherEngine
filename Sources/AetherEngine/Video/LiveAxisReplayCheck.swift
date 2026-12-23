import CryptoKit

/// A new episode and a re-numbered replay can both start near zero on an open TS.
/// Check the first eight pictures against the bounded pre-seam history. One black
/// frame, silence or a repeated static frame cannot establish a replay.
struct LiveAxisReplayCheck {
    private var history: [SHA256.Digest] = []
    private var prefix: [SHA256.Digest] = []
    private static let length = 8

    mutating func begin(history: [SHA256.Digest]) {
        self.history = history.count >= Self.length ? history : []
        prefix.removeAll(keepingCapacity: true)
    }

    mutating func confirmsReplay(_ signature: LivePacketReplayGuard.Signature) -> Bool {
        guard !history.isEmpty, signature.stream == .video else { return false }
        prefix.append(signature.digest)
        guard prefix.count == Self.length else { return false }
        defer { history = [] }
        guard Set(prefix).count == Self.length else { return false }
        for start in 0...(history.count - Self.length) where history[start] == prefix[0] {
            if history[start...].starts(with: prefix) { return true }
        }
        return false
    }
}
