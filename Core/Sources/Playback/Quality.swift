import Foundation
import Storage

/// What the connection is like, from the system's point of view.
public struct NetworkState: Sendable, Equatable {
    public enum Kind: Sendable { case none, open, metered, saving }
    /// `metered` is a mobile network or hotspot, `saving` is Low Data Mode.
    public var kind: Kind
    /// Measured, bytes per second. Nil until something has been fetched on this network.
    public var bytesPerSecond: Double?
    public init(_ kind: Kind, bytesPerSecond: Double? = nil) { self.kind = kind; self.bytesPerSecond = bytesPerSecond }
}

/// Picks the copy of a song to play. Pure, so every case is in a test.
public struct Quality: Sendable, Equatable, Codable {
    public enum Choice: String, Sendable, Codable, CaseIterable {
        /// The file as it is, however long it takes.
        case original
        /// The file as it is if the connection carries it, otherwise a smaller copy.
        case automatic
        case opus192, opus128, opus96
        var kbps: Int? { switch self { case .opus192: 192; case .opus128: 128; case .opus96: 96; default: nil } }
    }

    public var open: Choice = .automatic
    public var metered: Choice = .opus192
    public var codec: Rendition.Codec = .opus
    public init(open: Choice = .automatic, metered: Choice = .opus192, codec: Rendition.Codec = .opus) { self.open = open; self.metered = metered; self.codec = codec }

    /// Nil means the song can't be played now. `here` is the best complete copy on this device.
    public func pick(_ song: SongRef, network: NetworkState, here: Rendition?) -> Rendition? {
        let here = here == .original && !song.isReadable ? nil : here
        if here == .original { return .original }
        var wanted: Rendition
        switch network.kind {
        case .none: return here
        case .saving: wanted = smaller(song, 96)
        case .open: wanted = resolve(open, song, network)
        case .metered: wanted = resolve(metered, song, network)
        }
        if wanted.isOriginal, !song.isReadable { wanted = .transcoded(codec, kbps: limited(192, network)) }
        guard let here else { return wanted }
        // A copy that's here beats fetching one that's no better.
        return wanted.isOriginal || Self.kbps(wanted, song) > Self.kbps(here, song) ? wanted : here
    }

    /// The next smaller copy, for a song whose bytes don't arrive as fast as it plays.
    public func lower(_ song: SongRef, than r: Rendition) -> Rendition? {
        let now = Self.kbps(r, song)
        return [192, 128, 96, 64].first { Double($0) < Double(now) * 0.8 }.map { .transcoded(codec, kbps: $0) }
    }

    private func resolve(_ c: Choice, _ song: SongRef, _ n: NetworkState) -> Rendition {
        if c == .original { return .original }
        if let k = c.kbps { return smaller(song, limited(k, n)) }
        // Until something has been measured, try the original: at home that's right, and elsewhere it shows quickly.
        guard let speed = n.bytesPerSecond, speed < Double(song.kbps) * 125 * 1.5 else { return .original }
        return smaller(song, limited(192, n))
    }

    private func limited(_ kbps: Int, _ n: NetworkState) -> Int {
        guard let speed = n.bytesPerSecond else { return kbps }
        return [192, 128, 96, 64].first { $0 <= kbps && speed > Double($0) * 125 * 1.5 } ?? 64
    }

    /// An MP3 of 192 kbit/s doesn't get better or much smaller by being encoded again.
    private func smaller(_ song: SongRef, _ kbps: Int) -> Rendition {
        !song.isLossless && Double(song.kbps) <= Double(kbps) * 1.3 ? .original : .transcoded(codec, kbps: kbps)
    }

    static func kbps(_ r: Rendition, _ song: SongRef) -> Int { switch r { case .original: song.isLossless ? .max : song.kbps; case .transcoded(_, let k): k } }
}
