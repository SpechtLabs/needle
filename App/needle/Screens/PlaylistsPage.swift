import AppCore
import OpenSubsonic
import SwiftUI

/// The playlists put on last, Favorites, and below them the rest. A phone has the page in a tab of its own, wider devices behind the sidebar.
struct PlaylistsPage: View {
    enum Order: String, CaseIterable { case name = "Name", played = "Last played", changed = "Last changed" }
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.isBroad) private var isBroad
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("playlistOrder") private var order = Order.name
    @State private var renaming: SavedPlaylist?
    @State private var deleting: SavedPlaylist?
    #if os(macOS)
    private static let top = 44.0
    #else
    private static let top = 0.0
    #endif

    var body: some View {
        let played = model.recentSources.filter { $0.kind == .playlist }.compactMap { r in model.list(r.id) }, last = Array(played.prefix(4))
        let isBare = model.playlists.isEmpty && model.theirs.isEmpty && model.composer.unsaved.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !place.isPhone {
                    Text("Playlists").headline(44).padding(.horizontal, Fit.side).padding(.top, Self.top).padding(.bottom, 12).accessibilityAddTraits(.isHeader)
                }
                if !model.composer.unsaved.isEmpty { Unsaved(title: "Not saved yet", saves: true).padding(.horizontal, Fit.side).padding(.top, 6) }
                if !last.isEmpty { lately(last) }
                if isBare { First().padding(.bottom, 24) }
                favorites.padding(.top, isBare ? 0 : 18)
                if !model.theirs.isEmpty { given }
                if !isBare { rest(played, without: last) }
            }
            .padding(.bottom, 24)
        }
        .pulls().background(Color.page).renames($renaming).deletes($deleting)
        #if os(iOS)
        .navigationTitle(place.isPhone ? "Playlists" : "").pageBar(nil) {
            if model.composer.isPossible { Menu("New Playlist", systemImage: "plus") { Button("New Playlist", systemImage: "plus") { place.newPlaylist() }; Button("Describe a Playlist", systemImage: "pencil.line") { place.describe() } } }
            else { Button("New Playlist", systemImage: "plus") { place.newPlaylist() } }
            if place.isPhone { SettingsButton() } }
        #endif
    }

    private func menu(_ p: SavedPlaylist) -> some View { PlaylistMenu(playlist: p, rename: { renaming = p }, delete: { deleting = p }) }

    /// Two by two. Where there's no room for that, the second pair is a swipe away and its beginning shows.
    private func lately(_ last: [SavedPlaylist]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // A phone's own title stands right above it.
            ShelfTitle(text: "Played lately").padding(.top, place.isPhone && model.composer.unsaved.isEmpty ? -24 : model.composer.unsaved.isEmpty ? -18 : 0)
            if !isBroad, last.count > 2, !type.isAccessibilitySize {
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 18) {
                            ForEach([0, 2], id: \.self) { i in
                                VStack(spacing: 0) { ForEach(last.dropFirst(i).prefix(2)) { p in PlayedRow(playlist: p).contextMenu { menu(p) } } }.containerRelativeFrame(.horizontal) { w, _ in w * 0.8 }
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .contentMargins(.horizontal, Fit.side, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
                    // What's put on goes to the front, so that's where to look.
                    .onChange(of: last.first?.id) { withAnimation { reader.scrollTo(0, anchor: .leading) } }
                }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28), count: isBroad && last.count > 1 && !type.isAccessibilitySize ? 2 : 1), spacing: 0) {
                    ForEach(last) { p in PlayedRow(playlist: p).contextMenu { menu(p) } }
                }
                .padding(.horizontal, Fit.side)
            }
        }
    }

    /// What other people share with this account.
    private var given: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShelfTitle(text: "Shared with you").padding(.top, -6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28), count: isBroad && !type.isAccessibilitySize ? 2 : 1), spacing: 0) {
                ForEach(model.theirs) { p in PlayedRow(playlist: p, isGiven: true).contextMenu { menu(p) } }
            }
            .padding(.horizontal, Fit.side)
        }
    }

    @ViewBuilder private var favorites: some View {
        let songs = model.lovedSongs
        if songs.isEmpty {
            Button { place.open(.favorites) } label: {
                HStack(spacing: 16) {
                    Image(systemName: "heart").font(.system(size: 28, weight: .medium)).foregroundStyle(.secondary).frame(width: 44)
                    VStack(alignment: .leading, spacing: 2) { Text("Favorites").headline(26); Text("Songs you give a heart are in here.").font(.subheadline).foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading).padding(18).background(Color.fill, in: .rect(cornerRadius: 22)).contentShape(.rect(cornerRadius: 22))
            }
            .buttonStyle(.plain).padding(.horizontal, Fit.side)
        } else {
            Feature(label: "Every song with a heart", symbol: "heart.fill", source: HomePage.favorites, songs: songs) { place.open(.favorites) } menu: {
                Button("Play", systemImage: "play") { run { await model.play(HomePage.favorites, songs) } }
                Button("Shuffle", systemImage: "shuffle") { run { await model.shuffle(HomePage.favorites, songs) } }
                Divider()
                DownloadItem(source: HomePage.favorites)
            }
        }
    }

    private func rest(_ played: [SavedPlaylist], without last: [SavedPlaylist]) -> some View {
        let there = Set(last.map(\.id)), more = sorted(model.playlists.filter { !there.contains($0.id) }, played)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(last.isEmpty ? "Your playlists" : "More playlists").headline(26).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if more.count > 1 {
                    Menu { Picker("Sort by", selection: $order) { ForEach(Order.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.inline) } label: {
                        HStack(spacing: 5) { Text(order.rawValue); Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)) }.font(.subheadline.weight(.medium)).foregroundStyle(.secondary).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel("Sort by").accessibilityValue(order.rawValue)
                }
            }
            .padding(.horizontal, Fit.side).padding(.top, 26).padding(.bottom, 6)
            LazyVGrid(columns: tiles(150, isBroad ? 20 : 14), alignment: .leading, spacing: isBroad ? 28 : 22) {
                ForEach(more) { p in Button { place.open(.playlist(p.id)) } label: { PlaylistTile(playlist: p) }.buttonStyle(.plain).contextMenu { menu(p) } }
                Button { place.newPlaylist() } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Rectangle().fill(Color.fill).aspectRatio(1, contentMode: .fit).overlay { Image(systemName: "plus").font(.system(size: 34, weight: .medium)).foregroundStyle(.secondary) }
                        Text("New Playlist").font(.subheadline.weight(.semibold))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Fit.side).animation(.smooth(duration: 0.3), value: order)
        }
    }

    private func sorted(_ all: [SavedPlaylist], _ played: [SavedPlaylist]) -> [SavedPlaylist] {
        let named = all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        switch order {
        case .name: return named
        case .changed: return named.enumerated().sorted { ($1.element.changed, $0.offset) < ($0.element.changed, $1.offset) }.map(\.element)
        // What was never on comes last, by name.
        case .played: let at = Dictionary(uniqueKeysWithValues: played.enumerated().map { ($1.id, $0) }); return named.enumerated().sorted { (at[$0.element.id] ?? .max, $0.offset) < (at[$1.element.id] ?? .max, $1.offset) }.map(\.element)
        }
    }
}

