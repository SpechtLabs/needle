import Foundation

// Answers in the shape Navidrome 0.66 gives: empty values of the old API are left out, the OpenSubsonic fields are always there.
extension MockNavidrome {
    static func envelope(_ more: [String: Any]) -> HTTPResponse {
        var body: [String: Any] = ["status": "ok", "version": "1.16.1", "type": "navidrome", "serverVersion": "0.66.0 (mock)", "openSubsonic": true]
        body.merge(more) { $1 }
        var r = HTTPResponse(type: "application/json", body: (try? JSONSerialization.data(withJSONObject: ["subsonic-response": body])) ?? Data())
        r.ranges = false
        return r
    }

    static func success(_ payload: (String, Any)?) -> HTTPResponse {
        envelope(payload.map { [$0.0: $0.1] } ?? [:])
    }

    static func failure(_ code: Int, _ message: String, _ request: Request) -> HTTPResponse {
        if request.value("f") == "json" { return envelope(["status": "failed", "error": ["code": code, "message": message] as [String: Any]]) }
        let xml = "<subsonic-response xmlns=\"http://subsonic.org/restapi\" status=\"failed\" version=\"1.16.1\"><error code=\"\(code)\" message=\"\(message)\"></error></subsonic-response>"
        var r = HTTPResponse(type: "application/xml", body: Data(xml.utf8))
        r.ranges = false
        return r
    }

    static func time(_ date: Date) -> String { date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }

    private static func sortName(_ name: String) -> String {
        var n = name.lowercased()
        for article in ["the ", "a ", "die ", "les "] where n.hasPrefix(article) { n.removeFirst(article.count); break }
        return n
    }

    private func artistRefs(_ names: [String]) -> [[String: Any]] {
        names.map { ["id": MockLibrary.id("artist:\($0)"), "name": $0] }
    }

    func json(_ song: MockSong, _ writes: MockWrites) -> [String: Any] {
        let album = library.album(song.albumID)!
        let spec = song.audio, size = spec.declaredSize
        let suffix = spec.format.rawValue
        let artist = song.artists.joined(separator: " • "), albumArtist = album.artists.joined(separator: " • ")
        var contributors: [[String: Any]] = []
        if let c = song.composer { contributors.append(["role": "composer", "artist": artistRefs([c])[0]]) }
        if let c = song.conductor { contributors.append(["role": "conductor", "artist": artistRefs([c])[0]]) }
        var j: [String: Any] = [
            "id": song.id, "parent": album.id, "isDir": false, "title": song.title, "album": album.source.title, "artist": artist,
            "track": song.track, "discNumber": song.disc, "year": album.source.year, "size": size, "suffix": suffix,
            "contentType": spec.format.contentType, "duration": Int(song.duration), "bitRate": Int(Double(size) * 8 / song.duration / 1000),
            "path": "\(albumArtist)/\(album.source.title)/\(String(format: "%02d-%02d", song.disc, song.track)) - \(song.title).\(suffix)",
            "created": Self.time(album.created), "albumId": album.id, "artistId": MockLibrary.id("artist:\(song.artists[0])"), "type": "music",
            "bpm": song.bpm, "comment": "", "sortName": song.title.lowercased(), "mediaType": "song", "musicBrainzId": "", "isrc": [String](),
            "genres": (album.source.genres ?? []).map { ["name": $0] },
            // Lossless files carry no tags here, so only albums with a label pretend to have been scanned for loudness.
            "replayGain": album.source.label == nil ? [:] as [String: Double] : ["trackGain": -6.2, "albumGain": -6.5, "trackPeak": 0.19, "albumPeak": 0.2],
            "channelCount": 2, "samplingRate": spec.rate, "bitDepth": spec.format == .flac ? spec.bits : 0, "moods": song.moods,
            "artists": artistRefs(song.artists), "displayArtist": artist, "albumArtists": artistRefs(album.artists),
            "displayAlbumArtist": albumArtist, "contributors": contributors, "displayComposer": song.composer ?? "",
            "explicitStatus": song.explicit ? "explicit" : "", "groupings": [String](),
            "works": song.work.map { [["name": $0]] } ?? [],
            "movements": song.movement.map { [["name": $0.name, "number": $0.number, "count": $0.count] as [String: Any]] } ?? [],
        ]
        if let genre = album.source.genres?.first { j["genre"] = genre }
        if album.source.cover != nil { j["coverArt"] = "al-\(album.id)" }
        if let d = writes.stars[song.id] { j["starred"] = Self.time(d) }
        if let r = writes.ratings[song.id] { j["userRating"] = r }
        let heard = writes.scrobbles.filter { $0.submission && $0.songID == song.id }, plays = song.playCount + heard.count
        if plays > 0 { j["playCount"] = plays }
        if let p = ([song.played] + heard.map { $0.time.map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? .now }).compactMap(\.self).max() { j["played"] = Self.time(p) }
        return j
    }

