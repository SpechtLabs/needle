import Foundation

extension MockNavidrome {
    func extensions(_ knobs: State) -> HTTPResponse {
        var names = ["transcodeOffset", "formPost", "songLyrics", "indexBasedQueue", "transcoding", "playbackReport",
                     "topSongsByArtistId", "apiKeyAuthentication", "sonicSimilarity"]
        if !knobs.transcoding { names.removeAll { $0.hasPrefix("transcod") } }
        if !knobs.formPost { names.removeAll { $0 == "formPost" } }
        return Self.success(("openSubsonicExtensions", names.map { ["name": $0, "versions": $0 == "songLyrics" ? [1, 2] : [1]] as [String: Any] }))
    }

    /// Lists are left out when empty, as Navidrome does.
    private func object(_ key: String, _ list: [[String: Any]]) -> [String: Any] {
        list.isEmpty ? [:] : [key: list]
    }

    private func page<T>(_ all: [T], _ r: Request, size: String, offset: String, default standard: Int) -> [T] {
        let n = min(max(r.value(size).flatMap(Int.init) ?? standard, 0), 500)
        return Array(all.dropFirst(max(r.value(offset).flatMap(Int.init) ?? 0, 0)).prefix(n))
    }

    private func required(_ r: Request, _ name: String) throws -> String {
        guard let v = r.value(name) else { throw MockError.missing(name) }
        return v
    }

