import Foundation
import OpenSubsonic
import Storage

/// Which songs should be on this device without anybody asking for each of them. Pure, so it can be tested.
public struct LoadPlan: Sendable, Equatable {
    public struct Wanted: Sendable, Equatable { public var song: SongRef; public var rendition: Rendition; public var isKept: Bool }
    public var songs: [Wanted] = []

    /// Kept songs come first and completely. Then what's likely to be played again: the playlists and albums that were
    /// put on last, newest first, as far as `room` goes.
    public init(kept: [Song], keepAs: Rendition, recent: [[Song]] = [], here: [String: Rendition], room: Int) {
        var seen = Set<String>(), left = room
        // For files this device can't read.
        let copy = keepAs.isOriginal ? Rendition.transcoded(.opus, kbps: 192) : keepAs
        for s in kept where seen.insert(s.id).inserted {
            let ref = s.ref
            songs.append(Wanted(song: ref, rendition: !ref.isReadable ? copy : ref.isLossless ? keepAs : .original, isKept: true))
        }
        for s in recent.joined() where seen.insert(s.id).inserted {
            let ref = s.ref
            left -= ref.estimatedSize(of: .original)
            guard left >= 0 else { return }
            if ref.isReadable ? here[s.id] != .original : here[s.id] == nil { songs.append(Wanted(song: ref, rendition: ref.isReadable ? .original : copy, isKept: false)) }
        }
    }
}
