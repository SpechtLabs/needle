#if os(iOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// iPhone and iPad. What decides is the width of the window, so a narrow iPad window is a phone.
struct Shell: View {
    @Environment(Place.self) private var place
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.colorScheme) private var scheme
    @Namespace private var space

    var body: some View {
        @Bindable var place = place
        Group { if width == .compact { PhoneShell(space: space) } else { PadShell(space: space) } }
            .environment(\.isWide, false).tint(.primary)
            .onChange(of: width, initial: true) { place.isPhone = width == .compact }
            .fullScreenCover(isPresented: $place.showsPlayer) { PlayerPage(isDark: scheme == .dark).navigationTransition(.zoom(sourceID: "sleeve", in: space)) }
            .sheet(isPresented: Binding { place.showsQueue && !place.showsPlayer } set: { place.showsQueue = $0 }) { QueueSheet() }
            .sheet(isPresented: $place.showsSettings) { NavigationStack { SettingsPage() } }
    }
}

// MARK: Phone

private struct PhoneShell: View {
    var space: Namespace.ID
    @Environment(Place.self) private var place
    var body: some View {
        @Bindable var place = place
        TabView(selection: $place.tab) {
            Tab("Playlists", systemImage: "music.note.list", value: Place.Tab.playlists) { stack(.playlists) { PlaylistsHome() } }
            Tab("Library", systemImage: "square.stack", value: Place.Tab.library) { stack(.library) { LibraryHome() } }
            Tab("Search", systemImage: "magnifyingglass", value: Place.Tab.search, role: .search) { stack(.search) { PhoneSearch() } }
        }
        .tabViewBottomAccessory { MiniPlayer(space: space) }
        .sheet(isPresented: Binding { place.isNaming } set: { if !$0, place.isNaming { place.name("") } }) { NewPlaylistPage().presentationDetents([.medium]) }
    }
    private func stack(_ t: Place.Tab, @ViewBuilder _ root: () -> some View) -> some View {
        NavigationStack(path: Binding { place.paths[t] ?? [] } set: { place.paths[t] = $0 }) { root().navigationDestination(for: Page.self) { PageView(page: $0) } }
    }
}

/// The page behind a name. The same ones on both devices.
struct PageView: View {
    var page: Page
    @Environment(AppModel.self) private var model
    var body: some View {
        Group {
            switch page {
            case .playlist(let id): if let p = model.playlists.first(where: { $0.id == id }) { TouchPlaylistPage(playlist: p).id(id) } else { ContentUnavailableView("This playlist is gone", systemImage: "music.note.list") }
            case .album(let id): if let a = model.catalogue.album(id) { AlbumPage(album: a).id(id) }
            case .artist(let id): if let a = model.catalogue.artists.first(where: { $0.id == id }) { ArtistPage(artist: a).id(id) }
            case .songs: SongsPage()
            case .albums: AlbumsPage()
            case .artists: ArtistsPage()
            case .upNext: TouchQueue(part: .page)
            case .home, .search, .nowPlaying: TouchSearch()
            }
        }
        .modifier(PlainBar(isOn: !hasOwnBar)).background(Color.page).navigationBarTitleDisplayMode(.inline)
    }
    /// These say in the bar what's going on; the others only need the way back.
    private var hasOwnBar: Bool { switch page { case .playlist, .upNext: true; default: false } }
    private struct PlainBar: ViewModifier { var isOn: Bool; func body(content: Content) -> some View { if isOn { content.pageBar(nil) { EmptyView() } } else { content } } }
}

private struct PlaylistsHome: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var name = ""
    @FocusState private var isNaming: Bool
    @State private var deleting: SavedPlaylist?

    var body: some View {
        List {
            // A playlist starts as a name, right here.
            HStack(spacing: 12) {
                Image(systemName: "plus").foregroundStyle(.secondary).frame(width: 46).accessibilityHidden(true)
                TextField(model.playlists.isEmpty ? "Name your first playlist" : "New playlist", text: $name).focused($isNaming).submitLabel(.done)
                    .onSubmit { place.name(name); name = "" }
            }
            .frame(minHeight: 52)
            ForEach(model.playlists) { p in
                NavigationLink(value: Page.playlist(p.id)) { PlaylistRow(playlist: p) }
                    .swipeActions(edge: .leading) { SwipeCommands(songs: model.songs(p)) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) { if !p.isReadOnly { Button("Delete", systemImage: "trash", role: .destructive) { deleting = p }.tint(.red) } }
                    .contextMenu { PlaylistMenu(playlist: p, delete: { deleting = p }) }
            }
            Standing().listRowSeparator(.hidden)
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(Color.page).navigationTitle("Playlists")
        .deletes($deleting)
    }
}

