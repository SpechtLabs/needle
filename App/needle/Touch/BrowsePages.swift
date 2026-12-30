#if os(iOS)
import AppCore
import Library
import OpenSubsonic
import SwiftUI

// Home, the library, playlists, albums and artists on iPhone and iPad. A page asks how wide it is: a wide one puts things side by
// side instead of making them larger.

// MARK: Parts

/// The colour of a sleeve's edge, kept so that a page has it at once the second time.
@MainActor private enum Grounds {
    static var known: [String: Ground] = [:]
}

private struct Edge: ViewModifier {
    var album: Album?
    @Binding var ground: Ground?
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content.task(id: album?.coverArt) {
            guard let id = album?.coverArt else { ground = nil; return }
            if let g = Grounds.known[id] { ground = g; return }
            var i = Pictures.shared[id, .small]
            if i == nil { i = await model.picture(id, .small) }
            guard !Task.isCancelled, let g = i.flatMap(Ground.init) else { return }
            Grounds.known[id] = g; ground = g
        }
    }
}
extension View { func edge(of a: Album?, _ g: Binding<Ground?>) -> some View { modifier(Edge(album: a, ground: g)) } }

/// Four sleeves as one square, or one if the songs come from fewer albums. None of them is cropped.
struct Mosaic: View {
    var albums: [Album]
    var body: some View {
        if albums.count >= 4 {
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { Cover(album: albums[0]); Cover(album: albums[1]) }
                GridRow { Cover(album: albums[2]); Cover(album: albums[3]) }
            }
            .aspectRatio(1, contentMode: .fit)
        } else if let a = albums.first { Cover(album: a, size: .full) }
        else { Rectangle().fill(Color.fill).overlay { Image(systemName: "music.note").font(.system(size: 34, weight: .medium)).foregroundStyle(.tertiary) }.aspectRatio(1, contentMode: .fit) }
    }
}

extension AppModel {
    /// The first albums the songs come from, each once.
    func sleeves(_ songs: [Song], _ n: Int = 4) -> [Album] {
        var seen = Set<String>(), out: [Album] = []
        for s in songs { guard out.count < n else { break }; if let a = album(of: s), a.coverArt != nil, seen.insert(a.coverArt!).inserted { out.append(a) } }
        return out
    }
    func newest(_ n: Int) -> [Album] { Array(catalogue.albums.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }.prefix(n)) }
}

extension EnvironmentValues {
    /// The page is wide enough for a cover beside its title.
    @Entry var isBroad = false
}

/// Tells a page how wide it is.
struct Measured<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var width = 0.0
    var body: some View { content().environment(\.isBroad, width > 540).environment(\.isWide, width > 700).onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 } }
}

private func tiles(_ least: Double, _ gap: Double = 14) -> [GridItem] { [GridItem(.adaptive(minimum: least, maximum: least * 1.75), spacing: gap, alignment: .top)] }

/// The two buttons a page is about, wide enough for a thumb.
struct BigButton: ButtonStyle {
    var ink: Color, ground: Color
    var isPrimary: Bool
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 50).padding(.horizontal, 8)
            .foregroundStyle(isPrimary && isEnabled ? ground : ink.opacity(isEnabled ? 1 : 0.4)).background(isPrimary && isEnabled ? ink : ink.opacity(0.12), in: .capsule)
            .opacity(c.isPressed ? 0.7 : 1).contentShape(.capsule)
    }
}
private struct PlayButtons: View {
    var ink = Color.primary, ground = Color.page
    var play: () -> Void, shuffle: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))) {
            Button("Play", systemImage: "play.fill", action: play).buttonStyle(BigButton(ink: ink, ground: ground, isPrimary: true))
            Button("Shuffle", systemImage: "shuffle", action: shuffle).buttonStyle(BigButton(ink: ink, ground: ground, isPrimary: false))
        }
    }
}

