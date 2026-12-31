import Foundation

public struct ArtistCredit: Sendable, Codable, Hashable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.text(.id) ?? ""
        guard let name = c.words(.name) else { throw DecodingError.dataCorruptedError(forKey: .name, in: c, debugDescription: "no name") }
        self.name = name
    }
}

public struct Contributor: Sendable, Codable, Hashable {
    /// Such as `composer`, `conductor` or `performer`.
    public var role: String
    public var subRole: String?
    public var artist: ArtistCredit

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        role = c.text(.role) ?? ""
        subRole = c.words(.subRole)
        artist = try c.decode(ArtistCredit.self, forKey: .artist)
    }
}

public struct Movement: Sendable, Codable, Hashable {
    public var name: String
    public var number: Int?
    public var count: Int?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.text(.name) ?? ""
        number = c.positive(.number)
        count = c.positive(.count)
    }
}

/// Decibels and linear peaks, as tagged.
public struct ReplayGain: Sendable, Codable, Hashable {
    public var trackGain: Double?
    public var albumGain: Double?
    public var trackPeak: Double?
    public var albumPeak: Double?
    public var baseGain: Double?
    public var fallbackGain: Double?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trackGain = c.lax(.trackGain)
        albumGain = c.lax(.albumGain)
        trackPeak = c.lax(.trackPeak)
        albumPeak = c.lax(.albumPeak)
        baseGain = c.lax(.baseGain)
        fallbackGain = c.lax(.fallbackGain)
    }

    var isEmpty: Bool { [trackGain, albumGain, trackPeak, albumPeak, baseGain, fallbackGain].allSatisfy { $0 == nil } }
}

public enum ExplicitStatus: String, Sendable, Codable, Hashable {
    case explicit
    case clean
}

public struct Song: Sendable, Codable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var sortName: String?
    public var album: String?
    public var albumID: String?
    /// The credit as one line, ready to show.
    public var artist: String?
    public var artistID: String?
    public var artists: [ArtistCredit]
    public var albumArtist: String?
    public var albumArtists: [ArtistCredit]
    public var composer: String?
    public var contributors: [Contributor]
    public var works: [String]
    public var movements: [Movement]
    public var track: Int?
    public var disc: Int?
    public var year: Int?
    public var duration: TimeInterval?
    /// Bytes of the original file.
    public var size: Int?
    public var suffix: String?
    public var contentType: String?
    /// Kilobits per second.
    public var bitRate: Int?
    public var bitDepth: Int?
    public var samplingRate: Int?
    public var channelCount: Int?
    public var replayGain: ReplayGain?
    public var genres: [String]
    /// Beats per minute, from the file's tags.
    public var bpm: Int?
    /// Words like "relaxed", from the file's tags.
    public var moods: [String]
    public var musicBrainzID: String?
    public var coverArt: String?
    public var created: Date?
    public var starred: Date?
    public var userRating: Int?
    public var playCount: Int?
    /// Heard last, here or with any other app.
    public var played: Date?
    public var explicitStatus: ExplicitStatus?

    enum CodingKeys: String, CodingKey {
        case id, title, sortName, album, albumID = "albumId", artist = "displayArtist", artistID = "artistId", artists
        case albumArtist = "displayAlbumArtist", albumArtists, composer = "displayComposer", contributors, works, movements
        case track, disc = "discNumber", year, duration, size, suffix, contentType, bitRate, bitDepth, samplingRate, channelCount
        case replayGain, genres, bpm, moods, musicBrainzID = "musicBrainzId", coverArt, created, starred, userRating, playCount, played, explicitStatus
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let plain = try decoder.container(keyedBy: AnyKey.self)
        id = try c.identifier(.id)
        title = c.text(.title) ?? ""
        sortName = c.words(.sortName)
        album = c.words(.album)
        albumID = c.words(.albumID)
        artist = c.words(.artist) ?? plain.words("artist")
        artistID = c.words(.artistID)
        artists = c.list(.artists)
        albumArtist = c.words(.albumArtist)
        albumArtists = c.list(.albumArtists)
        composer = c.words(.composer)
        contributors = c.list(.contributors)
        works = c.names(.works)
        movements = c.list(.movements)
        track = c.positive(.track)
        disc = c.positive(.disc)
        year = c.positive(.year)
        duration = c.lax(.duration)
        size = c.positive(.size)
        suffix = c.words(.suffix)
        contentType = c.words(.contentType)
        bitRate = c.positive(.bitRate)
        bitDepth = c.positive(.bitDepth)
        samplingRate = c.positive(.samplingRate)
        channelCount = c.positive(.channelCount)
        replayGain = c.lax(.replayGain, as: ReplayGain.self).flatMap { $0.isEmpty ? nil : $0 }
        genres = c.names(.genres)
        if genres.isEmpty, let genre = plain.words("genre") { genres = [genre] }
        bpm = c.positive(.bpm)
        moods = c.names(.moods)
        musicBrainzID = c.words(.musicBrainzID)
        coverArt = c.words(.coverArt)
        created = c.date(.created)
        starred = c.date(.starred)
        userRating = c.positive(.userRating)
        playCount = c.whole(.playCount)
        played = c.date(.played)
        explicitStatus = c.lax(.explicitStatus)
    }
}