struct PlaylistRow: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    var body: some View {
        let songs = model.songs(playlist), plays = model.queue.source?.kind == .playlist && model.queue.source?.id == playlist.id
        HStack(spacing: 12) {
            Group { if let s = songs.first { Cover(album: model.album(of: s)) } else { Rectangle().fill(Color.fill) } }.frame(width: 46, height: 46).clipShape(.rect(cornerRadius: 3))
            VStack(alignment: .leading, spacing: 1) { Text(playlist.name).fontWeight(.medium).lineLimit(2); Text(AppModel.sum(songs)).small() }
            Spacer(minLength: 0)
            if plays { Bars().foregroundStyle(.secondary) }
        }
        .padding(.vertical, 2)
    }
}

private struct LibraryHome: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        List {
            row("Songs", model.catalogue.albums.reduce(0) { $0 + $1.songs.count }, .songs)
            row("Albums", model.catalogue.albums.count, .albums)
            row("Artists", model.catalogue.artists.count, .artists)
            Standing().listRowSeparator(.hidden)
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(Color.page).navigationTitle("Library")
        .toolbar { Button("Settings", systemImage: "gearshape") { place.showsSettings = true } }
    }
    private func row(_ t: String, _ n: Int, _ p: Page) -> some View {
        NavigationLink(value: p) { HStack { Text(t).fontWeight(.semibold); Spacer(); Text(n.formatted(.number.locale(Locale(identifier: "en")))).foregroundStyle(.secondary) }.frame(minHeight: 40) }
    }
}

/// What plays, above the tabs. A tap opens the player.
struct MiniPlayer: View {
    var space: Namespace.ID
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        HStack(spacing: 10) {
            Button { place.showsPlayer = true } label: {
                HStack(spacing: 10) {
                    if let s = model.preview?.song ?? model.currentSong {
                        Cover(album: model.album(of: s)).frame(width: 34, height: 34).clipShape(.rect(cornerRadius: 4)).matchedTransitionSource(id: "sleeve", in: space)
                        VStack(alignment: .leading, spacing: 0) { Text(s.title).font(.subheadline.weight(.semibold)); Text(model.preview == nil ? s.artist ?? "" : "Listening, your music waits").font(.caption).foregroundStyle(.secondary) }.lineLimit(1)
                    } else { Text("Nothing is playing").foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Opens Now Playing")
            if model.preview != nil { Button("Stop") { run { await model.stopListening() } }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 40) } else {
                Button(model.isPlaying ? "Pause" : "Play", systemImage: model.isPlaying ? "pause.fill" : "play.fill") { run { await model.toggle() } }.frame(width: 40, height: 40).contentShape(.rect)
                Button("Next Song", systemImage: "forward.fill") { run { await model.next() } }.frame(width: 40, height: 40).contentShape(.rect)
            }
        }
        .labelStyle(.iconOnly).buttonStyle(.plain).disabled(model.currentSong == nil && model.preview == nil).padding(.horizontal, 14)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: iPad

private struct PadShell: View {
    var space: Namespace.ID
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place

    var body: some View {
        GeometryReader { window in
        NavigationSplitView(columnVisibility: Binding { place.showsSidebar ? .all : .detailOnly } set: { place.showsSidebar = $0 != .detailOnly }) {
            Sidebar().toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Settings", systemImage: "gearshape") { place.showsSettings = true } } }
        } detail: {
            GeometryReader { g in
                // Upright, even the largest iPad has one column. The keyboard takes height, so only the width counts.
                let hasColumn = window.size.width > 1080 && g.size.width > 680
                HStack(spacing: 0) {
                    page.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if hasColumn {
                        Divider().ignoresSafeArea()
                        Group { if place.isTyping, isList { ResultsColumn() } else { PlayingColumn() } }.padding(.top, place.isTyping && isList ? 0 : -6).frame(width: min(400, max(330, g.size.width * 0.33)))
                    }
                }
                .environment(\.hasColumn, hasColumn)
                .overlay(alignment: .bottom) { if !hasColumn, !place.isTyping { MiniPlayer(space: space).frame(width: 440, height: 56).glassEffect(.regular.interactive(), in: .capsule).padding(.bottom, 8) } }
            }
            .background(Color.page)
            // The system's bar spans both columns and takes the taps meant for the right one.
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .onChange(of: place.page) { if window.size.width < 1080 { place.showsSidebar = false } }
        }
    }
    private var isList: Bool { place.page == .upNext || place.playlist != nil }
    @ViewBuilder private var page: some View { if place.isNaming { NewPlaylistPage() } else { PageView(page: place.page) } }
}

extension EnvironmentValues {
    /// The playing song and the queue stand beside the page, and give their room to the results.
    @Entry var hasColumn = false
}

/// On a wide iPad the results take the right column, so the playlist stays where it is.
private struct ResultsColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); LineField(prompt: "Find a song", startsFocused: true) }
                    .padding(.horizontal, 14).frame(minHeight: 44).background(Color.fill, in: .capsule)
                Button("Done") { place.endTyping() }.buttonStyle(CapsuleButton())
            }
            HStack {
                Text(place.isSuggesting ? "Might fit" : place.isSplit ? Say.count(place.found.count, "song") : " "); Spacer()
                Text(place.playlist.map { "into \($0.name)" } ?? "into the queue").lineLimit(1)
            }
            .small().padding(.top, 10).padding(.bottom, 4)
            TouchResults()
        }
        .padding(.horizontal, 16).padding(.top, 8)
    }
}