/// The head of a playlist, an album or an artist: a field in the colour of the sleeve, from the top of the screen to the first song.
private struct Hero<Under: View>: View {
    var albums: [Album]
    var title: String, meta: String
    var ground: Ground
    var hasSongs = true
    var play: () -> Void, shuffle: () -> Void
    @ViewBuilder var under: () -> Under
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.isBroad) private var isBroad
    @Environment(\.isWide) private var isWide
    var body: some View {
        Group {
            if isBroad {
                HStack(alignment: .bottom, spacing: 28) {
                    Mosaic(albums: albums).frame(width: isWide ? 232 : 196, height: isWide ? 232 : 196)
                    VStack(alignment: .leading, spacing: 0) {
                        words(.leading, title.count > 30 ? 34 : isWide ? 52 : 40)
                        if hasSongs { buttons.frame(maxWidth: 340).padding(.top, 20) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 14)
            } else {
                VStack(spacing: 0) {
                    Mosaic(albums: albums).frame(width: type.isAccessibilitySize ? 150 : 236, height: type.isAccessibilitySize ? 150 : 236).padding(.bottom, 20)
                    words(.center, title.count > 26 ? 30 : 38)
                    if hasSongs { buttons.padding(.top, 18) }
                }
                .padding(.bottom, 10)
            }
        }
        .padding(.bottom, 42).foregroundStyle(ground.ink).padding(.horizontal, Fit.side).padding(.top, 8).frame(maxWidth: .infinity)
        .background { VStack(spacing: 0) { ground.color; LinearGradient(colors: [ground.color, .page], startPoint: .top, endPoint: .bottom).frame(height: 48) }.padding(.top, -600) }
    }
    private var buttons: some View { PlayButtons(ink: ground.ink, ground: ground.isDark ? .black : .white, play: play, shuffle: shuffle) }
    @ViewBuilder private func words(_ side: TextAlignment, _ size: Double) -> some View {
        Text(title).headline(size).multilineTextAlignment(side).lineLimit(3).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
        under().padding(.top, 2)
        Text(meta).font(.subheadline).opacity(0.75).monospacedDigit().multilineTextAlignment(side).padding(.top, 4)
    }
}

/// The bar above such a page: over the colour it's empty and takes the ink that can be read there; below it says the name.
private struct HeroBar<Buttons: View>: ViewModifier {
    var title: String
    var ground: Ground
    var isOn = true
    @ViewBuilder var buttons: () -> Buttons
    @State private var isPast = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isBroad) private var isBroad
    func body(content: Content) -> some View {
        let isOver = isOn && !isPast
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > (isBroad ? 200 : 270) } action: { _, p in withAnimation(.easeOut(duration: 0.15)) { isPast = p } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(isOver ? (ground.isDark ? .dark : .light) : scheme, for: .navigationBar)
            .pageBar(isOver ? nil : (title, ""), scheme: isOver ? (ground.isDark ? .dark : .light) : scheme, buttons)
            .background(Color.page)
    }
}

