#if os(macOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// The window: where to go, the page, and what plays with what comes next.
struct Shell: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var columns: NavigationSplitViewVisibility = .automatic
    @State private var width = 1360.0
    @State private var page = 800.0

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) { Sidebar().navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 300) } detail: {
            HStack(spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.isWide, page > 620).onGeometryChange(for: Double.self) { $0.size.width } action: { page = $0 }
                if width > 900 { Divider().ignoresSafeArea(); PlayingColumn().frame(width: min(360, max(290, width * 0.26))) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if width <= 900 { PlayingBar() } }
            .background(Color.page).ignoresSafeArea(edges: .top)
            .toolbar(removing: .title).toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
    }

    @ViewBuilder private var content: some View {
        switch place.page {
        case _ where place.isNaming: NewPlaylistPage()
        case .search: SearchPage()
        case .upNext: UpNextPage()
        case .playlist(let id): if let p = model.playlists.first(where: { $0.id == id }) { PlaylistPage(playlist: p).id(id) } else { ContentUnavailableView("This playlist is gone", systemImage: "music.note.list") }
        case .songs: SongsPage()
        case .albums: AlbumsPage()
        case .artists: ArtistsPage()
        case .album(let id): if let a = model.catalogue.album(id) { AlbumPage(album: a).id(id) }
        case .artist(let id): if let a = model.catalogue.artists.first(where: { $0.id == id }) { ArtistPage(artist: a).id(id) }
        }
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var renaming: SavedPlaylist?
    @State private var deleting: SavedPlaylist?
    @State private var name = ""

    var body: some View {
        List(selection: Binding<Page?> { place.isNaming ? nil : place.page } set: { if let p = $0 { place.open(p) } }) {
            Label("Search", systemImage: "magnifyingglass").tag(Page.search)
            Label("Up next", systemImage: "list.bullet").badge(model.queue.added.count).tag(Page.upNext)
                .dropDestination(for: Dragged.self) { d, _ in drop(d) { place.perform(.queue, $0) } }
            Label("Songs", systemImage: "music.note").tag(Page.songs)
            Label("Albums", systemImage: "square.stack").tag(Page.albums)
            Label("Artists", systemImage: "music.microphone").tag(Page.artists)
            Section("Playlists") {
                ForEach(model.playlists) { p in
                    HStack {
                        Text(p.name).lineLimit(1)
                        Spacer(minLength: 4)
                        if model.queue.source == QueueSource(.playlist, id: p.id, title: p.name), !model.queue.isEmpty { Bars().foregroundStyle(.secondary) }
                    }
                    .tag(Page.playlist(p.id))
                    .dropDestination(for: Dragged.self) { d, _ in !p.isReadOnly && d.first?.playlist != p.id && drop(d) { place.add($0, to: p) } }
                    .contextMenu {
                        let source = QueueSource(.playlist, id: p.id, title: p.name), songs = model.songs(p)
                        Button("Play") { run { await model.play(source, songs) } }.disabled(songs.isEmpty)
                        Button("Shuffle") { run { await model.shuffle(source, songs) } }.disabled(songs.isEmpty)
                        Button("Play Next") { place.perform(.next, songs) }.disabled(songs.isEmpty)
                        Button("Add to Queue") { place.perform(.queue, songs) }.disabled(songs.isEmpty)
                        Divider()
                        Button(model.isKept(source) ? "Don't Keep on This Mac" : "Keep on This Mac") { run { if model.isKept(source) { await model.release(source) } else { await model.keep(source) } } }
                        Button("Duplicate") { place.open(.playlist(model.makePlaylist(p.name + " copy", songs).id)) }
                        if !p.isReadOnly { Button("Rename…") { name = p.name; renaming = p }; Divider(); Button("Delete…") { deleting = p } }
                    }
                }
                Button { place.newPlaylist() } label: { Label("New playlist", systemImage: "plus") }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .tint(.gray)
        .safeAreaInset(edge: .bottom) { Standing() }
        .alert("Rename playlist", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }) {
            TextField("Name", text: $name)
            Button("Rename") { if let p = renaming, !name.isEmpty { model.changePlaylist(p.id, "Rename") { $0.name = name } } }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }) {
            Button("Delete Playlist", role: .destructive) { if let p = deleting { run { await model.deletePlaylist(p.id); if place.page == .playlist(p.id) { place.begin(.search) } } } }
        } message: { Text("It goes from the server and from your other devices as well. The songs stay in your library.") }
    }
    private func drop(_ d: [Dragged], _ body: ([Song]) -> Void) -> Bool { let s = d.flatMap(model.songs); guard !s.isEmpty else { return false }; body(s); return true }
}

/// What plays, in a window too narrow for the column.
private struct PlayingBar: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if let s = model.currentSong {
            HStack(spacing: 14) {
                Cover(album: model.currentAlbum).frame(width: 36, height: 36).clipShape(.rect(cornerRadius: 3))
                Names(song: s).frame(width: 130, alignment: .leading)
                SeekBar()
                Transport(size: 15, gap: 14)
            }
            .padding(.horizontal, 28).frame(height: 56).background(Color.page).overlay(alignment: .top) { Rectangle().fill(Color.hair).frame(height: 1) }
            .help(model.soundPath?.line ?? "")
            .contextMenu { Button("Show Up Next") { place.open(.upNext) }; SongMenu(songs: [s]) }
        }
    }
}

/// Says when something isn't as usual: no server, changes that wait. Otherwise it's empty.
private struct Standing: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let t = text { Text(t).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12) }
    }
    private var text: String? {
        let waiting = model.playlists.count { $0.isWaiting && !$0.isReadOnly }
        let later = waiting > 0 ? " \(Say.count(waiting, "playlist")) will be sent when it's back." : ""
        if model.prefersOffline { return "Offline, because you said so." }
        switch model.connection {
        case .unreachable: return "The server can't be reached. What's on this Mac plays." + later
        case .refused(let why): return why
        default: return model.progress.map { "Reading album \($0.done) of \($0.of)" }
        }
    }
}

/// Title of a page with what can be done with all of it.
struct Head<Buttons: View>: View {
    var title: String, meta: String
    @ViewBuilder var buttons: () -> Buttons
    @Environment(Place.self) private var place
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).headline(title.count > 40 ? 28 : 42).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) { Text(meta).foregroundStyle(.secondary).monospacedDigit().lineLimit(1); Spacer(minLength: 8); buttons().buttonStyle(QuietButton()).fixedSize() }.frame(minHeight: 26)
        }
        .padding(.top, 44).padding(.bottom, 10)
        .overlay(alignment: .topLeading) { if !place.back.isEmpty { Button("Back", systemImage: "chevron.left") { place.goBack() }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).padding(.vertical, 6).padding(.trailing, 10).contentShape(.rect).padding(.top, 14).help("Back (⌘[)") } }
    }
}
extension Head where Buttons == EmptyView { init(title: String, meta: String) { self.init(title: title, meta: meta) { EmptyView() } } }
#endif
