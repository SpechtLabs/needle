import Foundation

public enum AlbumListType: Sendable, Hashable {
    case random, newest, highest, frequent, recent, alphabeticalByName, alphabeticalByArtist, starred
    /// `from` greater than `to` lists backwards.
    case byYear(from: Int, to: Int)
    case byGenre(String)

    var items: [URLQueryItem] {
        switch self {
        case .byYear(let from, let to): [.init(name: "type", value: "byYear"), .init("fromYear", from), .init("toYear", to)]
        case .byGenre(let genre): [.init(name: "type", value: "byGenre"), .init(name: "genre", value: genre)]
        default: [.init(name: "type", value: "\(self)")]
        }
    }
}

extension URLQueryItem {
    init(_ name: String, _ value: Int) { self.init(name: name, value: String(value)) }
}

extension Client {
    /// Checks the address and the sign-in.
    @discardableResult
    public func ping() async throws -> ServerInfo {
        let data = try await send(URLRequest(url: url("ping", [])))
        return try decode(data, as: Envelope<Skipped>.self, key: "").body.info
    }

    public func extensions() async throws -> [ServerExtension] {
        // Asked for with a plain GET, because this answer decides whether a POST is possible.
        let data = try await send(URLRequest(url: url("getOpenSubsonicExtensions", [])))
        let found = try decode(data, as: Envelope<Payload<Lossy<ServerExtension>>>.self, key: "openSubsonicExtensions").body.payload?.value?.items ?? []
        remember(found)
        return found
    }

    public func musicFolders() async throws -> [MusicFolder] {
        try await require("getMusicFolders", key: "musicFolders", as: Listed<MusicFolder>.self).items
    }

    public func scanStatus() async throws -> ScanStatus {
        try await require("getScanStatus", key: "scanStatus")
    }

    public func albumList(_ type: AlbumListType, size: Int = 50, offset: Int = 0, musicFolder: String? = nil) async throws -> [Album] {
        try await albumPage(type, size: size, offset: offset, musicFolder: musicFolder).items
    }

    private func albumPage(_ type: AlbumListType, size: Int, offset: Int, musicFolder: String?) async throws -> Listed<Album> {
        var items = type.items + [.init("size", size), .init("offset", offset)]
        if let musicFolder { items.append(.init(name: "musicFolderId", value: musicFolder)) }
        return try await require("getAlbumList2", items, key: "albumList2")
    }

    /// Every album of a list, fetched page by page as they are read. A random list has no end, so it gives one page.
    public nonisolated func allAlbums(_ type: AlbumListType = .alphabeticalByName, pageSize: Int = 500, musicFolder: String? = nil) -> AsyncThrowingStream<Album, any Error> {
        let size = min(max(pageSize, 1), 500)
        let pages = Pages()
        return AsyncThrowingStream {
            while await pages.isEmpty {
                guard let offset = await pages.offset else { return nil }
                let page = try await self.albumPage(type, size: size, offset: offset, musicFolder: musicFolder)
                // The server's own count, so that a skipped album doesn't end the paging early.
                await pages.add(page.items, next: page.count < size || type == .random ? nil : offset + size)
            }
            return await pages.take()
        }
    }

    public func album(id: String) async throws -> Album {
        try await require("getAlbum", [.init(name: "id", value: id)], key: "album")
    }

    public func artists(musicFolder: String? = nil) async throws -> [ArtistIndex] {
        let items = musicFolder.map { [URLQueryItem(name: "musicFolderId", value: $0)] } ?? []
        return try await require("getArtists", items, key: "artists", as: Artists.self).index
    }

    public func artist(id: String) async throws -> Artist {
        try await require("getArtist", [.init(name: "id", value: id)], key: "artist")
    }

    public func song(id: String) async throws -> Song {
        try await require("getSong", [.init(name: "id", value: id)], key: "song")
    }