/// What was just done, with the way back. Stands above the tabs on every page.
struct Toast: View {
    @Environment(Place.self) private var place
    @Environment(\.hasColumn) private var hasColumn
    var body: some View {
        if let m = place.message, hasColumn || !(place.isTyping || place.isSplit) {
            HStack(spacing: 14) {
                Text(m.text).font(.subheadline.weight(.medium)).lineLimit(2)
                if m.canUndo { Button("Undo") { place.undo() }.font(.subheadline.weight(.bold)).buttonStyle(.plain).frame(minHeight: 44).contentShape(.rect) }
            }
            .padding(.horizontal, Fit.side).frame(minHeight: 46).glassEffect(.regular.interactive(), in: .capsule).padding(.horizontal, 24).padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

private struct ShelfTitle: View {
    var text: String
    var body: some View { Text(text).headline(24).padding(.horizontal, Fit.side).padding(.top, 30).padding(.bottom, 12).accessibilityAddTraits(.isHeader) }
}

private struct AlbumShelf: View {
    var albums: [Album]
    @Environment(\.isBroad) private var isBroad
    @Environment(Place.self) private var place
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(albums) { a in
                    Button { place.open(.album(a.id)) } label: { AlbumTile(album: a).frame(width: isBroad ? 176 : 148) }.buttonStyle(.plain).contextMenu { SongMenu(songs: a.songs) }
                }
            }
            .padding(.horizontal, Fit.side)
        }
        .scrollIndicators(.hidden)
    }
}
private struct AlbumTile: View {
    var album: Album
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Cover(album: album, size: .full).padding(.bottom, 6)
            Text(album.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(album.artist ?? "").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }
        .multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

// MARK: Home

struct HomePage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.isBroad) private var isBroad
    @State private var deleting: SavedPlaylist?

    var body: some View {
        // The one put on last stands on top, the others follow.
        let last = model.recent.first { r in r.kind == .playlist && model.playlists.contains { $0.id == r.id } }?.id
        let top = model.playlists.first { $0.id == last } ?? model.playlists.first { !$0.songIDs.isEmpty }
        let others = model.playlists.filter { $0.id != top?.id }, heard = model.recentSongs(6)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !place.isPhone { Text("Home").headline(44).padding(.horizontal, Fit.side).padding(.bottom, 10).accessibilityAddTraits(.isHeader) }
                if place.isPhone { Standing().padding(.horizontal, Fit.side - 16).padding(.top, -8) }
                if let top { Feature(playlist: top, isLast: top.id == last, delete: { deleting = top }) } else { First() }
                LazyVGrid(columns: tiles(isBroad ? 168 : 150, isBroad ? 20 : 14), alignment: .leading, spacing: isBroad ? 28 : 22) {
                    ForEach(others) { p in
                        Button { place.open(.playlist(p.id)) } label: { tile(p) }.buttonStyle(.plain).contextMenu { PlaylistMenu(playlist: p, delete: { deleting = p }) }
                    }
                    if top != nil, place.isPhone {
                        Button { place.newPlaylist() } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Rectangle().fill(Color.fill).aspectRatio(1, contentMode: .fit).overlay { Image(systemName: "plus").font(.system(size: 34, weight: .medium)).foregroundStyle(.secondary) }
                                Text("New Playlist").font(.subheadline.weight(.semibold))
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Fit.side).padding(.top, top == nil ? 0 : 24)
                if !heard.isEmpty {
                    ShelfTitle(text: "Heard last")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: isBroad ? 2 : 1), spacing: 0) {
                        ForEach(heard) { s in Button { place.perform(.play, [s]) } label: { SongLine(song: s, isNow: model.isNow(s)).environment(\.isWide, false) }.buttonStyle(.plain).contextMenu { SongMenu(songs: [s]) } }
                    }
                    .padding(.horizontal, Fit.side - 8)
                }
                ShelfTitle(text: "New in your library")
                AlbumShelf(albums: model.newest(12))
            }
            .padding(.bottom, 24)
        }
        .background(Color.page).navigationTitle(place.isPhone ? "Playlists" : "")
        .pageBar(nil) { Button("New Playlist", systemImage: "plus") { place.newPlaylist() }; if place.isPhone { SettingsButton() } }
        .deletes($deleting)
    }

    private func tile(_ p: SavedPlaylist) -> some View {
        let songs = model.songs(p), plays = model.queue.source?.kind == .playlist && model.queue.source?.id == p.id
        return VStack(alignment: .leading, spacing: 2) {
            Mosaic(albums: model.sleeves(songs)).padding(.bottom, 6)
            HStack(spacing: 5) { if plays { Bars().foregroundStyle(Color.needle) }; Text(p.name).font(.subheadline.weight(.semibold)).lineLimit(1) }
            Text(Say.count(songs.count, "song")).font(.footnote).foregroundStyle(.secondary)
        }
        .contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// The playlist put on last, in the colour of its first sleeve.
private struct Feature: View {
    var playlist: SavedPlaylist
    var isLast: Bool
    var delete: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isBroad) private var isBroad
    @Environment(\.isWide) private var isWide
    @State private var edge: Ground?
    var body: some View {
        let songs = model.songs(playlist), albums = model.sleeves(songs), source = QueueSource(.playlist, id: playlist.id, title: playlist.name)
        let g = (edge ?? .plain).fitting(isDark: scheme == .dark), plays = model.queue.source == source && model.isPlaying
        Button { place.open(.playlist(playlist.id)) } label: {
            Group {
                if isBroad { HStack(spacing: 0) { Mosaic(albums: albums).frame(width: isWide ? 250 : 200, height: isWide ? 250 : 200); words(songs, g, isWide ? 44 : 34).padding(10) } }
                else {
                    VStack(alignment: .leading, spacing: 0) {
                        // A row of sleeves, as they stand in the list.
                        HStack(spacing: 0) { ForEach(albums.prefix(3)) { Cover(album: $0, size: .full) } }
                        words(songs, g, 30)
                    }
                }
            }
            .foregroundStyle(g.ink).background(g.color).clipShape(.rect(cornerRadius: 22)).contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain).contextMenu { PlaylistMenu(playlist: playlist, delete: delete) }
        .overlay(alignment: .bottomTrailing) {
            Button(plays ? "Pause \(playlist.name)" : "Play \(playlist.name)", systemImage: plays ? "pause.fill" : "play.fill") { run { if model.queue.source == source { await model.toggle() } else { await model.play(source, songs) } } }
                .labelStyle(.iconOnly).font(.system(size: 22, weight: .semibold)).foregroundStyle(g.color).frame(width: 58, height: 58).background(g.ink, in: .circle).contentShape(.circle)
                .buttonStyle(.plain).disabled(songs.isEmpty).padding(18)
        }
        .padding(.horizontal, Fit.side).padding(.top, 6).edge(of: albums.first, $edge).animation(.easeOut(duration: 0.3), value: edge)
    }
    private func words(_ songs: [Song], _ g: Ground, _ size: Double) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(isLast ? "Last played" : "Playlist").font(.footnote.weight(.medium)).opacity(0.75)
                Text(playlist.name).headline(size).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                Text(AppModel.sum(songs)).font(.subheadline).opacity(0.75).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: 58, height: 58)
        }
        .padding(18)
    }
}

