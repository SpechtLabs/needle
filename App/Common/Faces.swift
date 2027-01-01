import AppCore
import SwiftUI

/// Somebody else on the server: the first letter of their name, always on the same colour.
struct Face: View {
    var person: Person
    var size = 36.0
    /// Dark enough for white letters, and as different in lightness as that leaves room for. The web player has the same.
    private static let colours = [0x22594F, 0x1E2A52, 0x7C5C8E, 0x8A3B1C, 0x2F5D62, 0x5B5226]
    var body: some View {
        let n = person.user.unicodeScalars.reduce(UInt32(7)) { $0 &* 31 &+ UInt32($1.utf16.first ?? 0) }, c = Self.colours[Int(n % UInt32(Self.colours.count))]
        Text((person.name.isEmpty ? person.user : person.name).prefix(1).uppercased()).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Color(light: c, dark: c), in: .circle)
            .accessibilityElement().accessibilityLabel(person.name.isEmpty ? "added by you" : "added by \(person.name)")
    }
}

/// The sleeves of a playlist with the face of whoever it belongs to.
struct GivenMosaic: View {
    var playlist: SavedPlaylist
    var side: Double
    /// What lies around the face.
    var ground = Color.page
    @Environment(AppModel.self) private var model
    var body: some View {
        Mosaic(albums: model.sleeves(model.songs(playlist))).frame(width: side, height: side).clipShape(.rect(cornerRadius: 4))
            .overlay(alignment: .bottomTrailing) { if let f = playlist.from { Face(person: f.owner, size: side * 0.43).padding(2).background(ground, in: .circle).offset(x: side * 0.12, y: side * 0.12).accessibilityHidden(true) } }
    }
}

extension SavedPlaylist {
    /// "From Ben", and what's worth knowing about it in a list: new songs first.
    var given: Text { given(news: .needle) }
    func given(news: Color) -> Text {
        guard let f = from else { return Text("") }
        let who = Text("From \(f.owner.name)")
        if !f.fresh.isEmpty { return Text("\(who) · \(Text("\(f.fresh.count) new \(f.fresh.count == 1 ? "song" : "songs")").foregroundStyle(news).fontWeight(.semibold))") }
        return f.role == .listen ? Text("\(who) · listen only") : who
    }
}
extension Say {
    /// "Anna", "Anna and Ben", "Anna, Ben and Cleo".
    static func and(_ names: [String]) -> String { names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names.last! }
}
extension AppModel {
    /// One line about whose a playlist is, or who else has it.
    func company(_ p: SavedPlaylist) -> String? {
        if let f = p.from { return "From \(f.owner.name)" + (f.role == .add ? " · you can add songs" : "") }
        let with = sharedWith(p); return with.isEmpty ? nil : "Shared with \(Say.and(with.map(\.name)))"
    }
}

/// The playlists a song can go into, for a menu.
struct PlaylistItems: View {
    var add: (SavedPlaylist) -> Void
    @Environment(AppModel.self) private var model
    var body: some View {
        ForEach(model.addable) { p in Button { add(p) } label: { Text(p.name); if let f = p.from { Text("From \(f.owner.name)") } } }
    }
}