    public func search(_ query: String, artistCount: Int = 20, artistOffset: Int = 0, albumCount: Int = 20, albumOffset: Int = 0,
                       songCount: Int = 20, songOffset: Int = 0) async throws -> SearchResult {
        let items: [URLQueryItem] = [
            .init(name: "query", value: query),
            .init("artistCount", artistCount), .init("artistOffset", artistOffset),
            .init("albumCount", albumCount), .init("albumOffset", albumOffset),
            .init("songCount", songCount), .init("songOffset", songOffset),
        ]
        return try await fetch("search3", items, key: "searchResult3") ?? SearchResult()
    }

    public func playlists() async throws -> [Playlist] {
        try await require("getPlaylists", key: "playlists", as: Listed<Playlist>.self).items
    }

    public func playlist(id: String) async throws -> Playlist {
        try await require("getPlaylist", [.init(name: "id", value: id)], key: "playlist")
    }

    public func starred() async throws -> SearchResult {
        try await require("getStarred2", key: "starred2")
    }

    /// Empty when the server has no lyrics for the song.
    public func lyrics(songID: String) async throws -> [Lyrics] {
        try await require("getLyricsBySongId", [.init(name: "id", value: songID)], key: "lyricsList", as: Listed<Lyrics>.self).items
    }

    public func similarSongs(artistID: String, count: Int = 50) async throws -> [Song] {
        try await require("getSimilarSongs2", [.init(name: "id", value: artistID), .init("count", count)], key: "similarSongs2", as: Listed<Song>.self).items
    }

    /// The server has listened to the songs and can say which ones sound alike.
    public func knowsSounds() async throws -> Bool { try await extensions().contains { $0.name == "sonicSimilarity" } }

    /// Songs that sound like another one, the closest first. Empty if the server hasn't listened to that one yet.
    public func soundsLike(songID: String, count: Int = 30) async throws -> [SoundMatch] {
        do {
            return try await fetch("getSonicSimilarTracks", [.init(name: "id", value: songID), .init("count", count)], key: "sonicMatch", as: Lossy<SoundMatch>.self)?.items ?? []
        } catch ClientError.notFound { return [] }
    }

    /// Servers with `topSongsByArtistId` go by the id, others by the name, so pass both when known.
    public func topSongs(artist: String, artistID: String? = nil, count: Int = 50) async throws -> [Song] {
        var items: [URLQueryItem] = [.init(name: "artist", value: artist), .init("count", count)]
        if let artistID { items.append(.init(name: "id", value: artistID)) }
        return try await require("getTopSongs", items, key: "topSongs", as: Listed<Song>.self).items
    }

    public func randomSongs(size: Int = 50, genre: String? = nil, fromYear: Int? = nil, toYear: Int? = nil) async throws -> [Song] {
        var items: [URLQueryItem] = [.init("size", size)]
        if let genre { items.append(.init(name: "genre", value: genre)) }
        if let fromYear { items.append(.init("fromYear", fromYear)) }
        if let toYear { items.append(.init("toYear", toYear)) }
        return try await require("getRandomSongs", items, key: "randomSongs", as: Listed<Song>.self).items
    }

    public func genres() async throws -> [Genre] {
        try await require("getGenres", key: "genres", as: Listed<Genre>.self).items
    }

    public func playQueue() async throws -> PlayQueue {
        try await fetch("getPlayQueueByIndex", key: "playQueueByIndex") ?? PlayQueue()
    }
}

private struct Artists: Decodable, Sendable {
    var index: [ArtistIndex]

    init(from decoder: any Decoder) throws {
        index = try decoder.container(keyedBy: AnyKey.self).list("index")
    }
}

private actor Pages {
    private var albums: ArraySlice<Album> = []
    /// Where the next page starts; nil after the last one.
    private(set) var offset: Int? = 0
    private var seen: Set<String> = []
    var isEmpty: Bool { albums.isEmpty }

    func add(_ page: [Album], next: Int?) {
        let new = page.filter { seen.insert($0.id).inserted }
        albums = new[...]
        // A page with nothing new means the server ignores the offset.
        offset = new.isEmpty && !page.isEmpty ? nil : next
    }

    func take() -> Album? { albums.popFirst() }
}
