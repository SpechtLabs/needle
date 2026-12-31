#if os(macOS)
import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// A list of songs that isn't a playlist: all of them, or an album's.
private struct SongTable: View {
    var songs: [Song]
    var isAlbum = false
    /// Set for an album, where a song goes on with the next one.
    var source: QueueSource?
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var selection: Set<String> = []
    var body: some View {
        List(selection: $selection) {
            ForEach(songs) { s in
                SongLine(song: s, number: isAlbum ? s.track : nil, isNow: model.isNow(s), showsAlbum: !isAlbum, showsCover: !isAlbum)
                    .draggable(Dragged(songs: selection.count > 1 && selection.contains(s.id) ? songs.filter { selection.contains($0.id) }.map(\.id) : [s.id])).plainRow()
            }
        }
        .songList()
        .contextMenu(forSelectionType: String.self) { ids in let s = songs.filter { ids.contains($0.id) }; if !s.isEmpty { Button("Play") { play(ids) }; SongMenu(songs: s) } } primaryAction: { play($0) }
    }
    private func play(_ ids: Set<String>) {
        guard let i = songs.firstIndex(where: { ids.contains($0.id) }) else { return }
        if let source { run { await model.play(source, songs, at: i) } } else { place.perform(.play, [songs[i]]) }
    }
}

struct SongsPage: View {
    @Environment(AppModel.self) private var model
    @State private var songs: [Song] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Head(title: "Songs", meta: AppModel.sum(songs)) { Button("Shuffle") { run { await model.shuffle(QueueSource(.songs, id: "all", title: "All songs"), songs) } }.disabled(songs.isEmpty) }
            SongTable(songs: songs)
        }
        .padding(.horizontal, Fit.margin)
        .task(id: model.catalogue.fetched) { songs = model.catalogue.albums.flatMap(\.songs).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
    }
}

struct FavoritesPage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let songs = model.lovedSongs
        VStack(alignment: .leading, spacing: 0) {
            Head(title: "Favorites", meta: AppModel.sum(songs) + model.waits(HomePage.favorites)) {
                Button("Play") { run { await model.play(HomePage.favorites, songs) } }.disabled(songs.isEmpty)
                Button("Shuffle") { run { await model.shuffle(HomePage.favorites, songs) } }.disabled(songs.isEmpty)
                if !songs.isEmpty { DownloadButton(source: HomePage.favorites) }
            }
            if songs.isEmpty { Text("Give a song a heart and it stands here. ⇧⌘L does it for the one that plays.").foregroundStyle(.secondary).padding(.top, 8); Spacer() } else { SongTable(songs: songs, source: HomePage.favorites) }
        }
        .padding(.horizontal, Fit.margin)
    }
}

struct AlbumsPage: View {
    @Environment(AppModel.self) private var model
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 0) { Head(title: "Albums", meta: Say.count(model.catalogue.albums.count, "album")); AlbumGrid(albums: model.catalogue.albums) }.padding(.horizontal, Fit.margin).padding(.bottom, Fit.margin) } }
}

private struct AlbumGrid: View {
    var albums: [Album]
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 22, alignment: .top)], alignment: .leading, spacing: 24) {
            ForEach(albums) { a in
                Button { place.open(.album(a.id)) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Cover(album: a).padding(.bottom, 6)
                        Text(a.name).fontWeight(.medium).lineLimit(2)
                        HStack(spacing: 4) { DownloadMark(state: model.mark(.init(.album, id: a.id, title: ""))); Text([a.artist, a.year.map(String.init)].compactMap(\.self).joined(separator: " · ")).small().lineLimit(1) }
                    }
                    .multilineTextAlignment(.leading).contentShape(.rect)
                }
                .buttonStyle(.plain).draggable(Dragged(songs: a.songs.map(\.id)))
                .contextMenu { Button("Play") { run { await model.play(a) } }; SongMenu(songs: a.songs) }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct ArtistsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Head(title: "Artists", meta: Say.count(model.catalogue.artists.count, "artist"))
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.catalogue.artists) { a in
                        Button { place.open(.artist(a.id)) } label: { HStack { Text(a.name).fontWeight(.medium).lineLimit(1); Spacer(); Text(Say.count(a.albumIDs.count, "album")).foregroundStyle(.secondary) }.padding(.horizontal, 8).frame(height: 38).contentShape(.rect) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, -8).padding(.bottom, 20)
            }
        }
        .padding(.horizontal, Fit.margin)
    }
}

struct ArtistPage: View {
    var artist: Catalogue.ArtistEntry
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let albums = model.catalogue.albums(by: artist), songs = albums.flatMap(\.songs), source = QueueSource(.artist, id: artist.id, title: artist.name)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Head(title: artist.name, meta: "\(Say.count(albums.count, "album")) · \(AppModel.sum(songs))") { Button("Play") { run { await model.play(source, songs) } }; Button("Shuffle") { run { await model.shuffle(source, songs) } }; SteerMenu(artist: (artist.id, artist.name)) { place.say($0) }.labelStyle(.titleOnly).menuStyle(.button).menuIndicator(.hidden).fixedSize() }
                AlbumGrid(albums: albums).padding(.top, 8)
            }
            .padding(.horizontal, Fit.margin).padding(.bottom, Fit.margin)
        }
    }
}

struct AlbumPage: View {
    var album: Album
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let source = QueueSource(.album, id: album.id, title: album.name)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 20) {
                Cover(album: album, size: .full).frame(width: 150, height: 150).clipShape(.rect(cornerRadius: 5)).padding(.top, 40).padding(.bottom, 12)
                VStack(alignment: .leading, spacing: 0) {
                    Head(title: album.name, meta: "\(album.year.map { "\($0) · " } ?? "")\(AppModel.sum(album.songs))\(model.waits(source))") {
                        Button("Play") { run { await model.play(album) } }
                        Menu("Add…") { Button("Play Next") { place.perform(.next, album.songs) }; Button("Add to Queue") { place.perform(.queue, album.songs) }; Divider(); ForEach(model.playlists.filter { !$0.isReadOnly }) { p in Button(p.name) { place.add(album.songs, to: p) } } }.menuStyle(.button).menuIndicator(.hidden).fixedSize()
                        DownloadButton(source: source)
                    }
                    Button(album.artist ?? "") { if let s = album.songs.first, let id = model.artistID(s) { place.open(.artist(id)) } }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.bottom, 14)
                }
            }
            SongTable(songs: album.songs, isAlbum: true, source: source)
        }
        .padding(.horizontal, Fit.margin)
    }
}
#endif
