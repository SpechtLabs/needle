import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// What somebody might want now: the playlist they put on last, songs picked for today, what they heard, what they love and what's new.
struct HomePage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.isBroad) private var isBroad
    @Environment(\.scenePhase) private var phase
    @State private var renaming: SavedPlaylist?
    @State private var deleting: SavedPlaylist?
    @State private var isAtTop = true

    static let mix = QueueSource(.songs, id: "picks", title: "Picked for today"), favorites = QueueSource(.songs, id: "favorites", title: "Favorites")

    var body: some View {
        let last = model.recentSources.first { $0.kind == .playlist }?.id
        let top = last.flatMap(model.list) ?? model.playlists.first { !$0.songIDs.isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading
                #if os(iOS)
                PutAway()
                #endif
                UnsavedCard()
                if let top { Feature(label: top.id == last ? "Last played" : "Playlist", source: QueueSource(.playlist, id: top.id, title: top.name), songs: model.songs(top)) { place.open(.playlist(top.id)) } menu: { PlaylistMenu(playlist: top, rename: { renaming = top }, delete: { deleting = top }) } } else { First() }
                DescribeLine()
                picked
                heard(top)
                loved
                albums
                ShelfTitle(text: "New in your library")
                Shelf { ForEach(model.newest(12)) { album($0) } }
            }
            .padding(.bottom, 28)
        }
        .pulls().background(Color.page).renames($renaming).deletes($deleting)
        #if os(iOS)
        // iOS 27 draws the header's edge here even before anything has moved.
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { isAtTop = $1 }
        .scrollEdgeEffectHidden(place.isPhone && isAtTop, for: .top)
        .navigationTitle(place.isPhone ? "Home" : "").pageBar(nil) { if place.isPhone { SettingsButton() } }
        #endif
        .task(id: [model.catalogue.fetched, phase == .active ? Calendar.current.startOfDay(for: .now) : nil]) { await model.pick() }
    }

    @ViewBuilder private var heading: some View {
        #if os(iOS)
        if place.isPhone { Standing().padding(.horizontal, Fit.side - 16).padding(.top, -8) }
        else { Text("Home").headline(44).padding(.horizontal, Fit.side).padding(.bottom, 10).accessibilityAddTraits(.isHeader) }
        #else
        Text("Home").headline(42).padding(.horizontal, Fit.side).padding(.top, 44).padding(.bottom, 12).accessibilityAddTraits(.isHeader)
        #endif
    }

    @ViewBuilder private var picked: some View {
        let e = model.picks.songs.compactMap { p in model.catalogue.song(p.id).map { SongShelf.Entry(song: $0, note: note(p.reason)) } }
        if !e.isEmpty {
            let songs = e.map(\.song)
            ShelfTitle(text: "Picked for today", under: knows ? "From what you play, love and collect" : "Play a few songs, and these will fit you better", play: { run { await model.playOrPause(Self.mix, songs) } }, isPlaying: model.plays(Self.mix))
            SongShelf(entries: e) { i in run { await model.play(Self.mix, songs, at: i) } }
        }
    }
    private var knows: Bool { model.picks.songs.contains { $0.reason != .detour } }
    private func note(_ r: Taste.Reason) -> String? {
        switch r {
        // The name stands right beside it and says enough.
        case .artist: nil
        case .genre(let g): "You like \(g)"
        case .sound(let t): "Sounds like “\(t)”"
        case .company: "Goes with your playlists"
        case .again: "One you know"
        case .fresh: "New here"
        case .detour: knows ? "For a change" : nil
        }
    }

    /// Playlists and albums that were on, without the one that stands on top already.
    @ViewBuilder private func heard(_ top: SavedPlaylist?) -> some View {
        let put = model.recentSources.filter { $0.id != top?.id }, there = Set(put.map(\.id))
        let all = Array((put + model.history.recentAlbums(12).filter { !there.contains($0) }.compactMap { model.catalogue.album($0) }.map { QueueSource(.album, id: $0.id, title: $0.name) }).prefix(12))
        if !all.isEmpty {
            ShelfTitle(text: "Played lately")
            Shelf {
                ForEach(all, id: \.id) { s in
                    if s.kind == .playlist, let p = model.list(s.id) {
                        Button { place.open(.playlist(p.id)) } label: { PlaylistTile(playlist: p, says: "Playlist").onShelf(isBroad) }.buttonStyle(.plain).contextMenu { PlaylistMenu(playlist: p, rename: { renaming = p }, delete: { deleting = p }) }
                    } else if let a = model.catalogue.album(s.id) { album(a) }
                }
            }
        }
    }

    @ViewBuilder private var loved: some View {
        let songs = model.lovedSongs
        if !songs.isEmpty {
            ShelfTitle(text: "Favorites", more: { place.open(.favorites) }, play: { run { await model.playOrPause(Self.favorites, songs) } }, isPlaying: model.plays(Self.favorites))
            SongShelf(entries: songs.prefix(12).map { .init(song: $0) }) { i in run { await model.play(Self.favorites, songs, at: i) } }
        }
    }

    @ViewBuilder private var albums: some View {
        let picks = model.picks.albums.compactMap { p in model.catalogue.album(p.id).map { (album: $0, note: note(p.reason)) } }
        if picks.count > 2 {
            ShelfTitle(text: "Hardly played yet", under: knows ? "The ones closest to what you like first" : nil)
            Shelf { ForEach(picks, id: \.album.id) { album($0.album, $0.note) } }
        }
    }

    private func album(_ a: Album, _ note: String? = nil) -> some View {
        Button { place.open(.album(a.id)) } label: { Tile(a.name, a.artist ?? "", note, plays: model.queue.source?.kind == .album && model.queue.source?.id == a.id, mark: model.mark(.init(.album, id: a.id, title: ""))) { Cover(album: a, size: .full) }.onShelf(isBroad) }
            .buttonStyle(.plain).draggable(Dragged(songs: a.songs.map(\.id))).contextMenu { Button("Play") { run { await model.play(a) } }; SongMenu(songs: a.songs) }
    }
}

