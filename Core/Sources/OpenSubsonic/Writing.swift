import Foundation

/// One finished listen.
public struct Play: Sendable, Hashable {
    public var songID: String
    /// When it was listened to; nil means now.
    public var date: Date?
    public init(songID: String, date: Date? = nil) { self.songID = songID; self.date = date }
}

public enum PlaybackState: String, Sendable, Codable, Hashable {
    case starting, playing, paused, stopped
}

// Every call in this file changes something on the server, so each one checks `access` first.
extension Client {
    /// Counts the plays. With `submission` false it only says what is playing now.
    public func scrobble(_ plays: [Play], submission: Bool = true) async throws {
        try requireWrite(personal: true)
        guard !plays.isEmpty else { return }
        var items = plays.map { URLQueryItem(name: "id", value: $0.songID) }
        // The server wants a time for every song or for none.
        if plays.contains(where: { $0.date != nil }) {
            let now = Date()
            items += plays.map { URLQueryItem("time", Int(($0.date ?? now).timeIntervalSince1970 * 1000)) }
        }
        items.append(.init(name: "submission", value: String(submission)))
        try await perform("scrobble", items)
    }

    /// Needs the `playbackReport` extension.
    public func reportPlayback(songID: String, state: PlaybackState, position: TimeInterval, rate: Double = 1,
                               ignoreScrobble: Bool = false) async throws {
        try requireWrite()
        try await perform("reportPlayback", [
            .init(name: "mediaId", value: songID), .init(name: "mediaType", value: "song"),
            .init("positionMs", Int((max(0, position) * 1000).rounded())), .init(name: "state", value: state.rawValue),
            .init(name: "playbackRate", value: String(rate)), .init(name: "ignoreScrobble", value: String(ignoreScrobble)),
        ])
    }

    public func star(songs: [String] = [], albums: [String] = [], artists: [String] = []) async throws {
        try await setStars("star", songs: songs, albums: albums, artists: artists)
    }

    public func unstar(songs: [String] = [], albums: [String] = [], artists: [String] = []) async throws {
        try await setStars("unstar", songs: songs, albums: albums, artists: artists)
    }

    private func setStars(_ endpoint: String, songs: [String], albums: [String], artists: [String]) async throws {
        try requireWrite(personal: albums.isEmpty && artists.isEmpty)
        let items = songs.map { URLQueryItem(name: "id", value: $0) }
            + albums.map { URLQueryItem(name: "albumId", value: $0) }
            + artists.map { URLQueryItem(name: "artistId", value: $0) }
        guard !items.isEmpty else { return }
        try await perform(endpoint, items)
    }

    /// 1 to 5; 0 takes the rating away.
    public func setRating(id: String, rating: Int) async throws {
        try requireWrite(personal: true)
        try await perform("setRating", [.init(name: "id", value: id), .init("rating", min(max(rating, 0), 5))])
    }

    public func createPlaylist(name: String, songIDs: [String]) async throws -> Playlist {
        try requireWrite(personal: true)
        return try await require("createPlaylist", [.init(name: "name", value: name)] + songIDs.map { .init(name: "songId", value: $0) }, key: "playlist")
    }

    /// Puts these songs in place of the ones it has. For an empty playlist use `updatePlaylist` and remove them.
    public func replacePlaylist(id: String, songIDs: [String]) async throws {
        try requireWrite(personal: true)
        guard !songIDs.isEmpty else { return }
        try await perform("createPlaylist", [.init(name: "playlistId", value: id)] + songIDs.map { .init(name: "songId", value: $0) })
    }

    /// Positions in `removeIndexes` count from zero in the playlist as it was before this call.
    public func updatePlaylist(id: String, name: String? = nil, comment: String? = nil, isPublic: Bool? = nil,
                               add songIDs: [String] = [], removeIndexes: [Int] = []) async throws {
        try requireWrite(personal: true)
        var items = [URLQueryItem(name: "playlistId", value: id)]
        if let name { items.append(.init(name: "name", value: name)) }
        if let comment { items.append(.init(name: "comment", value: comment)) }
        if let isPublic { items.append(.init(name: "public", value: String(isPublic))) }
        items += songIDs.map { .init(name: "songIdToAdd", value: $0) }
        items += removeIndexes.map { .init("songIndexToRemove", $0) }
        try await perform("updatePlaylist", items)
    }

    public func deletePlaylist(id: String) async throws {
        try requireWrite(personal: true)
        try await perform("deletePlaylist", [.init(name: "id", value: id)])
    }

    /// Needs the `indexBasedQueue` extension. An empty list clears the queue.
    public func savePlayQueue(songIDs: [String], currentIndex: Int = 0, position: TimeInterval = 0) async throws {
        try requireWrite()
        var items = songIDs.map { URLQueryItem(name: "id", value: $0) }
        if !songIDs.isEmpty {
            items.append(.init("currentIndex", min(max(currentIndex, 0), songIDs.count - 1)))
            items.append(.init("position", Int((max(0, position) * 1000).rounded())))
        }
        try await perform("savePlayQueueByIndex", items)
    }
}
