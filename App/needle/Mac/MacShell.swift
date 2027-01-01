#if os(macOS)
import AppCore
import OpenSubsonic
import SwiftUI

/// The window: where to go, the page, and what plays with what comes next.
struct Shell: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var columns: NavigationSplitViewVisibility = .automatic
    @State private var width = 1360.0
    @State private var page = 800.0

    var body: some View {
        ZStack {
            window.accessibilityHidden(place.showsPlayer)
            if place.showsPlayer { PlayerPage(isDark: scheme == .dark).transition(.opacity).zIndex(1) }
        }
        .overlay(alignment: .bottom) { Aside() }
        .animation(.easeOut(duration: 0.25), value: place.showsPlayer)
        .toolbarVisibility(place.showsPlayer ? .hidden : .automatic, for: .windowToolbar)
    }

    private var window: some View {
        NavigationSplitView(columnVisibility: $columns) { Sidebar().navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 300) } detail: {
            HStack(spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.isWide, page > 620).onGeometryChange(for: Double.self) { $0.size.width } action: { page = $0 }
                if width > 900 { Divider().ignoresSafeArea(); PlayingColumn().frame(width: min(360, max(290, width * 0.26))) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if width <= 900 { VStack(spacing: 0) { ElsewhereNote().padding(.horizontal, 20).padding(.bottom, 8); PlayingBar() } } }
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
        case .home, .nowPlaying: Measured { HomePage() }
        case .playlists: Measured { PlaylistsPage() }
        case .describe: DescribePage()
        case .draft(let id): DescribePage(id: id).id(id)
        case .favorites: FavoritesPage()
        case .songs: SongsPage()
        case .albums: AlbumsPage()
        case .artists: ArtistsPage()
        case .downloaded: Measured { DownloadedPage() }
        case .album(let id): if let a = model.catalogue.album(id) { AlbumPage(album: a).id(id) }
        case .artist(let id): if let a = model.catalogue.artists.first(where: { $0.id == id }) { ArtistPage(artist: a).id(id) }
        }
    }
}

/// What was just done, on the pages without a line that says it.
private struct Aside: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    private var hasLine: Bool {
        switch place.page {
        case _ where place.isNaming: true
        case .search, .upNext: true
        case .draft: place.isOnDraft && place.message?.open == nil
        case .playlist(let id): model.playlists.first { $0.id == id }?.isReadOnly == false
        default: false
        }
    }
    var body: some View {
        ZStack {
            if let m = place.message, place.showsPlayer || !hasLine {
                HStack(spacing: 14) {
                    Text(m.text).lineLimit(1)
                    if m.canUndo { Button { place.undo() } label: { Keyed("Undo", "⌘Z") }.buttonStyle(QuietButton()) }
                    if let p = m.open { Button("Open") { place.open(p) }.buttonStyle(QuietButton()) }
                    if let d = m.save { Button("Save") { place.saveDraft(d) }.buttonStyle(QuietButton()) }
                }
                .padding(.horizontal, 18).frame(minHeight: 36).background { Capsule().fill(Color.page).stroke(Color.hair).shadow(color: .black.opacity(0.18), radius: 14, y: 4) }.padding(.bottom, 72)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: place.message)
    }
}

/// What plays, in a window too narrow for the column.
private struct PlayingBar: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if let s = model.currentSong {
            HStack(spacing: 14) {
                Button { place.showsPlayer = true } label: { Cover(album: model.currentAlbum).frame(width: 36, height: 36).clipShape(.rect(cornerRadius: 3)) }.buttonStyle(.plain).accessibilityLabel("Now Playing")
                Names(song: s).frame(width: 130, alignment: .leading)
                SeekBar()
                Transport(size: 15, gap: 14)
                SoundControls(width: 60)
            }
            .padding(.horizontal, 28).frame(height: 56).background(Color.page).overlay(alignment: .top) { Rectangle().fill(Color.hair).frame(height: 1) }
            .help(model.soundPath?.line ?? "")
            .contextMenu { Button("Show Queue") { place.open(.upNext) }; SongMenu(songs: [s]) }
        }
    }
}

#endif
