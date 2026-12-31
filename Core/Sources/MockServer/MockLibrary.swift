import Foundation

struct MockArtist: Sendable {
    var id: String
    var name: String
    var albumIDs: [String] = []
}

struct MockSong: Sendable {
    var id: String
    var title: String
    var albumID: String
    var artists: [String]
    var composer: String?
    var conductor: String?
    var work: String?
    var movement: (name: String, number: Int, count: Int)?
    var track: Int
    var disc: Int
    var explicit: Bool
    var audio: AudioSpec
    var playCount: Int
    var played: Date?

    /// Invented, but always the same for a song.
    var bpm: Int { 70 + id.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) % 9973 } % 90 }
    var moods: [String] { bpm < 95 ? ["relaxed", "sad"] : bpm < 125 ? ["relaxed"] : ["danceable", "party"] }
    var duration: Double { audio.duration }
}

struct MockAlbum: Sendable {
    var id: String
    var source: CatalogueFile.Album
    var artists: [String]
    var songIDs: [String] = []
    var created: Date
    var discTitles: [(Int, String)]

    var key: String { source.key ?? source.title }
}

/// The catalogue with ids and everything a server derives from the files.
struct MockLibrary: Sendable {
    private(set) var albums: [MockAlbum] = []
    private(set) var artists: [MockArtist] = []
    private(set) var songs: [MockSong] = []
    private var albumIndex: [String: Int] = [:]
    private var artistIndex: [String: Int] = [:]
    private var songIndex: [String: Int] = [:]
    private(set) var lyrics: [String: CatalogueFile.Lyric] = [:]

    func album(_ id: String) -> MockAlbum? { albumIndex[id].map { albums[$0] } }
    func artist(_ id: String) -> MockArtist? { artistIndex[id].map { artists[$0] } }
    func song(_ id: String) -> MockSong? { songIndex[id].map { songs[$0] } }
    func songs(of album: MockAlbum) -> [MockSong] { album.songIDs.compactMap(song) }

    static func id(_ text: String) -> String {
        String(format: "%016llx", hash(text))
    }

    /// FNV-1a. Swift's own hashes change from one run to the next, and ids must not.
    static func hash(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf29ce484222325) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
    }

    init(_ catalogue: MockCatalogue) {
        for source in catalogue.file.albums { add(source, short: catalogue.short) }
        for l in catalogue.file.lyrics {
            if let song = song(album: l.album, track: l.track) { lyrics[song.id] = l }
        }
    }

    /// `track` counts from one through all discs.
    func song(album key: String, track: Int) -> MockSong? {
        guard let a = albums.first(where: { $0.key == key }), a.songIDs.indices.contains(track - 1) else { return nil }
        return song(a.songIDs[track - 1])
    }

    private mutating func artistID(_ name: String) -> String {
        let id = Self.id("artist:\(name)")
        if artistIndex[id] == nil {
            artistIndex[id] = artists.count
            artists.append(MockArtist(id: id, name: name))
        }
        return id
    }

    private mutating func add(_ source: CatalogueFile.Album, short: Bool) {
        let key = source.key ?? source.title
        var album = MockAlbum(id: Self.id("album:\(source.artist):\(key)"), source: source, artists: source.artists ?? [source.artist],
                              created: Self.day(source.added) ?? .distantPast,
                              discTitles: (source.discs ?? []).enumerated().map { ($0.offset + 1, $0.element.title) })
        for name in album.artists {
            let id = artistID(name)
            artists[artistIndex[id]!].albumIDs.append(album.id)
        }
        let format = source.format ?? "flac"
        // Lossy songs come out of the encoders at 48 kHz.
        let rate = format == "flac" ? source.rate ?? 44_100 : 48_000
        var offset = 0
        let discs = source.discs?.map(\.tracks) ?? [source.tracks ?? []]
        for (d, tracks) in discs.enumerated() {
            for (t, track) in tracks.enumerated() {
                let id = Self.id("song:\(album.id):\(d):\(t)")
                let h = Self.hash(id)
                let seconds = Double(short ? 5 + Int(h % 7) : track.s) + Double(h >> 8 % 1000) / 1000
                let frames = Int((seconds * Double(rate)).rounded())
                let gapless = source.gapless ?? false
                var movement: (String, Int, Int)?
                if case let m? = track.movement, m.count == 3, case .text(let name) = m[0], case .number(let n) = m[1], case .number(let c) = m[2] {
                    movement = (name, n, c)
                }
                let artists = track.artist.map { [$0] } ?? album.artists
                for name in artists { _ = artistID(name) }
                // As in real life, some records were bought and never put on.
                let plays = h % 3 == 0 || Self.hash(album.id) % 3 == 0 ? 0 : Int(h % 23)
                songIndex[id] = songs.count
                songs.append(MockSong(
                    id: id, title: track.t, albumID: album.id, artists: artists, composer: track.composer, conductor: track.conductor,
                    work: track.work, movement: movement, track: t + 1, disc: d + 1, explicit: track.explicit ?? false,
                    audio: AudioSpec(
                        format: AudioSpec.Format(rawValue: format == "mp3" ? "aac" : format) ?? .flac,
                        rate: rate, bits: format == "flac" ? source.bits ?? 16 : 16, frames: frames,
                        // Songs of one gapless album are pieces of one signal; others each start their own.
                        start: gapless ? offset : 0, gapless: gapless,
                        key: Self.hash(album.id), melody: gapless ? Self.hash(album.id) : h),
                    playCount: plays,
                    played: plays > 0 ? Date(timeIntervalSince1970: 1_780_000_000 + Double(h % 15_000_000)) : nil))
                album.songIDs.append(id)
                offset += frames
            }
        }
        albumIndex[album.id] = albums.count
        albums.append(album)
    }

    static func day(_ text: String) -> Date? {
        try? Date("\(text)T12:00:00Z", strategy: .iso8601)
    }
}
