import Foundation

/// The invented music the mock server answers with, as written in `Resources/catalogue.json`.
public struct MockCatalogue: Sendable {
    let file: CatalogueFile
    /// Songs of 5 to 12 seconds, so tests don't spend their time on audio.
    let short: Bool

    /// Songs of the lengths a record has.
    public static let invented = MockCatalogue(file: .load(), short: false)
    /// The same music with every song cut to a few seconds.
    public static let shortSongs = MockCatalogue(file: invented.file, short: true)
}

struct CatalogueFile: Decodable, Sendable {
    struct Track: Decodable, Sendable {
        var t: String
        var s: Int
        var artist: String?
        var composer: String?
        var conductor: String?
        var work: String?
        /// Name, number and count.
        var movement: [Part]?
        var explicit: Bool?
    }
    enum Part: Decodable, Sendable {
        case text(String), number(Int)
        init(from decoder: any Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let n = try? c.decode(Int.self) { self = .number(n) } else { self = .text(try c.decode(String.self)) }
        }
    }
    struct Disc: Decodable, Sendable { var title: String; var tracks: [Track] }
    struct Cover: Decodable, Sendable { var style: String; var colors: [String] }
    struct Album: Decodable, Sendable {
        var title: String
        /// Tells two editions with one title apart.
        var key: String?
        var artist: String
        var artists: [String]?
        var year: Int
        var added: String
        var cover: Cover?
        var genres: [String]?
        var label: String?
        var original: String?
        var released: String?
        var version: String?
        var types: [String]?
        var compilation: Bool?
        var gapless: Bool?
        var format: String?
        var rate: Int?
        var bits: Int?
        var tracks: [Track]?
        var discs: [Disc]?
    }
    struct Ref: Decodable, Sendable { var album: String?; var track: Int?; var artist: String? }
    struct Playlist: Decodable, Sendable { var name: String; var comment: String?; var `public`: Bool?; var songs: [Ref] }
    struct Line: Decodable, Sendable { var s: Int?; var v: String }
    struct Lyric: Decodable, Sendable { var album: String; var track: Int; var lang: String; var synced: Bool; var lines: [Line] }

    var albums: [Album]
    var playlists: [Playlist]
    var lyrics: [Lyric]
    var starred: [Ref]

    static func load() -> CatalogueFile {
        // The file ships inside the module, so failing to read it is a mistake in the build.
        let url = Bundle.module.url(forResource: "catalogue", withExtension: "json")!
        return try! JSONDecoder().decode(CatalogueFile.self, from: Data(contentsOf: url))
    }
}