    func json(_ album: MockAlbum, _ writes: MockWrites) -> [String: Any] {
        let a = album.source, songs = library.songs(of: album)
        let artist = album.artists.joined(separator: " • ")
        var j: [String: Any] = [
            "id": album.id, "name": a.title, "artist": artist, "artistId": MockLibrary.id("artist:\(album.artists[0])"),
            "songCount": songs.count, "duration": Int(songs.reduce(0) { $0 + $1.duration }), "created": Self.time(album.created), "year": a.year,
            "userRating": writes.ratings[album.id] ?? 0, "genres": (a.genres ?? []).map { ["name": $0] }, "musicBrainzId": "",
            "isCompilation": a.compilation ?? false, "sortName": Self.sortName(a.title),
            "discTitles": album.discTitles.map { ["disc": $0.0, "title": $0.1] as [String: Any] },
            "originalReleaseDate": Self.itemDate(a.original), "releaseDate": Self.itemDate(a.released),
            "releaseTypes": a.types ?? (a.label == nil ? [] : ["Album"]), "recordLabels": a.label.map { [["name": $0]] } ?? [],
            "moods": [String](), "artists": artistRefs(album.artists), "displayArtist": artist,
            "explicitStatus": songs.contains { $0.explicit } ? "explicit" : "", "version": a.version ?? "",
        ]
        if let genre = a.genres?.first { j["genre"] = genre }
        if a.cover != nil { j["coverArt"] = "al-\(album.id)" }
        if let d = writes.stars[album.id] { j["starred"] = Self.time(d) }
        let plays = songs.reduce(0) { $0 + $1.playCount }
        if plays > 0 { j["playCount"] = plays }
        if let p = songs.compactMap(\.played).max() { j["played"] = Self.time(p) }
        return j
    }

    private static func itemDate(_ text: String?) -> [String: Int] {
        let parts = (text ?? "").split(separator: "-").compactMap { Int($0) }
        return Dictionary(uniqueKeysWithValues: zip(["year", "month", "day"], parts))
    }

    func json(_ artist: MockArtist, _ writes: MockWrites) -> [String: Any] {
        var j: [String: Any] = [
            "id": artist.id, "name": artist.name, "albumCount": artist.albumIDs.count, "coverArt": "ar-\(artist.id)",
            "musicBrainzId": "", "sortName": Self.sortName(artist.name), "roles": artist.albumIDs.isEmpty ? ["artist"] : ["albumartist", "artist"],
        ]
        if let d = writes.stars[artist.id] { j["starred"] = Self.time(d) }
        if let r = writes.ratings[artist.id] { j["userRating"] = r }
        return j
    }

    func json(_ playlist: Playlist, _ writes: MockWrites, songs: Bool) -> [String: Any] {
        let found = playlist.songIDs.compactMap(library.song)
        var j: [String: Any] = [
            "id": playlist.id, "name": playlist.name, "songCount": found.count, "duration": Int(found.reduce(0) { $0 + $1.duration }),
            "owner": playlist.owner, "created": Self.time(playlist.created), "changed": Self.time(playlist.changed),
            "coverArt": "pl-\(playlist.id)", "readonly": false,
        ]
        if !playlist.comment.isEmpty { j["comment"] = playlist.comment }
        if playlist.isPublic { j["public"] = true }
        if songs, !found.isEmpty { j["entry"] = found.map { json($0, writes) } }
        return j
    }
}
