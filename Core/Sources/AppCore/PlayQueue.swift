import Foundation
import OpenSubsonic
import Playback
import Storage

/// What was put on: a playlist, an album, an artist, or some songs.
public struct QueueSource: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable { case playlist, album, artist, songs }
    public var kind: Kind, id: String, title: String
    public init(_ kind: Kind, id: String = "", title: String) { self.kind = kind; self.id = id; self.title = title }
}

/// The queue, always in this order: the song that plays, the songs somebody added by hand, the rest of what was put on.
///
/// "Play Next" puts songs at the top of the added ones, "Add to Queue" at their bottom. Putting on something else
/// replaces the rest and leaves the added songs alone.
public struct PlayQueue: Sendable, Equatable {
    public struct Entry: Identifiable, Sendable, Equatable {
        public var item: QueueItem
        /// Added by hand, as opposed to belonging to the source.
        public var isAdded: Bool
        /// Its place in the source, to undo shuffling.
        var order: Int
        public var id: UUID { item.id }
        public var songID: String { item.song.id }
    }

    public private(set) var source: QueueSource?
    public private(set) var isShuffled = false
    /// Songs that were played, for going back.
    public private(set) var played: [Entry] = []
    public private(set) var current: Entry?
    public private(set) var added: [Entry] = []
    public private(set) var rest: [Entry] = []

    public init() {}

    /// Everything in a row, as the player wants it.
    var items: [QueueItem] { (played + (current.map { [$0] } ?? []) + added + rest).map(\.item) }
    var index: Int { played.count }
    public var isEmpty: Bool { current == nil }
    public var upcoming: [Entry] { added + rest }

    // MARK: Putting something on

    /// Starts a source at one of its songs. Songs before it can be reached by going back.
    mutating func play(_ s: QueueSource, _ songs: [SongRef], at i: Int = 0) {
        guard songs.indices.contains(i) else { return }
        let all = songs.enumerated().map { Entry(item: QueueItem($1), isAdded: false, order: $0) }
        source = s; isShuffled = false
        played = Array(all[..<i]); current = all[i]; rest = Array(all[(i + 1)...])
    }
    /// Starts a source in random order.
    mutating func shuffle(_ s: QueueSource, _ songs: [SongRef]) {
        guard !songs.isEmpty else { return }
        let all = songs.enumerated().map { Entry(item: QueueItem($1), isAdded: false, order: $0) }.shuffled()
        source = s; isShuffled = true
        played = []; current = all[0]; rest = Array(all.dropFirst())
    }
    /// Mixes what's left of the source, or puts it back in order. Added songs stay as they are.
    mutating func setShuffled(_ on: Bool) {
        guard on != isShuffled else { return }
        isShuffled = on
        if on { rest.shuffle() } else { rest.sort { $0.order < $1.order } }
    }

    /// Plays one song now, from a search or an artist's songs. Queue and source wait behind it, as they were.
    mutating func playNow(_ song: SongRef) {
        if let now = current { played.append(now) }
        current = Entry(item: QueueItem(song), isAdded: true, order: 0)
    }

    /// Takes back a change to what comes next. The song that plays by now goes on, and what played since doesn't return.
    mutating func bringBack(_ old: PlayQueue) {
        let gone = Set((played + (current.map { [$0] } ?? [])).map(\.id))
        added = old.added.filter { !gone.contains($0.id) }; rest = old.rest.filter { !gone.contains($0.id) }
        source = old.source; isShuffled = old.isShuffled
        if current == nil { self = old }
    }

    /// What was put on has changed meanwhile, as a playlist that's still being written does. The song that plays goes on.
    mutating func follow(_ s: QueueSource, _ songs: [SongRef]) {
        source = s
        func place(_ e: Entry?) -> Int? { e.flatMap { e in e.isAdded ? nil : songs.firstIndex { $0.id == e.songID } } }
        let here = place(current) ?? played.compactMap(place).max() ?? -1
        let old = Dictionary(rest.map { ($0.songID, $0) }) { a, _ in a }, done = Set((played + (current.map { [$0] } ?? [])).filter { !$0.isAdded }.map(\.songID))
        let all = songs.enumerated().filter { isShuffled ? !done.contains($0.element.id) : $0.offset > here }.map { i, s in
            var e = old[s.id] ?? Entry(item: QueueItem(s), isAdded: false, order: i); e.order = i; return e
        }
        guard isShuffled else { rest = all; return }
        // What was shuffled stays in its order, and what's new comes in anywhere.
        let now = Dictionary(all.map { ($0.songID, $0) }) { a, _ in a }
        rest = rest.compactMap { now[$0.songID] }
        for e in all where old[e.songID] == nil { rest.insert(e, at: Int.random(in: 0...rest.count)) }
    }