/// Before there's a playlist, the library itself makes the invitation.
private struct First: View {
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

// MARK: Library

struct LibraryPage: View {
    /// Songs, albums or artists.
    var shelf: Page
    enum Order: String, CaseIterable { case title = "Title", artist = "Artist", added = "Recently added" }
    private struct Part: Identifiable { var id: String; var songs: [Song] }
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.isBroad) private var isBroad
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("libraryOrder") private var order = Order.title
    @State private var parts: [Part] = []
    @State private var albums: [Album] = []

    var body: some View {
        Group {
            switch shelf {
            case .albums: albumPage
            case .artists: artistPage
            default: songPage
            }
        }
        .background(Color.page).navigationTitle(place.isPhone ? "Library" : "")
        .pageBar(nil) {
            if shelf != .artists { Menu("Sort", systemImage: "arrow.up.arrow.down") { Picker("Sort", selection: $order) { ForEach(Order.allCases, id: \.self) { Text($0.rawValue) } } } }
            if place.isPhone { SettingsButton() }
        }
        .task(id: Key(order: order, fetched: model.catalogue.fetched)) { arrange() }
    }
    private struct Key: Equatable { var order: Order; var fetched: Date? }

    private static func letter(_ s: String) -> String {
        guard let c = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).first(where: { $0.isLetter || $0.isNumber }) else { return "#" }
        return c.isASCII && c.isLetter ? c.uppercased() : "#"
    }
    private func arrange() {
        let all = model.catalogue.albums
        func group(_ s: [Song], _ by: (Song) -> String) -> [Part] {
            let sorted = s.map { (by($0), $0) }.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
            let d = Dictionary(grouping: sorted) { Self.letter($0.0) }
            // Letters first, whatever else there is at the end.
            return d.keys.sorted { ($0 == "#" ? "~" : $0) < ($1 == "#" ? "~" : $1) }.map { k in Part(id: k, songs: d[k]!.map(\.1)) }
        }
        switch order {
        case .title: parts = group(all.flatMap(\.songs)) { $0.title }; albums = all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .artist: parts = group(all.flatMap(\.songs)) { $0.artist ?? "" }; albums = all
        case .added: albums = model.newest(all.count); parts = [Part(id: "", songs: albums.flatMap(\.songs))]
        }
    }

    /// Scrolls away with the page. In a bar of its own it would blur the title above it.
    @ViewBuilder private var head: some View {
        @Bindable var place = place
        if place.isPhone { Picker("Show", selection: $place.shelf) { Text("Songs").tag(Page.songs); Text("Albums").tag(Page.albums); Text("Artists").tag(Page.artists) }.pickerStyle(.segmented) }
        else { Text(shelf == .songs ? "Songs" : shelf == .albums ? "Albums" : "Artists").headline(44).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
    }
    private var songPage: some View {
        List {
            head.padding(.horizontal, 8).padding(.bottom, 4).plainRow()
            HStack(spacing: 12) {
                Text(AppModel.sum(parts.flatMap(\.songs))).small().monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
                Button { run { await model.shuffle(QueueSource(.songs, id: "all", title: "All songs"), parts.flatMap(\.songs)) } } label: { if type.isAccessibilitySize { Image(systemName: "shuffle") } else { Label("Shuffle", systemImage: "shuffle") } }.buttonStyle(CapsuleButton()).accessibilityLabel("Shuffle")
            }
            .padding(.horizontal, 8).padding(.vertical, 6).plainRow()
            ForEach(parts) { p in
                Section {
                    ForEach(p.songs) { s in
                        Button { place.perform(.play, [s]) } label: { SongLine(song: s, isNow: model.isNow(s)) }.buttonStyle(.plain).plainRow()
                            .swipeActions(edge: .leading) { SwipeCommands(songs: [s]) }.contextMenu { Button("Play") { place.perform(.play, [s]) }; SongMenu(songs: [s]) }
                    }
                }
                .sectionIndexLabel(p.id.isEmpty ? nil : Text(p.id))
            }
        }
        .environment(\.rowEnd, order == .added ? 0 : 16).songList().listSectionSpacing(0).listSectionIndexVisibility(order == .added ? .hidden : .visible)
    }
    private var albumPage: some View {
        ScrollView {
            head.padding(.horizontal, Fit.side)
            LazyVGrid(columns: tiles(isBroad ? 168 : 150, isBroad ? 20 : 14), alignment: .leading, spacing: isBroad ? 28 : 22) {
                ForEach(albums) { a in Button { place.open(.album(a.id)) } label: { AlbumTile(album: a) }.buttonStyle(.plain).contextMenu { Button("Play") { run { await model.play(a) } }; SongMenu(songs: a.songs) } }
            }
            .padding(.horizontal, Fit.side).padding(.top, 12).padding(.bottom, 24)
        }
    }
    private var artistPage: some View {
        ScrollView {
            head.padding(.horizontal, Fit.side).padding(.bottom, 8)
            LazyVGrid(columns: isBroad ? tiles(220, 20) : [GridItem(.flexible())], spacing: isBroad ? 10 : 0) {
                ForEach(model.catalogue.artists) { a in
                    Button { place.open(.artist(a.id)) } label: {
                        HStack(spacing: 14) {
                            Cover(album: model.catalogue.albums(by: a).first).frame(width: isBroad ? 72 : 52, height: isBroad ? 72 : 52)
                            VStack(alignment: .leading, spacing: 1) { Text(a.name).fontWeight(.medium).lineLimit(isBroad ? 2 : 1).multilineTextAlignment(.leading); Text(Say.count(a.albumIDs.count, "album")).small() }
                            Spacer(minLength: 0); if !isBroad { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
                        }
                        .frame(minHeight: isBroad ? 80 : 66).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Fit.side).padding(.bottom, 24)
        }
    }
}

// MARK: Playlist, album, artist

/// A playlist with the line under its last song. While somebody types, the results come in the column beside it. Without one, the
/// list keeps the upper part and the results get the rest.
struct TouchPlaylist: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @Environment(\.hasColumn) private var hasColumn
    @State private var edge: Ground?
    @State private var edit = EditMode.inactive
    @State private var deleting: SavedPlaylist?
    @State private var isRenaming = false
    @State private var name = ""

    var body: some View {
        let isBusy = (place.isTyping || place.isSplit) && place.playlist?.id == playlist.id && !hasColumn
        // Whoever moves songs wants to see songs.
        let hasHead = !isBusy && !(edit.isEditing && place.isPhone)
        let songs = model.songs(playlist), albums = model.sleeves(songs), source = QueueSource(.playlist, id: playlist.id, title: playlist.name)
        let ground = (edge ?? .plain).fitting(isDark: scheme == .dark)
        GeometryReader { g in
            VStack(spacing: 0) {
                PlaylistList(playlist: playlist, header: {
                    if hasHead {
                        Hero(albums: albums, title: playlist.name, meta: AppModel.sum(songs) + (playlist.isReadOnly ? " · Can't be changed here" : ""), ground: ground, hasSongs: !songs.isEmpty,
                             play: { run { await model.play(source, songs) } }, shuffle: { run { await model.shuffle(source, songs) } }) { EmptyView() }.padding(.bottom, 8)
                    }
                }, ending: playlist.isReadOnly || isBusy || edit.isEditing ? nil : AnyView(ending))
                .frame(height: isBusy ? (songs.isEmpty ? 0 : (g.size.height - 54) * 0.45) : nil)
                if isBusy { Group { TouchLine(prompt: songs.isEmpty ? "Type the first song" : "Add a song", startsFocused: true).padding(.horizontal, Fit.side - 8); TouchResults() } }
            }
            .animation(.easeOut(duration: 0.2), value: isBusy)
        }
        .environment(\.editMode, $edit).edge(of: albums.first, $edge)
        .modifier(HeroBar(title: playlist.name, ground: ground, isOn: hasHead) {
            if isBusy { Button("Done") { place.endTyping() } }
            else if edit.isEditing {
                if place.selectedCount > 0 { Button("Remove \(place.selectedCount)") { place.removeSelected() } }
                Button("Done") { edit = .inactive }
            } else {
                if !playlist.isReadOnly { Button("Add Songs", systemImage: "plus") { type() } }
                Menu("More", systemImage: "ellipsis") {
                    if !playlist.isReadOnly { Button("Move and Remove Songs", systemImage: "line.3.horizontal") { edit = .active }; Button("Rename…", systemImage: "pencil") { name = playlist.name; isRenaming = true } }
                    PlaylistMenu(playlist: playlist, delete: { deleting = playlist })
                }
            }
        })
        .alert("Rename playlist", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Rename") { if !name.isEmpty { model.changePlaylist(playlist.id, "Rename") { $0.name = name } } }
            Button("Cancel", role: .cancel) {}
        }
        .deletes($deleting)
    }
    private func type() { place.isTyping = true }
    private var ending: some View {
        HStack(spacing: 12) {
            Button { type() } label: {
                HStack(spacing: 12) { Image(systemName: "plus").font(.body.weight(.medium)).frame(width: Fit.cover, height: Fit.cover).background(Color.fill); Text("Add a song").fontWeight(.medium); Spacer(minLength: 0) }.padding(.leading, 36).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel("Add a song")
            if place.canSuggest { Button("Suggest") { place.isTyping = true; place.suggest() }.buttonStyle(CapsuleButton()) }
        }
        .padding(.horizontal, 8).frame(minHeight: Fit.row)
    }
}

struct TouchAlbum: View {
    var album: Album
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var edge: Ground?
    var body: some View {
        let source = QueueSource(.album, id: album.id, title: album.name), ground = (edge ?? .plain).fitting(isDark: scheme == .dark)
        List {
            Hero(albums: [album], title: album.name, meta: "\(album.year.map { "\($0) · " } ?? "")\(AppModel.sum(album.songs))", ground: ground, play: { run { await model.play(album) } }, shuffle: { run { await model.shuffle(source, album.songs) } }) {
                Button(album.artist ?? "") { if let s = album.songs.first, let id = model.artistID(s) { place.open(.artist(id)) } }.font(.title3.weight(.medium)).buttonStyle(.plain)
            }
            .edgeRow()
            ForEach(Array(album.songs.enumerated()), id: \.element.id) { i, s in
                Button { run { await model.play(source, album.songs, at: i) } } label: { SongLine(song: s, number: s.track ?? i + 1, isNow: model.isNow(s), showsAlbum: false, showsCover: false) }.buttonStyle(.plain).plainRow()
                    .swipeActions(edge: .leading) { SwipeCommands(songs: [s]) }.contextMenu { SongMenu(songs: [s]) }
            }
        }
        .songList().edge(of: album, $edge).modifier(HeroBar(title: album.name, ground: ground) {
            Menu("More", systemImage: "ellipsis") {
                SongMenu(songs: album.songs)
                Divider()
                Button(model.isKept(source) ? "Don't Keep on This \(Say.device)" : "Keep on This \(Say.device)", systemImage: "arrow.down.circle") { run { if model.isKept(source) { await model.release(source) } else { await model.keep(source) } } }
            }
        })
    }
}

struct TouchArtist: View {
    var artist: Catalogue.ArtistEntry
    @Environment(\.isBroad) private var isBroad
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let albums = model.catalogue.albums(by: artist), songs = albums.flatMap(\.songs), source = QueueSource(.artist, id: artist.id, title: artist.name)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(artist.name).headline((artist.name.count > 24 ? 36 : 46) + (isBroad ? 14 : 0)).lineLimit(3).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Text("\(Say.count(albums.count, "album")) · \(AppModel.sum(songs))").small().monospacedDigit().padding(.top, 2).padding(.bottom, 18)
                PlayButtons(play: { run { await model.play(source, songs) } }, shuffle: { run { await model.shuffle(source, songs) } }).frame(maxWidth: isBroad ? 340 : .infinity).padding(.bottom, 26)
                LazyVGrid(columns: tiles(isBroad ? 200 : 150, isBroad ? 20 : 14), alignment: .leading, spacing: 22) {
                    ForEach(albums) { a in
                        Button { place.open(.album(a.id)) } label: {
                            VStack(alignment: .leading, spacing: 2) { Cover(album: a, size: .full).padding(.bottom, 6); Text(a.name).font(.subheadline.weight(.semibold)).lineLimit(1); Text(a.year.map(String.init) ?? Say.count(a.songs.count, "song")).font(.footnote).foregroundStyle(.secondary) }.contentShape(.rect)
                        }
                        .buttonStyle(.plain).contextMenu { SongMenu(songs: a.songs) }
                    }
                }
            }
            .padding(.horizontal, Fit.side).padding(.top, 4).padding(.bottom, 24)
        }
        .background(Color.page).navigationBarTitleDisplayMode(.inline).pageBar(nil) { EmptyView() }
    }
}

