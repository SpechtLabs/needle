import Foundation
import OpenSubsonic
import Storage

/// Which songs should be on this device without anybody asking for each of them. Pure, so it can be tested.
public struct LoadPlan: Sendable, Equatable {
    public struct Wanted: Sendable, Equatable { public var song: SongRef; public var rendition: Rendition; public var isKept: Bool }
    public var songs: [Wanted] = []

    /// Kept albums come first and completely. Then what's likely to be played again: the albums heard last, newest
    /// first, as far as `room` goes. An album is loaded whole or not at all, because half of one is no use on a train.
    public init(catalogue: Catalogue, kept: [String], keepAs: Rendition, history: History, here: [String: Rendition], room: Int, loadsRecent: Bool = true) {
        var seen = Set<String>()
        func want(_ album: Album, _ r: Rendition, _ isKept: Bool) {
            for s in album.songs where seen.insert(s.id).inserted {
                let ref = s.ref, target = !ref.isLossless ? .original : r
                // A copy that's as good is enough; a smaller one is replaced.
                if let h = here[s.id], !isKept, h == .original || h == target { continue }
                songs.append(Wanted(song: ref, rendition: target, isKept: isKept))
            }
        }
        for id in kept { if let a = catalogue.album(id) { want(a, keepAs, true) } }
        guard loadsRecent else { return }
        var left = room
        for id in history.recentAlbums(30) where !kept.contains(id) {
            guard let a = catalogue.album(id) else { continue }
            let size = a.songs.reduce(0) { $0 + $1.ref.estimatedSize(of: .original) }
            guard size <= left else { break }
            left -= size; want(a, .original, false)
        }
    }
}
