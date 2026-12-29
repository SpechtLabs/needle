import Foundation

/// Everything that decides what a song sounds like.
struct AudioSpec: Sendable, Hashable {
    enum Format: String, Sendable {
        case flac, opus, aac

        var contentType: String {
            switch self {
            case .flac: "audio/flac"
            case .opus: "audio/ogg"
            case .aac: "audio/aac"
            }
        }
    }

    var format: Format
    var rate: Int
    var bits: Int
    var frames: Int
    /// Where in the signal the song begins, in frames.
    var start: Int
    var gapless: Bool
    /// Picks the musical key, one per album.
    var key: UInt64
    var melody: UInt64

    var duration: Double { Double(frames) / Double(rate) }

    /// The size the server reports for the original. It is fixed before the audio exists; the file is padded to it.
    var declaredSize: Int {
        switch format {
        case .flac: Int(Double(frames * 2 * bits / 8) * (bits > 16 ? 0.46 : 0.42)) + 16_384
        case .opus, .aac: Int(duration * 20_000) + 16_384
        }
    }
}
