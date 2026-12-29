import Foundation

public struct Playlist: Sendable, Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var comment: String?
    public var owner: String?
    public var isPublic: Bool
    public var isReadOnly: Bool
    public var songCount: Int
    public var duration: TimeInterval
    public var created: Date?
    public var changed: Date?
    public var coverArt: String?
    /// Empty in lists; `playlist(id:)` fills it.
    public var songs: [Song]

    enum CodingKeys: String, CodingKey {
        case id, name, comment, owner, isPublic = "public", isReadOnly = "readonly", songCount, duration, created, changed, coverArt, songs = "entry"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.identifier(.id)
        name = c.text(.name) ?? ""
        comment = c.words(.comment)
        owner = c.words(.owner)
        isPublic = c.lax(.isPublic) ?? false
        isReadOnly = c.lax(.isReadOnly) ?? false
        songs = c.list(.songs)
        songCount = c.whole(.songCount) ?? songs.count
        duration = c.lax(.duration) ?? 0
        created = c.date(.created)
        changed = c.date(.changed)
        coverArt = c.words(.coverArt)
    }
}
