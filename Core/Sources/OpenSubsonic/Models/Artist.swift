import Foundation

public struct Artist: Sendable, Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var sortName: String?
    public var coverArt: String?
    public var albumCount: Int
    public var musicBrainzID: String?
    public var roles: [String]
    public var starred: Date?
    public var userRating: Int?
    /// Empty in lists; `artist(id:)` fills it.
    public var albums: [Album]

    enum CodingKeys: String, CodingKey {
        case id, name, sortName, coverArt, albumCount, musicBrainzID = "musicBrainzId", roles, starred, userRating, albums = "album"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.identifier(.id)
        name = c.text(.name) ?? ""
        sortName = c.words(.sortName)
        coverArt = c.words(.coverArt)
        albums = c.list(.albums)
        albumCount = c.whole(.albumCount) ?? albums.count
        musicBrainzID = c.words(.musicBrainzID)
        roles = c.list(.roles)
        starred = c.date(.starred)
        userRating = c.positive(.userRating)
    }
}

/// The artists under one letter, as the server sorts them.
public struct ArtistIndex: Sendable, Codable, Hashable {
    public var name: String
    public var artists: [Artist]

    enum CodingKeys: String, CodingKey { case name, artists = "artist" }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.text(.name) ?? ""
        artists = c.list(.artists)
    }
}