    func reply(to r: Request, writes w: inout MockWrites) throws -> (String, Any)? {
        switch r.endpoint {
        case "ping": return nil
        case "getMusicFolders": return ("musicFolders", ["musicFolder": [["id": 1, "name": "Music Library"] as [String: Any]]])
        case "getScanStatus":
            return ("scanStatus", ["scanning": false, "count": library.songs.count, "folderCount": library.albums.count,
                                   "lastScan": "2026-12-28T03:00:00.123456789Z"] as [String: Any])
        case "getAlbumList2":
            let albums = try albumList(r, w)
            return ("albumList2", object("album", page(albums, r, size: "size", offset: "offset", default: 10).map { json($0, w) }))
        case "getAlbum":
            guard let album = library.album(try required(r, "id")) else { throw MockError.notFound }
            var j = json(album, w)
            j["song"] = library.songs(of: album).map { json($0, w) }
            return ("album", j)
        case "getArtists":
            let listed = library.artists.filter { !$0.albumIDs.isEmpty }
            let letters = Dictionary(grouping: listed) { artist in
                let first = Self.folded(artist.name.hasPrefix("The ") ? String(artist.name.dropFirst(4)) : artist.name).first ?? "#"
                return first.isASCII && first.isLetter ? first.uppercased() : "#"
            }
            let index = letters.keys.sorted().map { letter -> [String: Any] in
                ["name": letter, "artist": letters[letter]!.sorted { Self.folded($0.name) < Self.folded($1.name) }.map { json($0, w) }]
            }
            return ("artists", ["ignoredArticles": "The El La Los Las Le Les Os As O A", "lastModified": 1_798_400_000_000, "index": index] as [String: Any])
        case "getArtist":
            guard let artist = library.artist(try required(r, "id")) else { throw MockError.notFound }
            var j = json(artist, w)
            j["album"] = artist.albumIDs.compactMap(library.album).sorted { $0.source.year < $1.source.year }.map { json($0, w) }
            return ("artist", j)
        case "getSong":
            guard let song = library.song(try required(r, "id")) else { throw MockError.notFound }
            return ("song", json(song, w))
        case "search3": return ("searchResult3", try search(r, w))
        case "getPlaylists": return ("playlists", object("playlist", w.playlists.sorted { $0.name < $1.name }.map { json($0, w, songs: false) }))
        case "getPlaylist":
            let id = try required(r, "id")
            guard let p = w.playlists.first(where: { $0.id == id }) else { throw MockError(code: 70, message: "playlist not found") }
            return ("playlist", json(p, w, songs: true))
        case "getStarred2":
            func starred<T>(_ all: [T], _ id: (T) -> String) -> [T] {
                all.filter { w.stars[id($0)] != nil }.sorted { w.stars[id($0)]! > w.stars[id($1)]! }
            }
            var j: [String: Any] = [:]
            j.merge(object("artist", starred(library.artists, \.id).map { json($0, w) })) { $1 }
            j.merge(object("album", starred(library.albums, \.id).map { json($0, w) })) { $1 }
            j.merge(object("song", starred(library.songs, \.id).map { json($0, w) })) { $1 }
            return ("starred2", j)
        case "getLyricsBySongId":
            let id = try required(r, "id")
            guard library.song(id) != nil else { throw MockError.notFound }
            guard let l = library.lyrics[id] else { return ("lyricsList", [String: Any]()) }
            let lines = l.lines.map { line -> [String: Any] in
                var j: [String: Any] = ["value": line.v]
                if let s = line.s { j["start"] = s }
                return j
            }
            return ("lyricsList", ["structuredLyrics": [["lang": l.lang, "synced": l.synced, "line": lines] as [String: Any]]])
        case "getSimilarSongs2":
            let id = try required(r, "id")
            guard let artist = library.artist(id) else { throw MockError.notFound }
            let genres = Set(artist.albumIDs.compactMap(library.album).flatMap { $0.source.genres ?? [] })
            let like = library.songs.filter { !genres.isDisjoint(with: library.album($0.albumID)?.source.genres ?? []) }
            return ("similarSongs2", object("song", like.shuffled().prefix(r.value("count").flatMap(Int.init) ?? 50).map { json($0, w) }))
        case "getSonicSimilarTracks":
            let id = try required(r, "id")
            guard let song = library.songs.first(where: { $0.id == id }) else { throw MockError.notFound }
            let near = library.songs.filter { $0.id != id && $0.albumID != song.albumID }.map { (song: $0, far: abs($0.bpm - song.bpm)) }.sorted { ($0.far, $0.song.id) < ($1.far, $1.song.id) }
            return ("sonicMatch", near.prefix(r.value("count").flatMap(Int.init) ?? 10).map { ["entry": json($0.song, w), "similarity": 1 - Double($0.far) / 100] as [String: Any] })
        case "getTopSongs":
            let name = r.value("id").flatMap { library.artist($0)?.name } ?? r.value("artist")
            guard let name else { throw MockError.missing("artist") }
            let songs = library.songs.filter { $0.artists.contains(name) }.sorted { $0.playCount > $1.playCount }
            return ("topSongs", object("song", songs.prefix(r.value("count").flatMap(Int.init) ?? 50).map { json($0, w) }))
        case "getRandomSongs":
            let songs = library.songs.filter { song in
                let a = library.album(song.albumID)!.source
                return (r.value("genre").map { a.genres?.contains($0) ?? false } ?? true)
                    && a.year >= r.value("fromYear").flatMap(Int.init) ?? 0 && a.year <= r.value("toYear").flatMap(Int.init) ?? .max
            }
            return ("randomSongs", object("song", songs.shuffled().prefix(r.value("size").flatMap(Int.init) ?? 10).map { json($0, w) }))
        case "getGenres":
            var counts: [String: (songs: Int, albums: Int)] = [:]
            for album in library.albums {
                for g in album.source.genres ?? [] {
                    counts[g, default: (0, 0)].songs += album.songIDs.count
                    counts[g, default: (0, 0)].albums += 1
                }
            }
            return ("genres", object("genre", counts.sorted { $0.key < $1.key }.map { ["value": $0.key, "songCount": $0.value.songs, "albumCount": $0.value.albums] }))
        default: return try write(r, &w)
        }
    }