struct SettingsButton: View {
    @Environment(Place.self) private var place
    var body: some View { Button("Settings", systemImage: "gearshape") { place.showsSettings = true } }
}

/// Upright, the iPad has no column at its side, so what plays and what comes next lie under the page: side by side, or as one bar
/// where the sidebar leaves less room.
struct Dock: View {
    var space: Namespace.ID
    var isLarge: Bool
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var edge: Ground?
    var body: some View {
        let g = (edge ?? .plain).fitting(isDark: scheme == .dark)
        if let s = model.currentSong {
            Group {
                if isLarge {
                    HStack(alignment: .top, spacing: 0) {
                        HStack(alignment: .center, spacing: 20) {
                            sleeve(196)
                            VStack(alignment: .leading, spacing: 0) {
                                names(s, 26); Spacer(minLength: 8)
                                SeekBar(height: 5, isStacked: true); Transport(size: 26, gap: 30).frame(maxWidth: .infinity).padding(.top, 6)
                            }
                            .frame(height: 196)
                        }
                        .padding(20).frame(maxWidth: .infinity)
                        Upcoming().frame(width: 260, height: 200, alignment: .top).padding(.vertical, 18).padding(.trailing, 18)
                    }
                } else {
                    HStack(spacing: 16) {
                        sleeve(84)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 12) { names(s, 20).frame(maxWidth: .infinity, alignment: .leading); Transport(size: 22, gap: 22); queueButton }
                            SeekBar(height: 4)
                        }
                    }
                    .padding(14)
                }
            }
            .foregroundStyle(g.ink, g.ink.opacity(0.75), g.ink.opacity(0.3)).background(g.color, in: .rect(cornerRadius: 24)).environment(\.colorScheme, g.isDark ? .dark : .light)
            .padding(.horizontal, 14).padding(.bottom, 10).edge(of: model.currentAlbum, $edge).animation(.easeOut(duration: 0.4), value: edge)
        }
    }
    private func sleeve(_ side: Double) -> some View {
        Button { place.showsPlayer = true } label: { Cover(album: model.currentAlbum, size: .full).frame(width: side, height: side) }.buttonStyle(.plain).matchedTransitionSource(id: "sleeve", in: space).accessibilityLabel("Now Playing")
    }
    private func names(_ s: Song, _ size: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) { Text(s.title).headline(size).lineLimit(isLarge ? 2 : 1); Text(s.artist ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
    }
    private var queueButton: some View { Button("Queue", systemImage: "list.bullet") { place.open(.upNext) }.labelStyle(.iconOnly).font(.system(size: 19, weight: .medium)).buttonStyle(.plain).frame(width: 44, height: 44).contentShape(.rect) }

    /// The next few songs. The whole queue is a tap away.
    private struct Upcoming: View {
        @Environment(AppModel.self) private var model
        @Environment(Place.self) private var place
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Button { place.open(.upNext) } label: { HStack { Text("Up next").fontWeight(.semibold); Spacer(); Text("Queue").foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }.contentShape(.rect) }.buttonStyle(.plain).padding(.bottom, 8)
                ForEach(model.queue.upcoming.prefix(4)) { e in
                    if let s = model.catalogue.song(e.songID) {
                        Button { run { await model.jump(to: e.id) } } label: {
                            HStack(spacing: 10) { Cover(album: model.album(of: s)).frame(width: 36, height: 36); VStack(alignment: .leading, spacing: 0) { Text(s.title).font(.subheadline.weight(.medium)); Text(s.artist ?? "").font(.footnote).foregroundStyle(.secondary) }.lineLimit(1); Spacer(minLength: 0) }.frame(height: 43).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

extension View {
    /// A row from one edge of the screen to the other.
    func edgeRow() -> some View { listRowSeparator(.hidden).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
}
#endif
