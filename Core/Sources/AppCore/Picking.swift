import Foundation
import Library
import OpenSubsonic

/// The songs somebody loves. The server's stars are only read; what's changed here stays on this device and wins.
public struct Hearts: Codable, Sendable, Equatable {
    var stars: [String: Date] = [:], given: [String: Date] = [:], taken: Set<String> = []
    public init() {}
    public func contains(_ id: String) -> Bool { given[id] != nil || (stars[id] != nil && !taken.contains(id)) }
    /// The last one given comes first.
    public var ids: [String] {
        stars.filter { !taken.contains($0.key) }.merging(given) { max($0, $1) }.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.map(\.key)
    }
    mutating func set(_ on: Bool, _ id: String, _ now: Date) {
        if on { taken.remove(id); if stars[id] == nil { given[id] = now } } else { given[id] = nil; if stars[id] != nil { taken.insert(id) } }
    }
}

/// What the picks were made for: the day and the library. While little is known yet, each bit more counts as well.
struct PickedFor: Equatable, Codable { var day: Date, library: Int, added: Date?, plays: Int, hearts: Int, lists: Int }
/// The picks of a day, kept so that they're still the same after a restart.
struct Picked: Codable, Sendable { var made: PickedFor, picks: Taste.Picks }

extension AppModel {
    public func isLoved(_ s: Song) -> Bool { hearts.contains(s.id) }
    public var lovedSongs: [Song] { hearts.ids.compactMap { catalogue.song($0) } }
    public func love(_ songs: [Song], _ on: Bool) {
        for s in songs { hearts.set(on, s.id, .now) }
        let copy = hearts
        Task { await heartsFile.save(copy) }
    }

    func readStars() async {
        guard let client, let r = try? await client.starred() else { return }
        let stars = Dictionary(r.songs.map { ($0.id, $0.starred ?? .distantPast) }) { a, _ in a }
        guard stars != hearts.stars else { return }
        hearts.stars = stars; hearts.taken.formIntersection(stars.keys)
        await heartsFile.save(hearts)
    }

    /// Works out what to propose. Costs nothing if nothing changed since the last time.
    public func pick(now: Date = .now) async {
        // The stars and the playlists come first, or the picks would change under somebody's eyes a moment later.
        guard isRestored, connection != .connecting else { return }
        let f = PickedFor(day: Calendar.current.startOfDay(for: now), library: catalogue.albums.reduce(0) { $0 + $1.songs.count }, added: catalogue.albums.compactMap(\.created).max(), plays: min(5, history.plays.count / 10), hearts: min(3, hearts.ids.count), lists: min(5, playlists.reduce(0) { $0 + $1.songIDs.count } / 10))
        guard f != picked, !catalogue.isEmpty else { return }
        picked = f
        let e = Taste.Evidence(catalogue: catalogue, history: history, playlists: playlists.map(\.songIDs), loved: Set(hearts.ids), now: now)
        let p = await Task.detached(priority: .userInitiated) { Taste(e).picks() }.value
        guard picked == f else { return }
        picks = p; await picksFile.save(Picked(made: f, picks: p))
    }
    public var pickedSongs: [Song] { picks.songs.compactMap { catalogue.song($0.id) } }

    /// Playlists and albums that were put on, as long as they exist.
    public var recentSources: [QueueSource] {
        recent.filter { r in r.kind == .playlist ? playlists.contains { $0.id == r.id } : catalogue.album(r.id) != nil }
    }
}