    private func albumList(_ r: Request, _ w: MockWrites) throws -> [MockAlbum] {
        let all = library.albums
        func stats(_ a: MockAlbum) -> (plays: Int, last: Date) {
            let songs = library.songs(of: a)
            return (songs.reduce(0) { $0 + $1.playCount }, songs.compactMap(\.played).max() ?? .distantPast)
        }
        let byName = { (a: MockAlbum, b: MockAlbum) in Self.folded(a.source.title) < Self.folded(b.source.title) }
        switch try required(r, "type") {
        case "random": return all.shuffled()
        case "newest": return all.sorted { $0.created > $1.created }
        case "highest": return all.filter { w.ratings[$0.id] != nil }.sorted { w.ratings[$0.id]! > w.ratings[$1.id]! }
        case "frequent": return all.filter { stats($0).plays > 0 }.sorted { stats($0).plays > stats($1).plays }
        case "recent": return all.filter { stats($0).plays > 0 }.sorted { stats($0).last > stats($1).last }
        case "alphabeticalByName": return all.sorted(by: byName)
        case "alphabeticalByArtist":
            return all.sorted { Self.folded($0.artists[0]) == Self.folded($1.artists[0]) ? byName($0, $1) : Self.folded($0.artists[0]) < Self.folded($1.artists[0]) }
        case "starred": return all.filter { w.stars[$0.id] != nil }.sorted(by: byName)
        case "byYear":
            guard let from = r.value("fromYear").flatMap(Int.init), let to = r.value("toYear").flatMap(Int.init) else { throw MockError.missing("fromYear") }
            let found = all.filter { (min(from, to)...max(from, to)).contains($0.source.year) }.sorted { $0.source.year < $1.source.year }
            return from > to ? found.reversed() : found
        case "byGenre":
            let genre = try required(r, "genre")
            return all.filter { $0.source.genres?.contains(genre) ?? false }.sorted(by: byName)
        default: throw MockError(code: 0, message: "type not implemented")
        }
    }

    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    private func search(_ r: Request, _ w: MockWrites) throws -> [String: Any] {
        var query = try required(r, "query")
        if query == "\"\"" { query = "" }
        let words = Self.folded(query).split { $0.isWhitespace }.map { $0.hasSuffix("*") ? $0.dropLast() : $0 }
        func matches(_ text: String) -> Bool {
            let t = Self.folded(text)
            return words.allSatisfy { $0.isEmpty || t.contains($0) }
        }
        let artists = library.artists.filter { !$0.albumIDs.isEmpty && matches($0.name) }
        let albums = library.albums.filter { matches("\($0.source.title) \($0.artists.joined(separator: " "))") }
        let songs = library.songs.filter { matches("\($0.title) \($0.artists.joined(separator: " ")) \(library.album($0.albumID)!.source.title)") }
        var j: [String: Any] = [:]
        j.merge(object("artist", page(artists, r, size: "artistCount", offset: "artistOffset", default: 20).map { json($0, w) })) { $1 }
        j.merge(object("album", page(albums, r, size: "albumCount", offset: "albumOffset", default: 20).map { json($0, w) })) { $1 }
        j.merge(object("song", page(songs, r, size: "songCount", offset: "songOffset", default: 20).map { json($0, w) })) { $1 }
        return j
    }