struct PlaylistTile: View {
    var playlist: SavedPlaylist
    var says: String?
    @Environment(AppModel.self) private var model
    var body: some View { tile }
    private var tile: Tile<Mosaic> {
        let songs = model.songs(playlist)
        return Tile(playlist.name, says ?? Say.count(songs.count, "song"), plays: model.queue.source?.kind == .playlist && model.queue.source?.id == playlist.id, mark: model.mark(.init(.playlist, id: playlist.id, title: ""))) { Mosaic(albums: model.sleeves(songs)) }
    }
    func onShelf(_ isBroad: Bool) -> some View { modifier(ShelfWidth(isBroad: isBroad)) }
}
private struct ShelfWidth: ViewModifier {
    var isBroad: Bool
    @ScaledMetric(relativeTo: .footnote) private var grown = 100.0
    func body(content: Content) -> some View { content.frame(width: (isBroad ? 172 : 148) * min(1.4, max(1, grown / 100))) }
}

/// A playlist or Favorites, large and in the colour of its first sleeve.
struct Feature<Items: View>: View {
    var label: String, symbol: String?
    var source: QueueSource, songs: [Song]
    var open: () -> Void
    @ViewBuilder var menu: () -> Items
    init(label: String, symbol: String? = nil, source: QueueSource, songs: [Song], open: @escaping () -> Void, @ViewBuilder menu: @escaping () -> Items) { self.label = label; self.symbol = symbol; self.source = source; self.songs = songs; self.open = open; self.menu = menu }
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isBroad) private var isBroad
    @Environment(\.isWide) private var isWide
    @Environment(\.verticalSizeClass) private var tall
    @State private var edge: Ground?
    var body: some View {
        let albums = model.sleeves(songs)
        let g = (edge ?? .plain).fitting(isDark: scheme == .dark), plays = model.plays(source)
        // A phone on its side is wide and low.
        let side = tall == .compact ? 150.0 : isWide ? 250 : 200
        Button(action: open) {
            Group {
                if isBroad { HStack(spacing: 0) { Mosaic(albums: albums).frame(width: side, height: side); words(g, isWide ? 44 : 30).padding(10) } }
                else {
                    VStack(alignment: .leading, spacing: 0) {
                        // A row of sleeves, as they stand in the list.
                        HStack(spacing: 0) { ForEach(albums.prefix(3)) { Cover(album: $0, size: .full) } }
                        words(g, 30)
                    }
                }
            }
            .foregroundStyle(g.ink).background(g.color).clipShape(.rect(cornerRadius: 22)).contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain).contextMenu(menuItems: menu)
        .overlay(alignment: .bottomTrailing) {
            Button(plays ? "Pause \(source.title)" : "Play \(source.title)", systemImage: plays ? "pause.fill" : "play.fill") { run { await model.playOrPause(source, songs) } }
                .labelStyle(.iconOnly).font(.system(size: 22, weight: .semibold)).foregroundStyle(g.color).frame(width: 58, height: 58).background(g.ink, in: .circle).contentShape(.circle)
                .buttonStyle(.plain).disabled(songs.isEmpty).padding(18)
        }
        .padding(.horizontal, Fit.side).padding(.top, 6).edge(of: albums.first, $edge).animation(.easeOut(duration: 0.3), value: edge)
    }
    private func words(_ g: Ground, _ size: Double) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) { if let symbol { Image(systemName: symbol) }; Text(label) }.font(.footnote.weight(.medium)).opacity(0.75)
                // Rather a little smaller than on two lines.
                ViewThatFits(in: .horizontal) {
                    ForEach([1, 0.88, 0.76], id: \.self) { Text(source.title).headline(size * $0).lineLimit(1) }
                    Text(source.title).headline(size).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                }
                Text(AppModel.sum(songs)).font(.subheadline).opacity(0.75).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: 58, height: 58)
        }
        // As tall as the text needs, or the card ends above its own button in large text.
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
    }
}

/// Before there's a playlist, the library itself makes the invitation.
struct First: View {
    @Environment(\.isBroad) private var isBroad
    @Environment(\.isWide) private var isWide
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let albums = model.newest(9), all = model.catalogue.albums.flatMap(\.songs)
        let layout = isBroad ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 28)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
        layout {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) { ForEach(albums.prefix(albums.count / 3 * 3)) { Cover(album: $0, size: .full) } }.clipShape(.rect(cornerRadius: 22)).frame(maxWidth: isWide ? 330 : isBroad ? 230 : .infinity).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Make your first playlist").headline(isBroad ? 44 : 34)
                Text("Give it a name, then type the songs you want in it. Or let the whole library play.").foregroundStyle(.secondary).padding(.top, 4).padding(.bottom, 18)
                (isBroad && !isWide ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))) {
                    Button("New Playlist", systemImage: "plus") { place.newPlaylist() }.buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: true))
                    Button("Shuffle All", systemImage: "shuffle") { run { await model.shuffle(QueueSource(.songs, id: "all", title: "All songs"), all) } }.buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: false))
                }
            }
        }
        .padding(.horizontal, Fit.side).padding(.top, 6)
    }
}
