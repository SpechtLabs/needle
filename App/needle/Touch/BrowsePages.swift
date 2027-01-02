#if os(iOS)
import AppCore
import Library
import OpenSubsonic
import SwiftUI

// The library, playlists, albums and artists on iPhone and iPad. A page asks how wide it is: a wide one puts things side by
// side instead of making them larger.

// MARK: Parts

/// The head of a playlist, an album or an artist: a field in the colour of the sleeve, from the top of the screen to the first song.
struct Hero<Under: View>: View {
    @Environment(\.sides) private var sides
    var albums: [Album]
    var title: String, meta: String
    var ground: Ground
    var hasSongs = true
    /// Without a name of its own yet, and without a song to play.
    var isPale = false, isReady = true
    /// A smaller cover, where the songs matter more.
    var isSmall = false, isPlaying = false
    /// How far its download is, under the rest.
    var standing: String?
    var play: () -> Void, shuffle: () -> Void
    var save: (() -> Void)?
    var savesInstead = false
    /// Whose it is, or who else has it.
    var company: String?
    /// The button about that, with its name.
    var share: (name: String, act: () -> Void)?
    @ViewBuilder var under: () -> Under
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.isBroad) private var isBroad
    @Environment(\.isWide) private var isWide
    /// A phone on its side has room for the head or for the bars, unless the head is small.
    @Environment(\.verticalSizeClass) private var tall
    var body: some View {
        let side = tall == .compact ? 132.0 : isWide ? 232 : 196
        Group {
            if isBroad {
                HStack(alignment: .bottom, spacing: 28) {
                    Mosaic(albums: albums).frame(width: side, height: side)
                    VStack(alignment: .leading, spacing: 0) {
                        words(.leading, tall == .compact ? 32 : title.count > 30 ? 34 : isWide ? 52 : 40)
                        if hasSongs { buttons.frame(maxWidth: 340).padding(.top, tall == .compact ? 10 : 20) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 14)
            } else {
                VStack(spacing: 0) {
                    let size = isSmall ? type.isAccessibilitySize ? 96.0 : 132 : type.isAccessibilitySize ? 150 : 236
                    Mosaic(albums: albums).frame(width: size, height: size).padding(.bottom, isSmall ? 14 : 20)
                    words(.center, title.count > 26 ? 30 : 38)
                    if hasSongs { buttons.padding(.top, 18) }
                }
                .padding(.bottom, 10)
            }
        }
        .padding(.bottom, 42).foregroundStyle(ground.ink).padding(.horizontal, Fit.side).padding(.top, 8).frame(maxWidth: .infinity)
        .background { VStack(spacing: 0) { ground.color; LinearGradient(colors: [ground.color, .page], startPoint: .top, endPoint: .bottom).frame(height: 48) }.padding(.top, -600).padding(.leading, -sides.leading).padding(.trailing, -sides.trailing) }
    }
    private var buttons: some View { PlayButtons(ink: ground.ink, ground: ground.isDark ? .black : .white, play: play, shuffle: shuffle, savesInstead: savesInstead, save: save, isPlaying: isPlaying, share: share).disabled(!isReady) }
    @ViewBuilder private func words(_ side: TextAlignment, _ size: Double) -> some View {
        Text(title).headline(size).multilineTextAlignment(side).lineLimit(3).minimumScaleFactor(0.6).opacity(isPale ? 0.45 : 1).accessibilityAddTraits(.isHeader)
        under().multilineTextAlignment(side).padding(.top, 2)
        Text([meta, standing].compactMap(\.self).joined(separator: " · ")).font(.subheadline).opacity(0.75).monospacedDigit().multilineTextAlignment(side).padding(.top, 4).contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: standing)
        if let company { Text(company).font(.subheadline).opacity(0.75).multilineTextAlignment(side).padding(.top, 1) }
    }
}

/// The bar above such a page: over the colour it's empty and takes the ink that can be read there; below it says the name.
struct HeroBar<Buttons: View>: ViewModifier {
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
            .pageBar(isOver ? nil : (title, ""), scheme: isOver ? (ground.isDark ? .dark : .light) : scheme, isColoured: isOver, buttons)
            .background(Color.page)
    }
}