    private func write(_ r: Request, _ w: inout MockWrites) throws -> (String, Any)? {
        let now = Date()
        func known(_ ids: [String]) throws -> [String] {
            guard ids.allSatisfy({ library.song($0) != nil }) else { throw MockError.notFound }
            return ids
        }
        func playlistIndex(_ id: String) throws -> Int {
            guard let i = w.playlists.firstIndex(where: { $0.id == id }) else { throw MockError(code: 70, message: "playlist not found") }
            return i
        }
        switch r.endpoint {
        case "star", "unstar":
            let ids = r.values("id") + r.values("albumId") + r.values("artistId")
            guard !ids.isEmpty else { throw MockError.missing("id") }
            for id in ids {
                guard library.song(id) != nil || library.album(id) != nil || library.artist(id) != nil else { throw MockError.notFound }
                w.stars[id] = r.endpoint == "star" ? now : nil
            }
        case "setRating":
            let id = try required(r, "id")
            guard let rating = Int(try required(r, "rating")), (0...5).contains(rating) else { throw MockError.missing("rating") }
            w.ratings[id] = rating == 0 ? nil : rating
        case "scrobble":
            let ids = try known(r.values("id")), times = r.values("time").compactMap(Int.init)
            guard !ids.isEmpty else { throw MockError.missing("id") }
            guard times.isEmpty || times.count == ids.count else { throw MockError(code: 0, message: "Wrong number of timestamps") }
            let submission = r.value("submission") != "false"
            w.scrobbles += ids.enumerated().map { Scrobble(songID: $0.element, time: times.isEmpty ? nil : times[$0.offset], submission: submission) }
        case "reportPlayback":
            let id = try known([try required(r, "mediaId")])[0]
            _ = try required(r, "mediaType")
            let state = try required(r, "state")
            guard ["starting", "playing", "paused", "stopped"].contains(state) else { throw MockError(code: 0, message: "Invalid state") }
            guard let position = Int(try required(r, "positionMs")), position >= 0 else { throw MockError.missing("positionMs") }
            w.reports.append(PlaybackReport(songID: id, state: state, positionMs: position, rate: r.value("playbackRate").flatMap(Double.init) ?? 1,
                                            ignoreScrobble: r.value("ignoreScrobble") == "true"))
        case "createPlaylist":
            let songs = try known(r.values("songId"))
            let i: Int
            if let id = r.value("playlistId") {
                i = try playlistIndex(id)
                w.playlists[i].songIDs = songs
                w.playlists[i].changed = now
            } else {
                let name = try required(r, "name")
                w.playlists.append(Playlist(id: MockLibrary.id("playlist:\(name):\(UUID())"), name: name, comment: "", isPublic: false,
                                            songIDs: songs, created: now, changed: now))
                i = w.playlists.count - 1
            }
            return ("playlist", json(w.playlists[i], w, songs: true))
        case "updatePlaylist":
            let i = try playlistIndex(try required(r, "playlistId"))
            if let name = r.value("name") { w.playlists[i].name = name }
            if let comment = r.value("comment") { w.playlists[i].comment = comment }
            if let isPublic = r.value("public") { w.playlists[i].isPublic = isPublic == "true" }
            let gone = Set(r.values("songIndexToRemove").compactMap(Int.init))
            w.playlists[i].songIDs = w.playlists[i].songIDs.enumerated().filter { !gone.contains($0.offset) }.map(\.element)
                + (try known(r.values("songIdToAdd")))
            w.playlists[i].changed = now
        case "deletePlaylist":
            w.playlists.remove(at: try playlistIndex(try required(r, "id")))
        case "savePlayQueueByIndex":
            let ids = try known(r.values("id"))
            if ids.isEmpty { w.queue = nil; break }
            guard let index = r.value("currentIndex").flatMap(Int.init), ids.indices.contains(index) else { throw MockError.missing("currentIndex") }
            w.queue = PlayQueue(songIDs: ids, currentIndex: index, positionMs: r.value("position").flatMap(Int.init) ?? 0, changed: now,
                                changedBy: r.value("c") ?? "")
        case "getPlayQueueByIndex":
            var j: [String: Any] = ["username": "demo", "changed": Self.time(w.queue?.changed ?? .init(timeIntervalSince1970: 0)),
                                    "changedBy": w.queue?.changedBy ?? ""]
            if let q = w.queue {
                j["entry"] = q.songIDs.compactMap(library.song).map { json($0, w) }
                j["currentIndex"] = q.currentIndex
                if q.positionMs > 0 { j["position"] = q.positionMs }
            }
            return ("playQueueByIndex", j)
        default:
            throw MockError(code: 0, message: "not implemented")
        }
        return nil
    }
}
