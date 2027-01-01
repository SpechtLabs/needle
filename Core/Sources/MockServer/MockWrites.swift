import Foundation

extension MockNavidrome {
    public struct Scrobble: Sendable, Hashable {
        public let songID: String
        /// Milliseconds since 1970 as sent; nil when the client left it to the server.
        public let time: Int?
        public let submission: Bool
    }

    public struct PlaybackReport: Sendable, Hashable {
        public let songID: String
        public let state: String
        public let positionMs: Int
        public let rate: Double
        public let ignoreScrobble: Bool
    }

    public struct Playlist: Sendable, Hashable {
        public var id: String
        public var name: String
        public var comment: String
        public var isPublic: Bool
        public var songIDs: [String]
        public var created: Date
        public var changed: Date
        public var owner = "demo"
    }

    public struct PlayQueue: Sendable, Hashable {
        public var songIDs: [String]
        public var currentIndex: Int
        public var positionMs: Int
        public var changed: Date
        public var changedBy: String
    }
}

/// Everything a client can change, held in memory.
struct MockWrites: Sendable {
    var stars: [String: Date] = [:]
    var ratings: [String: Int] = [:]
    var scrobbles: [MockNavidrome.Scrobble] = []
    var reports: [MockNavidrome.PlaybackReport] = []
    var playlists: [MockNavidrome.Playlist] = []
    var queue: MockNavidrome.PlayQueue?

    init() {}

    init(catalogue: MockCatalogue, library: MockLibrary) {
        for (i, ref) in catalogue.file.starred.enumerated() {
            let date = Date(timeIntervalSince1970: 1_750_000_000 + Double(i) * 86_400)
            if let artist = ref.artist {
                stars[MockLibrary.id("artist:\(artist)")] = date
            } else if let key = ref.album, let track = ref.track {
                if let song = library.song(album: key, track: track) { stars[song.id] = date }
            } else if let album = library.albums.first(where: { $0.key == ref.album }) {
                stars[album.id] = date
            }
        }
        for album in library.albums where MockLibrary.hash(album.id) % 4 == 0 {
            ratings[album.id] = 3 + Int(MockLibrary.hash(album.id) / 4 % 3)
        }
        for (i, p) in catalogue.file.playlists.enumerated() {
            let date = Date(timeIntervalSince1970: 1_730_000_000 + Double(i) * 1_000_000)
            playlists.append(MockNavidrome.Playlist(
                id: MockLibrary.id("playlist:\(p.name)"), name: p.name, comment: p.comment ?? "", isPublic: p.public ?? false,
                songIDs: p.songs.compactMap { ref in ref.album.flatMap { library.song(album: $0, track: ref.track ?? 1)?.id } },
                created: date, changed: date))
        }
    }
}
