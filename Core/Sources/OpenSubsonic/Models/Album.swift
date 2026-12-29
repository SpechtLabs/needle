import Foundation

/// A date of which only the year, or the year and month, may be known.
public struct ItemDate: Sendable, Codable, Hashable {
    public var year: Int
    public var month: Int?
    public var day: Int?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let year = c.positive(.year) else { throw DecodingError.dataCorruptedError(forKey: .year, in: c, debugDescription: "no year") }
        self.year = year
        month = c.positive(.month)
        day = c.positive(.day)
    }
}

public struct DiscTitle: Sendable, Codable, Hashable {
    public var disc: Int
    public var title: String
    public var coverArt: String?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let disc = c.whole(.disc) else { throw DecodingError.dataCorruptedError(forKey: .disc, in: c, debugDescription: "no disc") }
        self.disc = disc
        title = c.text(.title) ?? ""
        coverArt = c.words(.coverArt)
    }
}

public struct Album: Sendable, Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var sortName: String?
    /// Which edition this is, such as "Japan edition".
    public var version: String?
    /// The credit as one line, ready to show.
    public var artist: String?
    public var artistID: String?
    public var artists: [ArtistCredit]
    public var coverArt: String?
    public var songCount: Int
    public var duration: TimeInterval
    public var year: Int?
    public var originalReleaseDate: ItemDate?
    public var releaseDate: ItemDate?
    public var genres: [String]
    public var musicBrainzID: String?
    public var recordLabels: [String]
    public var releaseTypes: [String]
    public var isCompilation: Bool
    public var explicitStatus: ExplicitStatus?
    public var discTitles: [DiscTitle]
    public var created: Date?
    public var starred: Date?
    public var userRating: Int?
    public var playCount: Int?
    public var played: Date?
    /// Empty in lists; `album(id:)` fills it.
    public var songs: [Song]

    enum CodingKeys: String, CodingKey {
        case id, name, sortName, version, artist = "displayArtist", artistID = "artistId", artists, coverArt, songCount, duration
        case year, originalReleaseDate, releaseDate, genres, musicBrainzID = "musicBrainzId", recordLabels, releaseTypes
        case isCompilation, explicitStatus, discTitles, created, starred, userRating, playCount, played, songs = "song"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let plain = try decoder.container(keyedBy: AnyKey.self)
        id = try c.identifier(.id)
        name = c.text(.name) ?? ""
        sortName = c.words(.sortName)
        version = c.words(.version)
        artist = c.words(.artist) ?? plain.words("artist")
        artistID = c.words(.artistID)
        artists = c.list(.artists)
        coverArt = c.words(.coverArt)
        songs = c.list(.songs)
        songCount = c.whole(.songCount) ?? songs.count
        duration = c.lax(.duration) ?? 0
        year = c.positive(.year)
        originalReleaseDate = c.lax(.originalReleaseDate)
        releaseDate = c.lax(.releaseDate)
        genres = c.names(.genres)
        if genres.isEmpty, let genre = plain.words("genre") { genres = [genre] }
        musicBrainzID = c.words(.musicBrainzID)
        recordLabels = c.names(.recordLabels)
        releaseTypes = c.list(.releaseTypes)
        isCompilation = c.lax(.isCompilation) ?? false
        explicitStatus = c.lax(.explicitStatus)
        discTitles = c.list(.discTitles)
        created = c.date(.created)
        starred = c.date(.starred)
        userRating = c.positive(.userRating)
        playCount = c.whole(.playCount)
        played = c.date(.played)
    }
}