/// What was just done, with the way back. Stands above the tabs on every page.
struct Toast: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        // The queue's sheet says it itself.
        if let m = place.message, !(m.save != nil && place.page == .home && !(place.isPhone && place.tab == .library)), !(place.isTyping || place.isSplit || place.showsQueue || place.isOnDraft && m.open == nil && !place.showsPlayer) {
            Group {
                if let id = m.save, let d = model.composer.draft(id) { Kept(draft: d) } else {
                    HStack(spacing: 14) {
                        Text(m.text).font(.subheadline.weight(.medium)).lineLimit(2)
                        if m.canUndo { Button("Undo") { place.undo() }.font(.subheadline.weight(.bold)).buttonStyle(.plain).frame(minHeight: 44).contentShape(.rect) }
                        if let p = m.open { Button("Open") { place.open(p) }.font(.subheadline.weight(.bold)).buttonStyle(.plain).frame(minHeight: 44).contentShape(.rect) }
                    }
                    .padding(.horizontal, Fit.side).frame(minHeight: 46).background { Capsule().fill(Color.page).stroke(Color.hair).shadow(color: .black.opacity(0.18), radius: 14, y: 4) }.padding(.horizontal, 24).padding(.bottom, 10)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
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
        .background(Color.page).navigationTitle(place.isPhone ? name : "")
        .pageBar(nil) {
            if place.isPhone, shelf != .artists { sorting }
        }
        .task(id: Key(order: order, fetched: model.catalogue.fetched)) { arrange() }
    }
    private var name: String { shelf == .songs ? "Songs" : shelf == .albums ? "Albums" : "Artists" }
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
        if !place.isPhone {
            // On the line of the title, so that every page has its title at the same height.
            HStack {
                Text(name).headline(44).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if shelf != .artists { sorting.labelStyle(.iconOnly).buttonStyle(RoundButton()).frame(height: 44) }
            }
        }
    }
    private var sorting: some View { Menu("Sort", systemImage: "arrow.up.arrow.down") { Picker("Sort", selection: $order) { ForEach(Order.allCases, id: \.self) { Text($0.rawValue) } } } }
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
            LazyVGrid(columns: tiles(150, isBroad ? 20 : 14), alignment: .leading, spacing: isBroad ? 28 : 22) {
                ForEach(albums) { a in Button { place.open(.album(a.id)) } label: { Tile(a.name, a.artist ?? "", mark: model.mark(.init(.album, id: a.id, title: ""))) { Cover(album: a, size: .full) } }.buttonStyle(.plain).contextMenu { Button("Play") { run { await model.play(a) } }; SongMenu(songs: a.songs) } }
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
    @Environment(\.isCovered) private var isCovered
    @State private var edge: Ground?
    @State private var edit = EditMode.inactive
    @State private var deleting: SavedPlaylist?
    @State private var renaming: SavedPlaylist?
    @ScaledMetric(relativeTo: .body) private var row = Fit.row

    var body: some View {
        let isBusy = (place.isTyping || place.isSplit) && place.playlist?.id == playlist.id && !hasColumn && !isCovered
        // Whoever moves songs wants to see songs.
        let hasHead = !isBusy && !(edit.isEditing && place.isPhone)
        let songs = model.songs(playlist), albums = model.sleeves(songs), source = QueueSource(.playlist, id: playlist.id, title: playlist.name)
        let ground = (edge ?? .plain).fitting(isDark: scheme == .dark)
        GeometryReader { g in
            VStack(spacing: 0) {
                PlaylistList(playlist: playlist, header: {
                    if hasHead {
                        Hero(albums: albums, title: playlist.name, meta: AppModel.sum(songs) + (playlist.isReadOnly && playlist.from == nil ? " · Can't be changed here" : ""), ground: ground, hasSongs: !songs.isEmpty, isPlaying: model.plays(source), standing: model.standing(source),
                             play: { run { await model.playOrPause(source, songs) } }, shuffle: { run { await model.shuffle(source, songs) } }, company: model.company(playlist), share: model.shareLabel(playlist).map { ($0, { place.sharing = .share(playlist.id) }) }) { if let about = playlist.sentence { Text(about).font(.subheadline).fixedSize(horizontal: false, vertical: true) } }.padding(.bottom, 8)
                    }
                }, ending: !playlist.takesSongs || isBusy || edit.isEditing ? nil : AnyView(ending))
                // Grows with the first songs and then stays, so the field doesn't jump when the keyboard comes or goes.
                .frame(height: isBusy ? min(Double(songs.count) * row, (place.isPhone ? 3.0 : 5.0) * row, (g.size.height - 54) * 0.45) : nil)
                if isBusy { Group { TouchLine(prompt: songs.isEmpty ? "Type the first song" : "Add a song", startsFocused: true).padding(.horizontal, Fit.side - 8); TouchResults() } }
            }
            .animation(.easeOut(duration: 0.2), value: isBusy)
        }
        .environment(\.editMode, $edit).edge(of: albums.first, $edge)
        .toolbarBackgroundVisibility(isBusy ? .visible : .automatic, for: .navigationBar).toolbarBackground(Color.page, for: .navigationBar)
        .modifier(HeroBar(title: playlist.name, ground: ground, isOn: hasHead) {
            if isBusy { Button("Done") { place.endTyping() } }
            else if edit.isEditing {
                if place.selectedCount > 0 { Button("Remove \(place.selectedCount)") { place.removeSelected() } }
                Button("Done") { edit = .inactive }
            } else {
                if !songs.isEmpty { DownloadButton(source: source) }
                if playlist.takesSongs { Button("Add Songs", systemImage: "plus") { type() } }
                Menu("More", systemImage: "ellipsis") {
                    if !playlist.isReadOnly { Button("Edit Songs", systemImage: "line.3.horizontal") { edit = .active }; Divider() }
                    PlaylistMenu(playlist: playlist, rename: { renaming = playlist }, delete: { deleting = playlist })
                }
            }
        })
        .renames($renaming).deletes($deleting)
    }
    private func type() { place.isTyping = true }
    private var ending: some View {
        HStack(spacing: 12) {
            Button { type() } label: {
                HStack(spacing: 12) { Image(systemName: "plus").font(.body.weight(.medium)).frame(width: Fit.cover, height: Fit.cover).background(Color.fill); Text(playlist.from.map { "Add a song, and \($0.owner.name) gets it too" } ?? "Add a song").fontWeight(.medium).multilineTextAlignment(.leading); Spacer(minLength: 0) }.padding(.leading, 36).contentShape(.rect)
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
            Hero(albums: [album], title: album.name, meta: "\(album.year.map { "\($0) · " } ?? "")\(AppModel.sum(album.songs))", ground: ground, isPlaying: model.plays(source), standing: model.standing(source), play: { run { await model.playOrPause(source, album.songs) } }, shuffle: { run { await model.shuffle(source, album.songs) } }) {
                Button(album.artist ?? "") { if let s = album.songs.first, let id = model.artistID(s) { place.open(.artist(id)) } }.font(.title3.weight(.medium)).buttonStyle(.plain)
            }
            .edgeRow()
            ForEach(Array(album.songs.enumerated()), id: \.element.id) { i, s in
                Button { run { await model.play(source, album.songs, at: i) } } label: { SongLine(song: s, number: s.track ?? i + 1, isNow: model.isNow(s), showsAlbum: false, showsCover: false) }.buttonStyle(.plain).plainRow()
                    .swipeActions(edge: .leading) { SwipeCommands(songs: [s]) }.contextMenu { SongMenu(songs: [s]) }
            }
        }
        .songList().edge(of: album, $edge).modifier(HeroBar(title: album.name, ground: ground) {
            DownloadButton(source: source)
            Menu("More", systemImage: "ellipsis") {
                SongMenu(songs: album.songs)
            }
        })
    }
}

/// Every song with a heart, the last one given on top.
struct TouchFavorites: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var edge: Ground?
    var body: some View {
        let songs = model.lovedSongs, albums = model.sleeves(songs), ground = (edge ?? .plain).fitting(isDark: scheme == .dark)
        List {
            Hero(albums: albums, title: "Favorites", meta: songs.isEmpty ? "Tap a heart in the player to keep a song here" : AppModel.sum(songs), ground: ground, hasSongs: !songs.isEmpty, isPlaying: model.plays(HomePage.favorites), standing: model.standing(HomePage.favorites), play: { run { await model.playOrPause(HomePage.favorites, songs) } }, shuffle: { run { await model.shuffle(HomePage.favorites, songs) } }) { EmptyView() }.edgeRow()
            ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                Button { run { await model.play(HomePage.favorites, songs, at: i) } } label: { SongLine(song: s, isNow: model.isNow(s)) }.buttonStyle(.plain).plainRow()
                    .swipeActions(edge: .leading) { SwipeCommands(songs: [s]) }
                    .swipeActions(edge: .trailing) { Button("Remove", systemImage: "heart.slash", role: .destructive) { model.love([s], false) }.labelStyle(.iconOnly).tint(.red) }.contextMenu { SongMenu(songs: [s]) }
            }
        }
        .songList().edge(of: albums.first, $edge).modifier(HeroBar(title: "Favorites", ground: ground) { if !songs.isEmpty { DownloadButton(source: HomePage.favorites) } })
    }
}

