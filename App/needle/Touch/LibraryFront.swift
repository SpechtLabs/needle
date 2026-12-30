#if os(iOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// The library on a phone: what's in it as a set list, large and with its numbers, and under that the sleeves that came last.
struct LibraryFront: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.isBroad) private var isBroad

    var body: some View {
        let new = model.newest(13), all = model.catalogue.albums
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    line("Songs", all.reduce(0) { $0 + $1.songs.count }, .songs)
                    line("Albums", all.count, .albums)
                    line("Artists", model.catalogue.artists.count, .artists)
                    line("Downloaded", model.keptSongs.count, .downloaded)
                }
                .padding(.horizontal, Fit.side).padding(.top, 6)
                if let first = new.first {
                    ShelfTitle(text: "New in your library")
                    Latest(album: first)
                    LazyVGrid(columns: tiles(150, isBroad ? 20 : 14), alignment: .leading, spacing: isBroad ? 28 : 22) {
                        ForEach(new.dropFirst()) { a in
                            Button { place.open(.album(a.id)) } label: { Tile(a.name, a.artist ?? "", plays: model.queue.source?.kind == .album && model.queue.source?.id == a.id, mark: model.mark(.init(.album, id: a.id, title: ""))) { Cover(album: a, size: .full) } }
                                .buttonStyle(.plain).contextMenu { Button("Play") { run { await model.play(a) } }; SongMenu(songs: a.songs) }
                        }
                    }
                    .padding(.horizontal, Fit.side).padding(.top, 22)
                }
            }
            .padding(.bottom, 28)
        }
        .pulls(everything: true).background(Color.page).navigationTitle("Library").pageBar(nil) { SettingsButton() }
    }

    private func line(_ name: String, _ n: Int, _ page: Page) -> some View {
        let missing = page == .downloaded ? model.keptSongs.count { model.here[$0] == nil } : 0
        let says = missing > 0 ? "\(n - missing) of \(n)" : n == 0 ? "None" : n.formatted(.number.locale(Locale(identifier: "en")))
        return Button { place.open(page) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(name).headline(30).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                Text(says).headline(20).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).contentTransition(.numericText())
            }
            .frame(minHeight: 48).contentShape(.rect)
        }
        .buttonStyle(LineButton()).accessibilityLabel(name).accessibilityValue(says)
    }
    private struct LineButton: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.opacity(c.isPressed ? 0.45 : 1) } }
}

/// The album that came last, in the colour of its sleeve.
private struct Latest: View {
    var album: Album
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @State private var edge: Ground?
    var body: some View {
        let g = (edge ?? Grounds.of(album) ?? .plain).fitting(isDark: scheme == .dark), isLarge = type.isAccessibilitySize
        Button { place.open(.album(album.id)) } label: {
            (isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))) {
                Cover(album: album, size: .full).frame(width: 156, height: 156)
                VStack(alignment: .leading, spacing: 3) {
                    if let d = album.created { Text("Added \(Say.day(d))").font(.footnote.weight(.medium)).opacity(0.75) }
                    Text(album.name).headline(26).lineLimit(3).minimumScaleFactor(0.7)
                    Text(album.artist ?? "").font(.subheadline).opacity(0.75).lineLimit(isLarge ? 2 : 1)
                }
                .multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(g.ink).background(g.color).clipShape(.rect(cornerRadius: 22)).contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain).contextMenu { Button("Play") { run { await model.play(album) } }; SongMenu(songs: album.songs) }
        .padding(.horizontal, Fit.side).edge(of: album, $edge).animation(.easeOut(duration: 0.3), value: edge)
    }
}
#endif
