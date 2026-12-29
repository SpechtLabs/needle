import Foundation
import OpenSubsonic
import Playback
import Storage

/// Where the needle was lifted from an album.
public struct Mark: Codable, Sendable, Equatable {
    public var songID: String
    public var position: Double
    public var at: Date
    public init(songID: String, position: Double, at: Date = .now) { self.songID = songID; self.position = position; self.at = at }
}

/// One entry of the queue: an album, a playlist or a shuffle, with the place where the needle stands or waits in it.
public struct Record: Identifiable, Sendable, Equatable {
    public enum Kind: Codable, Sendable, Hashable { case album(String), playlist(String), shuffle(String), songs(String) }
    public let id: UUID
    public var kind: Kind
    public internal(set) var items: [QueueItem]
    public internal(set) var at: Int
    public internal(set) var position: Double

    public init(_ kind: Kind, _ songs: [Song], at: Int = 0, position: Double = 0) {
        self.init(kind, items: songs.map { QueueItem($0.ref) }, at: at, position: position)
    }
    init(_ kind: Kind, items: [QueueItem], at: Int, position: Double) {
        id = UUID(); self.kind = kind; self.items = items; self.at = min(max(0, at), max(0, items.count - 1)); self.position = max(0, position)
    }

    public var albumID: String? { if case .album(let id) = kind { id } else { nil } }
    public var duration: Double { items.reduce(0) { $0 + $1.song.duration } }
    /// Seconds from the record's start to the needle.
    public var elapsed: Double { items[..<at].reduce(0) { $0 + $1.song.duration } + position }
    public var isBegun: Bool { at > 0 || position > 0 }
}

/// The queue as records. The first one plays; the others wait, each at its own place. The player only knows songs, so
/// `songs` lays the records out in a row for it.
struct RecordQueue: Sendable, Equatable {
    private(set) var records: [Record] = []

    init(_ records: [Record] = []) { self.records = records.filter { !$0.items.isEmpty } }

    /// The playing record in full, so that going back works, then the others from where they wait.
    var songs: [QueueItem] {
        records.enumerated().flatMap { n, r in
            guard n > 0 else { return r.items }
            var rest = Array(r.items[r.at...])
            rest[0].start = r.position
            return rest
        }
    }

    /// Puts a record on top. The interrupted one stays underneath if it was really being listened to.
    mutating func play(_ r: Record) {
        guard !r.items.isEmpty else { return }
        leaveOut(r)
        if let first = records.first, first.elapsed < 60 { records.removeFirst() }
        records.insert(r, at: 0)
    }
    mutating func playNext(_ r: Record) { guard !r.items.isEmpty else { return }; leaveOut(r, but: records.first); records.insert(r, at: min(1, records.count)) }
    mutating func playLater(_ r: Record) { guard !r.items.isEmpty else { return }; leaveOut(r, but: records.first); records.append(r) }

    /// An album is in the queue once.
    private mutating func leaveOut(_ r: Record, but kept: Record? = nil) {
        guard let a = r.albumID else { return }
        records.removeAll { $0.albumID == a && $0.id != kept?.id }
    }

    mutating func remove(_ id: UUID) { records.removeAll { $0.id == id } }
    mutating func clear() { records = [] }

    /// Lifts a waiting record to the top, at one of its songs if one is named.
    mutating func lift(_ id: UUID, to item: UUID? = nil) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        var r = records.remove(at: i)
        if let item, let n = r.items.firstIndex(where: { $0.id == item }) { r.at = n; r.position = 0 }
        if i > 0, let first = records.first, first.elapsed < 60 { records.removeFirst() }
        records.insert(r, at: 0)
    }

    /// Moves a waiting record in front of another one, or to the end. The playing one stays where it is.
    mutating func move(_ id: UUID, before other: UUID?) {
        guard let i = records.firstIndex(where: { $0.id == id }), i > 0, id != other else { return }
        let r = records.remove(at: i), to = other.flatMap { o in records.firstIndex { $0.id == o } } ?? records.count
        records.insert(r, at: max(1, to))
    }

    /// Follows the player to a song. Returns the records that are over; with `loops` they go to the end instead.
    mutating func follow(_ item: UUID, _ position: Double, loops: Bool = false) -> [Record] {
        guard let n = records.firstIndex(where: { $0.items.contains { $0.id == item } }) else { return [] }
        let over = Array(records[..<n])
        records.removeFirst(n)
        if loops { records += over.map { Record($0.kind, items: $0.items, at: 0, position: 0) } }
        records[0].at = records[0].items.firstIndex { $0.id == item }!
        records[0].position = position
        return over
    }
}

extension RecordQueue {
    struct Saved: Codable, Sendable { var kind: Record.Kind; var songIDs: [String]; var at: Int; var position: Double }
    var saved: [Saved] { records.map { .init(kind: $0.kind, songIDs: $0.items.map(\.song.id), at: $0.at, position: $0.position) } }
    /// Songs that left the library since are left out.
    init(_ saved: [Saved], find: (String) -> Song?) {
        self.init(saved.map { s in
            let songs = s.songIDs.map(find), gone = songs[..<min(s.at, songs.count)].filter { $0 == nil }.count, same = songs.indices.contains(s.at) && songs[s.at] != nil
            return Record(s.kind, songs.compactMap(\.self), at: s.at - gone, position: same ? s.position : 0)
        })
    }
}
