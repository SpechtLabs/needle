import Foundation

/// What was played on this device. needle keeps it itself, so that it works without a server.
public struct History: Sendable, Codable, Equatable {
    public struct Play: Sendable, Codable, Hashable {
        public var songID: String, albumID: String, at: Date
        /// Heard to the end, or nearly.
        public var isWhole: Bool
        public init(songID: String, albumID: String, at: Date, isWhole: Bool) { self.songID = songID; self.albumID = albumID; self.at = at; self.isWhole = isWhole }
    }

    /// Oldest first.
    public private(set) var plays: [Play] = []
    /// Songs somebody left soon after they began. Files from before this was counted don't have it.
    public var skips: [Play] { left ?? [] }
    private var left: [Play]?
    /// From here on the server counts these plays too.
    public private(set) var sharedSince: Date?
    public init() {}
    /// What the server has from all devices, the oldest first. It doesn't say whether a song was heard to the end.
    public init(server plays: [Play]) { self.plays = plays; sharedSince = .distantPast }
    public mutating func share(from d: Date) { if sharedSince == nil { sharedSince = d } }
    /// How many of a song's plays the server's number has in it, if that was read at `d`.
    func shared(until d: Date?) -> [String: Int] {
        guard let sharedSince, let d else { return [:] }
        return plays.reduce(into: [:]) { if $1.at >= sharedSince, $1.at <= d { $0[$1.songID, default: 0] += 1 } }
    }

    public mutating func addSkip(_ p: Play) { left = Array((skips + [p]).suffix(2000)) }

    public mutating func add(_ p: Play) {
        plays.append(p)
        // Ten thousand plays are a few years. The file stays small.
        if plays.count > 10_000 { plays.removeFirst(plays.count - 10_000) }
    }

    /// The pile next to the player: every album once, last played on top.
    public func recentAlbums(_ limit: Int = 50) -> [String] {
        var seen = Set<String>(), out: [String] = []
        for p in plays.reversed() where seen.insert(p.albumID).inserted { out.append(p.albumID); if out.count == limit { break } }
        return out
    }

    public func lastPlayed(album id: String) -> Date? { plays.last { $0.albumID == id }?.at }

    /// Albums by how long they've been left alone, never played ones first. `known` adds what the server says about plays elsewhere.
    public func neglected(_ albumIDs: [String], known: [String: Date] = [:]) -> [String] {
        var last: [String: Date] = known
        for p in plays { last[p.albumID] = max(last[p.albumID] ?? .distantPast, p.at) }
        return albumIDs.enumerated().sorted { a, b in
            let (x, y) = (last[a.element] ?? .distantPast, last[b.element] ?? .distantPast)
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }
}

/// A small file that's written a moment after it changed.
public actor Keeper<Value: Codable & Sendable> {
    private let url: URL
    private var pending: Value?, writing: Task<Void, Never>?
    public init(_ url: URL) { self.url = url }
    public nonisolated func load() -> Value? { (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) } }
    public func save(_ v: Value) {
        pending = v
        if writing == nil { writing = Task { try? await Task.sleep(for: .seconds(1)); flush() } }
    }
    public func flush() {
        writing = nil
        guard let v = pending, let d = try? JSONEncoder().encode(v) else { return }
        pending = nil
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? d.write(to: url, options: .atomic)
    }
}
