import AppCore
import OpenSubsonic
import SwiftUI

/// What somebody chose to have on the device, and how much of it has arrived. It's where to look before a flight.
struct DownloadedPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.isBroad) private var isBroad
    @State private var renaming: SavedPlaylist?
    @State private var deleting: SavedPlaylist?

    static let source = QueueSource(.songs, id: "downloaded", title: "Downloaded")

    var body: some View {
        let all = model.songs(Self.source), wholes = model.keptWholes, singles = model.keptSingles
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !place.isPhone { Text("Downloaded").headline(42).padding(.horizontal, Fit.side).padding(.top, top).padding(.bottom, 4).accessibilityAddTraits(.isHeader) }
                if all.isEmpty && wholes.isEmpty { empty } else {
                    Text(standing(all)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()).padding(.horizontal, Fit.side)
                    PlayButtons(play: { run { await model.playOrPause(Self.source, all) } }, shuffle: { run { await model.shuffle(Self.source, all) } }, isPlaying: model.plays(Self.source))
                        .disabled(!all.contains(where: model.canPlay)).frame(maxWidth: isBroad ? 340 : .infinity).padding(.horizontal, Fit.side).padding(.top, 16).padding(.bottom, 24)
                    LazyVGrid(columns: tiles(150, isBroad ? 20 : 14), alignment: .leading, spacing: isBroad ? 28 : 22) { ForEach(wholes, id: \.self) { tile($0) } }.padding(.horizontal, Fit.side)
                    if !singles.isEmpty {
                        ShelfTitle(text: "Single songs").padding(.top, wholes.isEmpty ? -34 : 0)
                        SongShelf(entries: singles.map { .init(song: $0) }) { i in run { await model.play(Self.source, singles, at: i) } }
                    }
                }
            }
            .padding(.bottom, 28)
        }
        .background(Color.page).renames($renaming).deletes($deleting)
        #if os(iOS)
        .navigationTitle(place.isPhone ? "Downloaded" : "").pageBar(nil) { EmptyView() }
        #endif
    }
    private var top: Double {
        #if os(macOS)
        44
        #else
        0
        #endif
    }

    /// "17 songs · 48 minutes · 120 MB", or how many are still missing and why.
    private func standing(_ all: [Song]) -> String {
        let n = all.count { model.here[$0.id] != nil }
        guard n < all.count else { return "\(AppModel.sum(all)) · \(Say.size(model.space.kept))" }
        return "\(n) of \(Say.count(all.count, "song")) downloaded" + (model.isOffline ? ", the rest when the server is back" : model.isFree ? "" : ", the rest on Wi-Fi")
    }

    @ViewBuilder private func tile(_ s: QueueSource) -> some View {
        if s.kind == .playlist, let p = model.list(s.id) {
            Button { place.open(.playlist(p.id)) } label: { PlaylistTile(playlist: p, says: progress(s) ?? "Playlist") }.buttonStyle(.plain).contextMenu { PlaylistMenu(playlist: p, rename: { renaming = p }, delete: { deleting = p }) }
        } else if s.kind == .album, let a = model.catalogue.album(s.id) {
            Button { place.open(.album(a.id)) } label: { Tile(a.name, progress(s) ?? a.artist ?? "", plays: model.queue.source?.kind == .album && model.queue.source?.id == a.id, mark: model.mark(s)) { Cover(album: a, size: .full) } }.buttonStyle(.plain).contextMenu { Button("Play") { run { await model.play(a) } }; SongMenu(songs: a.songs) }
        } else if s == HomePage.favorites {
            Button { place.open(.favorites) } label: { Tile("Favorites", progress(s) ?? Say.count(model.lovedSongs.count, "song"), plays: model.queue.source == s, mark: model.mark(s)) { Mosaic(albums: model.sleeves(model.lovedSongs)) } }.buttonStyle(.plain).contextMenu { DownloadItem(source: s) }
        }
    }
    private func progress(_ s: QueueSource) -> String? { let n = model.arrived(s); return n.here < n.of ? "\(n.here) of \(n.of)" : nil }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing here yet").headline(26)
            Text("Tap \(Image(systemName: "arrow.down")) on a playlist, an album or your favorites. It then plays without a connection, on a plane for instance, and you'll find it here.").foregroundStyle(.secondary)
        }
        .padding(.horizontal, Fit.side).padding(.top, 8).frame(maxWidth: 480, alignment: .leading)
    }
}