struct TouchArtist: View {
    var artist: Catalogue.ArtistEntry
    @Environment(\.isBroad) private var isBroad
    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var edge: Ground?
    var body: some View {
        let albums = model.catalogue.albums(by: artist), songs = albums.flatMap(\.songs), source = QueueSource(.artist, id: artist.id, title: artist.name)
        let ground = (edge ?? .plain).fitting(isDark: scheme == .dark)
        List {
            Hero(albums: albums, title: artist.name, meta: "\(Say.count(albums.count, "album")) · \(AppModel.sum(songs))", ground: ground, hasSongs: !songs.isEmpty,
                 isPlaying: model.plays(source), play: { run { await model.playOrPause(source, songs) } }, shuffle: { run { await model.shuffle(source, songs) } }) { EmptyView() }.edgeRow()
            // One album is on the page already, as its songs.
            if albums.count > 1 {
                VStack(alignment: .leading, spacing: 0) {
                    ShelfTitle(text: "Albums").padding(.top, -26)
                    Shelf { ForEach(albums) { a in Button { place.open(.album(a.id)) } label: { Tile(a.name, a.year.map(String.init) ?? Say.count(a.songs.count, "song"), mark: model.mark(.init(.album, id: a.id, title: ""))) { Cover(album: a, size: .full) }.onShelf(isBroad) }.buttonStyle(.plain).contextMenu { SongMenu(songs: a.songs) } } }
                    ShelfTitle(text: "Songs")
                }
                .edgeRow()
            }
            ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                Button { run { await model.play(source, songs, at: i) } } label: { SongLine(song: s, isNow: model.isNow(s)) }.buttonStyle(.plain).plainRow()
                    .swipeActions(edge: .leading) { SwipeCommands(songs: [s]) }.contextMenu { SongMenu(songs: [s]) }
            }
        }
        .songList().edge(of: albums.first, $edge).modifier(HeroBar(title: artist.name, ground: ground) { Menu("More", systemImage: "ellipsis") { SteerItems(artist: (artist.id, artist.name)) { place.say($0) } } })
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
    @State private var pull = 0.0
    var body: some View {
        let g = (edge ?? .plain).fitting(isDark: scheme == .dark)
        if let s = model.currentSong, !place.isAway || model.isPlaying {
            Group {
                if isLarge {
                    HStack(alignment: .top, spacing: 0) {
                        HStack(alignment: .center, spacing: 20) {
                            sleeve(148)
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(alignment: .top, spacing: 4) { names(s, 24); Spacer(minLength: 0); DeviceButton(side: 40, size: 16).padding(.top, -6) }; Spacer(minLength: 4)
                                SeekBar(height: 5, isStacked: true); Transport(size: 26, gap: 30).frame(maxWidth: .infinity)
                            }
                            .frame(height: 148)
                        }
                        .padding(16).frame(maxWidth: .infinity)
                        Upcoming().frame(width: 260, height: 154, alignment: .top).padding(.vertical, 13).padding(.trailing, 18)
                    }
                } else {
                    HStack(spacing: 16) {
                        sleeve(84)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 12) { names(s, 20).frame(maxWidth: .infinity, alignment: .leading); Transport(size: 22, gap: 22); DeviceButton(side: 40, size: 16); queueButton }
                            SeekBar(height: 4)
                        }
                    }
                    .padding(14)
                }
            }
            .foregroundStyle(g.ink, g.ink.opacity(0.75), g.ink.opacity(0.3)).background(g.color, in: .rect(cornerRadius: 24)).overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(Color.needle, lineWidth: 1.5).allowsHitTesting(false) }.environment(\.colorScheme, g.isDark ? .dark : .light)
            .padding(.horizontal, 14).padding(.bottom, 10).edge(of: model.currentAlbum, $edge).animation(.easeOut(duration: 0.4), value: edge)
            .offset(y: pull).opacity(1 - min(0.6, pull / 200)).transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
    /// Its corners run parallel to the card's, 24 less the space between them.
    private func sleeve(_ side: Double) -> some View {
        Button { place.showsPlayer = true } label: { Cover(album: model.currentAlbum, size: .full).frame(width: side, height: side).clipShape(.rect(cornerRadius: isLarge ? 8 : 10, style: .continuous)) }.buttonStyle(.plain).matchedTransitionSource(id: "sleeve", in: space).accessibilityLabel("Now Playing").modifier(PullAway(moves: $pull))
    }
    private func names(_ s: Song, _ size: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) { Text(s.title).headline(size).lineLimit(isLarge ? 2 : 1); (model.controlled.map { Text("\(s.artist ?? ""), \($0.place)") } ?? Text(s.artist ?? "")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }.contentShape(.rect).modifier(PullAway(moves: $pull))
    }
    private var queueButton: some View { Button("Queue", systemImage: "list.bullet") { place.open(.upNext) }.labelStyle(.iconOnly).font(.system(size: 19, weight: .medium)).buttonStyle(.plain).frame(width: 44, height: 44).contentShape(.rect) }

    /// The next few songs. The whole queue is a tap away.
    private struct Upcoming: View {
        @Environment(AppModel.self) private var model
        @Environment(Place.self) private var place
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Button { place.open(.upNext) } label: { HStack { Text("Up next").fontWeight(.semibold); Spacer(); Text("Queue").foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }.contentShape(.rect) }.buttonStyle(.plain).padding(.bottom, 8)
                ForEach(model.queue.upcoming.prefix(3)) { e in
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