    // MARK: Adding by hand


    mutating func playNext(_ songs: [SongRef]) { add(songs, at: 0) }
    mutating func addToQueue(_ songs: [SongRef]) { add(songs, at: added.count) }
    private mutating func add(_ songs: [SongRef], at i: Int) {
        added.insert(contentsOf: songs.map { Entry(item: QueueItem($0), isAdded: true, order: 0) }, at: i)
        if current == nil, !added.isEmpty { current = added.removeFirst() }
    }

    mutating func remove(_ ids: Set<UUID>) { added.removeAll { ids.contains($0.id) }; rest.removeAll { ids.contains($0.id) } }
    mutating func clearAdded() { added = [] }
    mutating func clear() { self = PlayQueue() }

    /// Moves an upcoming song in front of another one, or to the end of its group. Dropped among the added songs it
    /// becomes one of them, and dropped in the rest it belongs to the rest.
    mutating func move(_ ids: [UUID], toAdded: Bool, before other: UUID?) {
        guard other.map({ !ids.contains($0) }) ?? true else { return }
        var moved = ids.compactMap { id in upcoming.first { $0.id == id } }
        remove(Set(ids))
        for i in moved.indices { moved[i].isAdded = toAdded }
        if toAdded { added.insert(contentsOf: moved, at: other.flatMap { o in added.firstIndex { $0.id == o } } ?? added.count) }
        else { rest.insert(contentsOf: moved, at: other.flatMap { o in rest.firstIndex { $0.id == o } } ?? rest.count) }
    }

    // MARK: Going on

    /// Makes a song the current one, wherever it is. From the added ones it's taken out and the others stay; in the rest
    /// it skips what lies before it and leaves the added songs alone; going back puts the later songs in front again.
    @discardableResult mutating func go(to id: UUID) -> Bool {
        guard let now = current, now.id != id else { return current?.id == id }
        if let i = added.firstIndex(where: { $0.id == id }) { played.append(now); current = added.remove(at: i) }
        else if let i = rest.firstIndex(where: { $0.id == id }) {
            played.append(now); played += rest[..<i]; current = rest[i]; rest.removeFirst(i + 1)
        } else if let i = played.firstIndex(where: { $0.id == id }) {
            let back = Array(played[(i + 1)...]) + [now]
            current = played[i]; played.removeSubrange(i...)
            added = back.filter(\.isAdded) + added; rest = back.filter { !$0.isAdded } + rest
        } else { return false }
        return true
    }

    /// With repeat on, the player starts over by itself; the played songs become the rest again.
    mutating func startOver(at id: UUID) {
        guard upcoming.isEmpty, let now = current else { return }
        // Songs added by hand were meant once.
        rest = (played + [now]).filter { !$0.isAdded || $0.id == id }; played = []
        if let i = rest.firstIndex(where: { $0.id == id }) { current = rest.remove(at: i) } else if !rest.isEmpty { current = rest.removeFirst() }
    }
}

extension PlayQueue {
    struct Saved: Codable, Sendable {
        struct Item: Codable, Sendable { var song: String, isAdded: Bool, order: Int }
        var source: QueueSource?
        var isShuffled: Bool
        var played: [Item]
        var current: Item?
        var added: [Item]
        var rest: [Item]
    }
    var saved: Saved {
        func s(_ e: Entry) -> Saved.Item { .init(song: e.songID, isAdded: e.isAdded, order: e.order) }
        return Saved(source: source, isShuffled: isShuffled, played: played.map(s), current: current.map(s), added: added.map(s), rest: rest.map(s))
    }
    /// Songs that left the library since are left out.
    init(_ s: Saved, find: (String) -> Song?) {
        func e(_ i: Saved.Item) -> Entry? { find(i.song).map { Entry(item: QueueItem($0.ref), isAdded: i.isAdded, order: i.order) } }
        self.init(source: s.source, isShuffled: s.isShuffled, played: s.played.compactMap(e), current: s.current.flatMap(e), added: s.added.compactMap(e), rest: s.rest.compactMap(e))
    }
    /// Without a current song, the next one takes its place.
    init(source: QueueSource?, isShuffled: Bool, played: [Entry], current: Entry?, added: [Entry], rest: [Entry]) {
        self.init()
        self.played = played; self.added = added; self.rest = rest
        self.current = current ?? (!added.isEmpty ? self.added.removeFirst() : !rest.isEmpty ? self.rest.removeFirst() : nil)
        if self.current == nil { self.played = [] } else { self.source = source; self.isShuffled = isShuffled }
    }
}