/// Opens the playlist. The button at its end plays it.
private struct PlayedRow: View {
    var playlist: SavedPlaylist
    /// Says whose it is and what's new, rather than how long.
    var isGiven = false
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .body) private var grown = 56.0
    var body: some View {
        let songs = model.songs(playlist), source = QueueSource(.playlist, id: playlist.id, title: playlist.name), isOn = model.isOn(source), plays = model.plays(source), side = min(grown, 84)
        HStack(spacing: 8) {
            Button { place.open(.playlist(playlist.id)) } label: {
                HStack(spacing: 14) {
                    GivenMosaic(playlist: playlist, side: side)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) { if isOn { Bars().foregroundStyle(Color.needle) }; Text(playlist.name).fontWeight(.semibold).foregroundStyle(isOn ? Color.needle : .primary).lineLimit(type.isAccessibilitySize ? 2 : 1) }
                        HStack(spacing: 4) { DownloadMark(state: model.mark(source)); (isGiven ? playlist.given : Text(AppModel.sum(songs))).font(.footnote).foregroundStyle(.secondary).monospacedDigit().lineLimit(type.isAccessibilitySize ? 2 : 1) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine)
            Button(plays ? "Pause \(playlist.name)" : "Play \(playlist.name)", systemImage: plays ? "pause.fill" : "play.fill") { run { await model.playOrPause(source, songs) } }
                .labelStyle(.iconOnly).font(.system(size: 15, weight: .semibold)).frame(width: 40, height: 40).background(Color.fill, in: .circle).frame(width: 44, height: 44).contentShape(.rect).buttonStyle(.plain).disabled(songs.isEmpty)
        }
        .padding(.vertical, 6)
    }
}
