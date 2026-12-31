import Foundation

/// One form of a song: the file as it is in the library, or a smaller copy the server makes.
public enum Rendition: Hashable, Sendable, Codable, CustomStringConvertible {
    case original
    case transcoded(Codec, kbps: Int)

    public enum Codec: String, Sendable, Codable { case opus, mp3 }

    public var isOriginal: Bool { self == .original }

    /// Stable, because it names files in the cache.
    public var description: String {
        switch self {
        case .original: "original"
        case .transcoded(let c, let kbps): "\(c.rawValue)-\(kbps)"
        }
    }

    public init?(_ text: String) {
        if text == "original" { self = .original; return }
        let p = text.split(separator: "-")
        guard p.count == 2, let c = Codec(rawValue: String(p[0])), let k = Int(p[1]) else { return nil }
        self = .transcoded(c, kbps: k)
    }
}

/// What storing and playing need to know about a song.
public struct SongRef: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var duration: Double
    /// Of the original: file ending, bytes, kbit/s, Hz and bits. Bits are nil where the format has none, as with MP3.
    public var suffix: String
    public var size: Int
    public var kbps: Int
    public var sampleRate: Int
    public var bitDepth: Int?

    public init(id: String, duration: Double, suffix: String, size: Int, kbps: Int, sampleRate: Int, bitDepth: Int?) {
        self.id = id; self.duration = duration; self.suffix = suffix.lowercased(); self.size = size
        self.kbps = kbps; self.sampleRate = sampleRate; self.bitDepth = bitDepth
    }

    /// An m4a holds Apple Lossless or AAC, and the server doesn't say which. AAC stays well under 400 kbit/s.
    public var isLossless: Bool { ["flac", "alac", "wav", "aiff", "aif"].contains(suffix) || (["m4a", "mp4"].contains(suffix) && kbps > 400) }

    /// Whether the system can decode the file. If not, the server has to make a copy. Checked on 2026-12-29: macOS reads
    /// Vorbis, iOS doesn't open the file.
    public var isReadable: Bool {
        #if !os(macOS)
        if ["ogg", "oga"].contains(suffix) { return false }
        #endif
        return !["wma", "ape", "wv", "mpc", "dsf", "dff", "tta", "shn"].contains(suffix)
    }

    public func suffix(of r: Rendition) -> String {
        switch r { case .original: suffix; case .transcoded(let c, _): c.rawValue }
    }

    public func estimatedSize(of r: Rendition) -> Int {
        switch r { case .original: size; case .transcoded(_, let kbps): Int(duration * Double(kbps) * 125) }
    }
}
