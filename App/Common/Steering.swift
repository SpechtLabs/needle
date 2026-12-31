import AppCore
import OpenSubsonic
import SwiftUI

/// What the suggestions do with a song or an artist, in words. The server keeps it as stars.
struct Steering {
    var stars: Int
    var isNever: Bool { stars == 1 }
    var state: String? {
        switch stars { case 5: "much more often"; case 4: "more often"; case 2: "less often"; case 1: "never"; default: nil }
    }
    /// `who` is an artist, or nobody if it's about songs.
    static func said(_ s: Steer, _ stars: Int, _ who: String? = nil) -> String {
        let now = Steering(stars: s.next(from: stars)), what = who.map { "\($0): suggested" } ?? "Suggested"
        if now.isNever { return who.map { "\($0) won't be suggested again" } ?? "Won't be suggested again" }
        return "\(what) \(now.state ?? "as usual again")"
    }
}

/// "More Often", "Less Often" and "Never" for songs and the artist, inside a menu.
struct SteerItems: View {
    var songs: [Song] = []
    var artist: (id: String, name: String)?
    var say: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        if !songs.isEmpty {
            let all = Set(songs.map(model.rating)), stars = all.count == 1 ? all.first! : 0
            section(songs.count == 1 ? "This song" : "These songs", stars) { to in model.steer(songs, to); say(Steering.said(to, stars)) }
        }
        if let artist {
            let stars = model.rating(artist: artist.id)
            section(artist.name, stars) { to in model.steer(artist: artist.id, to); say(Steering.said(to, stars, artist.name)) }
        }
    }
    private func section(_ name: String, _ stars: Int, _ act: @escaping (Steer) -> Void) -> some View {
        let s = Steering(stars: stars)
        return Section(s.state.map { "\(name): \($0)" } ?? name) {
            Button("More Often") { act(.more) }.disabled(stars == 5)
            Button("Less Often") { act(.less) }.disabled(stars == 2)
            if s.isNever { Button("Suggest Again") { act(.neutral) } } else { Button("Never") { act(.never) } }
        }
    }
}
struct SteerMenu: View {
    var songs: [Song] = []
    var artist: (id: String, name: String)?
    var say: (String) -> Void
    var body: some View { Menu { SteerItems(songs: songs, artist: artist, say: say) } label: { Label("Suggest", systemImage: "wand.and.stars") } }
}
extension Song {
    /// The one a menu speaks of.
    var mainArtist: (id: String, name: String)? { artists.first.map { ($0.id, $0.name) } ?? artistID.map { ($0, artist ?? "This artist") } }
}
