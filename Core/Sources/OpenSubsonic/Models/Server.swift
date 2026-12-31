import Foundation

/// What the server says about itself in every answer.
public struct ServerInfo: Sendable, Codable, Hashable {
    /// Such as `navidrome`.
    public var type: String?
    public var serverVersion: String?
    public var apiVersion: String?
    public var isOpenSubsonic: Bool

    enum CodingKeys: String, CodingKey { case type, serverVersion, apiVersion = "version", isOpenSubsonic = "openSubsonic" }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.words(.type)
        serverVersion = c.words(.serverVersion)
        apiVersion = c.words(.apiVersion)
        isOpenSubsonic = c.lax(.isOpenSubsonic) ?? false
    }
}

public struct ServerExtension: Sendable, Codable, Hashable {
    public var name: String
    public var versions: [Int]

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.identifier(.name)
        versions = c.list(.versions)
    }
}

/// A song that sounds like another one. 1 is the same recording, 0 as different as can be.
public struct SoundMatch: Sendable, Decodable, Hashable {
    public var song: Song
    public var similarity: Double
    enum CodingKeys: String, CodingKey { case song = "entry", similarity }
}

public struct MusicFolder: Sendable, Codable, Hashable, Identifiable {
    public var id: String
    public var name: String

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.identifier(.id)
        name = c.text(.name) ?? ""
    }
}

public struct ScanStatus: Sendable, Codable, Hashable {
    public var isScanning: Bool
    /// Items seen by the scan.
    public var count: Int
    public var lastScan: Date?

    enum CodingKeys: String, CodingKey { case isScanning = "scanning", count, lastScan }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isScanning = c.lax(.isScanning) ?? false
        count = c.whole(.count) ?? 0
        lastScan = c.date(.lastScan)
    }
}

public struct Genre: Sendable, Codable, Hashable {
    public var name: String
    public var songCount: Int
    public var albumCount: Int

    enum CodingKeys: String, CodingKey { case name = "value", songCount, albumCount }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.identifier(.name)
        songCount = c.whole(.songCount) ?? 0
        albumCount = c.whole(.albumCount) ?? 0
    }
}

public struct SearchResult: Sendable, Codable, Hashable {
    public var artists: [Artist]
    public var albums: [Album]
    public var songs: [Song]

    enum CodingKeys: String, CodingKey { case artists = "artist", albums = "album", songs = "song" }

    public init(artists: [Artist] = [], albums: [Album] = [], songs: [Song] = []) {
        self.artists = artists; self.albums = albums; self.songs = songs
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        artists = c.list(.artists)
        albums = c.list(.albums)
        songs = c.list(.songs)
    }
}

/// The queue the server holds for this person, so another device can carry on.
public struct PlayQueue: Sendable, Codable, Hashable {
    public var songs: [Song]
    public var currentIndex: Int?
    /// Seconds into the current song.
    public var position: TimeInterval
    public var changed: Date?
    public var changedBy: String?

    public init(songs: [Song] = [], currentIndex: Int? = nil, position: TimeInterval = 0) {
        self.songs = songs; self.currentIndex = currentIndex; self.position = position
    }

    private enum CodingKeys: String, CodingKey { case songs = "entry", currentIndex, position, changed, changedBy }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        songs = c.list(.songs)
        currentIndex = c.whole(.currentIndex)
        position = (c.lax(.position, as: Double.self) ?? 0) / 1000
        changed = c.date(.changed)
        changedBy = c.words(.changedBy)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(songs, forKey: .songs)
        try c.encodeIfPresent(currentIndex, forKey: .currentIndex)
        try c.encode(position * 1000, forKey: .position)
        try c.encodeIfPresent(changed, forKey: .changed)
        try c.encodeIfPresent(changedBy, forKey: .changedBy)
    }
}
