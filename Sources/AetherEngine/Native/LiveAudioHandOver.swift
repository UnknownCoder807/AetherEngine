import Foundation

/// When the audio track a ring-fed live session plays stops arriving while another stored track keeps
/// arriving, this names the track to play instead.
///
/// A 24/7 channel can send its audio twice and drop one copy at an episode change. The session went
/// on with a picture and no sound until the viewer left (report of 25 Dec 2026: 8 minutes). The live
/// reader stores every audio track of the source (AE#1100), so the switch is made in place.
///
/// The reader feeds every audio packet in read order. Two tracks that both play interleave within a
/// fraction of a second, so `silenceSeconds` of one track's own timeline with not one packet of the
/// played track is that track gone, not a bursty interleave.
struct LiveAudioHandOver: Sendable {
    /// How much of another track must arrive, on its own timeline, with the played one silent.
    static let silenceSeconds = 3.0
    /// And in how many packets at least (about a second of AAC at 48 kHz).
    static let minimumPackets = 48

    private struct Candidate {
        var first: Double
        var last: Double
        var packets: Int
    }

    private let languages: [Int32: String]
    private var playing: Int32 = -1
    private var candidates: [Int32: Candidate] = [:]
    private var requested = false

    /// `languages`: the language of each audio track that declares one, by stream index.
    init(languages: [Int32: String] = [:]) {
        self.languages = languages
    }

    /// Feeds one audio packet: its stream, its time in seconds on the session's folded timeline, and
    /// the stream being played. Returns the stream to play instead, once per silence.
    mutating func observe(stream: Int32, seconds: Double, playing: Int32) -> Int32? {
        if playing != self.playing {
            self.playing = playing
            candidates.removeAll()
            requested = false
        }
        guard seconds.isFinite, playing >= 0 else { return nil }
        if stream == playing {
            candidates.removeAll()
            requested = false
            return nil
        }
        var candidate = candidates[stream] ?? Candidate(first: seconds, last: seconds, packets: 0)
        // A step back on its own timeline starts the measure again.
        if seconds < candidate.last { candidate.first = seconds }
        candidate.last = seconds
        candidate.packets += 1
        candidates[stream] = candidate
        guard !requested, candidate.packets >= Self.minimumPackets,
              candidate.last - candidate.first >= Self.silenceSeconds else { return nil }
        // A track in the played one's language that is arriving too takes over, not this one.
        if let wanted = languages[playing], languages[stream] != wanted,
           candidates.contains(where: { $0.key != stream && languages[$0.key] == wanted }) {
            return nil
        }
        requested = true
        return stream
    }
}