// MARK: What both use

/// The buttons above a page: the system's bar on a phone, and on the iPad a bar that belongs to the page alone.
private struct PageBar<Buttons: View>: ViewModifier {
    var title: (String, String)?
    @ViewBuilder var buttons: () -> Buttons
    @Environment(Place.self) private var place
    func body(content: Content) -> some View {
        if place.isPhone {
            content.toolbar {
                if let title { ToolbarItem(placement: .principal) { words(title) } }
                ToolbarItemGroup(placement: .topBarTrailing) { buttons() }
            }
        } else {
            content.safeAreaBar(edge: .top) {
                HStack(spacing: 10) {
                    if !place.showsSidebar { Button("Show Sidebar", systemImage: "sidebar.left") { place.showsSidebar = true }.labelStyle(.iconOnly).buttonStyle(RoundButton()) }
                    if !place.back.isEmpty { Button("Back", systemImage: "chevron.left") { place.goBack() }.labelStyle(.iconOnly).buttonStyle(RoundButton()) }
                    if let title { HStack(alignment: .firstTextBaseline, spacing: 10) { Text(title.0).headline(22); Text(title.1).small() }.lineLimit(1).padding(.leading, 4) }
                    Spacer(minLength: 8)
                    buttons().buttonStyle(RoundButton()).labelStyle(.iconOnly)
                }
                .padding(.horizontal, Fit.margin - 6).padding(.top, 6).padding(.bottom, 4)
            }
        }
    }
    private func words(_ t: (String, String)) -> some View { VStack(spacing: 0) { Text(t.0).headline(18).lineLimit(1); Text(t.1).font(.caption).foregroundStyle(.secondary) } }
}
extension View {
    func pageBar(_ title: (String, String)?, @ViewBuilder _ buttons: @escaping () -> some View) -> some View { modifier(PageBar(title: title, buttons: buttons)) }
}

struct RoundButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.body.weight(.medium)).lineLimit(1).padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44).glassEffect(.regular.interactive(), in: .capsule).opacity(isEnabled ? 1 : 0.4).contentShape(.capsule) }
}

struct CapsuleButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View { c.label.font(.subheadline.weight(.semibold)).lineLimit(1).padding(.horizontal, 14).frame(minHeight: 36).background(c.isPressed ? Color.chosen : .fill, in: .capsule).opacity(isEnabled ? 1 : 0.4).contentShape(.capsule) }
}

/// The two commands a song has everywhere, behind a swipe.
struct SwipeCommands: View {
    var songs: [Song]
    @Environment(Place.self) private var place
    var body: some View {
        Button("Play Next") { place.perform(.next, songs) }.tint(Color(light: 0x1C1B1A, dark: 0x55534F))
        Button("Add to Queue") { place.perform(.queue, songs) }.tint(.gray)
    }
}

struct PlaylistMenu: View {
    var playlist: SavedPlaylist
    var delete: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let source = QueueSource(.playlist, id: playlist.id, title: playlist.name), songs = model.songs(playlist)
        Button("Play", systemImage: "play") { run { await model.play(source, songs) } }.disabled(songs.isEmpty)
        Button("Shuffle", systemImage: "shuffle") { run { await model.shuffle(source, songs) } }.disabled(songs.isEmpty)
        Button("Play Next") { place.perform(.next, songs) }.disabled(songs.isEmpty)
        Button("Add to Queue") { place.perform(.queue, songs) }.disabled(songs.isEmpty)
        Divider()
        Button(model.isKept(source) ? "Don't Keep on This \(Say.device)" : "Keep on This \(Say.device)", systemImage: "arrow.down.circle") { run { if model.isKept(source) { await model.release(source) } else { await model.keep(source) } } }
        Button("Duplicate", systemImage: "plus.square.on.square") { place.open(.playlist(model.makePlaylist(playlist.name + " copy", songs).id)) }
        if !playlist.isReadOnly { Button("Delete…", systemImage: "trash", role: .destructive, action: delete) }
    }
}

private struct Deletes: ViewModifier {
    @Binding var playlist: SavedPlaylist?
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    func body(content: Content) -> some View {
        content.alert("Delete “\(playlist?.name ?? "")”?", isPresented: Binding { playlist != nil } set: { if !$0 { playlist = nil } }) {
            Button("Delete Playlist", role: .destructive) { if let p = playlist { run { await model.deletePlaylist(p.id); if place.page == .playlist(p.id) { place.begin(place.isPhone ? .home : .search) } } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It goes from the server and from your other devices as well. The songs stay in your library.") }
    }
}
extension View { func deletes(_ p: Binding<SavedPlaylist?>) -> some View { modifier(Deletes(playlist: p)) } }
#endif
