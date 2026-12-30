import Foundation
import Library
import OpenSubsonic

/// The songs somebody loves: the server's stars, and what was changed here and still has to get there.
public struct Hearts: Codable, Sendable, Equatable {
    /// What the server had when it was last asked, and the changes it hasn't confirmed.
    var stars: [String: Date] = [:], given: [String: Date] = [:], taken: Set<String> = []
    public init() {}
    public func contains(_ id: String) -> Bool { given[id] != nil || (stars[id] != nil && !taken.contains(id)) }
    /// The last one given comes first.
    public var ids: [String] {
        stars.filter { !taken.contains($0.key) }.merging(given) { max($0, $1) }.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.map(\.key)
    }
    mutating func set(_ on: Bool, _ id: String, _ now: Date) {
        guard on != contains(id) else { return }
        // Also noted when it looks needless: an answer may have got lost, and then the server has something else than we think.
        if on { taken.remove(id); given[id] = now } else { given[id] = nil; taken.insert(id) }
    }
    /// What the server has now. Changes it already knows are done.
    mutating func settle(on now: [String: Date]) {
        stars = now; taken.formIntersection(now.keys); given = given.filter { now[$0.key] == nil }
    }
    /// The server took it. Somebody may have changed their mind while it was on its way; that stays to be sent.
    mutating func sent(_ on: Bool, _ ids: [String], _ before: Hearts) {
        for id in ids {
            if on { stars[id] = before.given[id]; if given[id] == before.given[id] { given[id] = nil } } else { stars[id] = nil; if given[id] == nil { taken.remove(id) } }
        }
    }
    /// The server doesn't know this song any more.
    mutating func drop(_ id: String) { stars[id] = nil; given[id] = nil; taken.remove(id) }
}

/// Ratings and plays on their way to the server.
struct Outbox: Codable, Sendable, Equatable {
    struct Heard: Codable, Sendable, Equatable {
        var songID: String, at: Date
        /// It was sent once without an answer, so the server may have counted it.
        var wasSent = false
    }
    /// Zero takes a rating away.
    var ratings: [String: Int] = [:]
    /// Ratings the server has, while the catalogue still shows the ones from before.
    var rated: [String: Int] = [:]
    /// Oldest first.
    var plays: [Heard] = []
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
        if kept.contains("songs:favorites") { Task { await loadByItself() } }
        Task { await heartsFile.save(hearts) }
        sendMarks()
    }

    /// One to five, or zero for none.
    public func rating(_ s: Song) -> Int { outbox.ratings[s.id] ?? outbox.rated[s.id] ?? (catalogue.song(s.id) ?? s).userRating ?? 0 }
    public func rate(_ songs: [Song], _ stars: Int) {
        for s in songs where rating(s) != stars { outbox.ratings[s.id] = min(5, max(0, stars)) }
        saveOutbox(); sendMarks()
    }
    /// Notes a play for the server. Without the right to write there's nobody to tell.
    func count(_ id: String, at d: Date) {
        guard access != .readOnly else { return }
        outbox.plays.append(.init(songID: id, at: d)); saveOutbox(); sendMarks()
    }
    private func saveOutbox() { Task { await outboxFile.save(outbox) } }

    /// A moment later, so that a heart given by mistake and taken back never leaves the device.
    private func sendMarks() {
        sendingMarks?.cancel()
        sendingMarks = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled, connection == .connected { Task { await syncMarks() } }
        }
    }

    /// Fetches the server's stars, then sends hearts, ratings and plays. One run at a time, like the playlists.
    func syncMarks() async {
        if let syncingMarks { marksAgain = true; await syncingMarks.value; return }
        let run = Task {
            defer { syncingMarks = nil }
            for _ in 0..<5 {
                marksAgain = false
                guard let client, !prefersOffline, !Task.isCancelled else { return }
                let before = hearts, waiting = outbox
                // Each on its own: a server that refuses one of them may still take the others.
                try? await exchangeHearts(client)
                if client.access != .readOnly { try? await sendRatings(client); try? await sendPlays(client); if outbox != waiting { saveOutbox() } }
                if hearts != before { await heartsFile.save(hearts) }
                if !marksAgain { return }
            }
        }
        syncingMarks = run
        await run.value
    }

    private func exchangeHearts(_ client: Client) async throws {
        let r = try await client.starred()
        guard client === self.client else { return }
        var now = hearts
        now.settle(on: Dictionary(r.songs.map { ($0.id, $0.starred ?? .distantPast) }) { a, _ in a })
        if now != hearts { hearts = now }
        guard client.access != .readOnly else { return }
        let wanted = hearts
        // The oldest first, so that the server has them in the same order.
        for (on, all) in [(true, wanted.given.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key)), (false, wanted.taken.sorted())] {
            for i in stride(from: 0, to: all.count, by: 50) { try await send(on, Array(all[i..<min(i + 50, all.count)]), wanted, client) }
        }
    }

    private func send(_ on: Bool, _ ids: [String], _ wanted: Hearts, _ client: Client) async throws {
        do {
            if on { try await client.star(songs: ids) } else { try await client.unstar(songs: ids) }
            if client === self.client { hearts.sent(on, ids, wanted) }
        } catch ClientError.notFound {
            // One song that's gone mustn't hold up the others.
            if ids.count == 1 { if client === self.client { hearts.drop(ids[0]) } } else { for id in ids { try await send(on, [id], wanted, client) } }
        }
    }

    private func sendRatings(_ client: Client) async throws {
        for (id, stars) in outbox.ratings {
            var isGone = false
            do { try await client.setRating(id: id, rating: stars) } catch ClientError.notFound { isGone = true }
            guard client === self.client else { return }
            if !isGone { outbox.rated[id] = stars }
            // Rated again in the meantime: that one is still to be sent.
            if outbox.ratings[id] == stars { outbox.ratings[id] = nil }
        }
    }

    private func sendPlays(_ client: Client) async throws {
        while let p = outbox.plays.first {
            do {
                // The answer got lost the last time. The server says when it counted the song last.
                var isCounted = false
                if p.wasSent, let d = try await client.song(id: p.songID).played { isCounted = d >= p.at.addingTimeInterval(-1) }
                guard client === self.client, outbox.plays.first == p else { return }
                if !isCounted {
                    outbox.plays[0].wasSent = true; saveOutbox()
                    try await client.scrobble([.init(songID: p.songID, date: p.at)])
                }
            } catch ClientError.notFound {}
            guard client === self.client, !outbox.plays.isEmpty else { return }
            outbox.plays.removeFirst()
        }
    }

    /// Works out what to propose. Costs nothing if nothing changed since the last time.
    public func pick(now: Date = .now) async {
        // The stars and the playlists come first, or the picks would change under somebody's eyes a moment later.
        guard isRestored, connection != .connecting else { return }
        let f = PickedFor(day: Calendar.current.startOfDay(for: now), library: catalogue.albums.reduce(0) { $0 + $1.songs.count }, added: catalogue.albums.compactMap(\.created).max(), plays: min(5, history.plays.count / 10), hearts: min(3, hearts.ids.count), lists: min(5, playlists.reduce(0) { $0 + $1.songIDs.count } / 10))
        guard f != picked, !catalogue.isEmpty else { return }
        picked = f
        let e = Taste.Evidence(catalogue: catalogue, history: history, playlists: playlists.map(\.songIDs), loved: Set(hearts.ids), ratings: outbox.rated.merging(outbox.ratings) { $1 }, now: now)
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
