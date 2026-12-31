import Foundation
import Library
import OpenSubsonic

/// The songs somebody loves: the server's stars, and what was changed here and still has to get there.
public struct Hearts: Codable, Sendable, Equatable {
    /// What the server had when it was last asked, and the changes it hasn't confirmed.
    var stars: [String: Date] = [:], given: [String: Date] = [:], taken: Set<String> = []
    public init() {}
    public func contains(_ id: String) -> Bool { given[id] != nil || (stars[id] != nil && !taken.contains(id)) }
    /// The ones that were there at a moment. Hearts have a date, so every device finds the same.
    func ids(until d: Date) -> Set<String> { Set(stars.filter { !taken.contains($0.key) }.merging(given) { max($0, $1) }.filter { $0.value <= d }.keys) }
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
    /// Every rating of songs and artists the server has. Nil if it only tells them with the library.
    var served: [String: Int]?
    /// Those of the artists, from a server that doesn't have them in one list.
    var artists: [String: Int]?
    /// Oldest first.
    var plays: [Heard] = []
}

/// The last picks, kept so that something is there at once after a restart.
struct Picked: Codable, Sendable { var picks: Taste.Picks }

/// What the server said sounds like the songs somebody likes most, and the day it was asked.
struct Sounds: Codable, Sendable, Equatable { var day: Date, like: [String: [String]] }

/// Which way somebody wants to steer the suggestions. It's kept as the rating on the server, so that every device knows it.
public enum Steer: Sendable { case more, less, never, neutral
    /// No stars are the same as three, and from there it goes up or down.
    /// What comes out of a step.
    public func next(from now: Int) -> Int { stars(from: now) }
    func stars(from now: Int) -> Int {
        let n = now == 0 ? 3 : now
        let to = switch self { case .more: min(5, n + 1); case .less: max(2, n - 1); case .never: 1; case .neutral: 3 }
        return to == 3 ? 0 : to
    }
}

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
    public func rating(_ s: Song) -> Int { outbox.ratings[s.id] ?? outbox.rated[s.id] ?? (outbox.served.map { $0[s.id] ?? 0 } ?? (catalogue.song(s.id) ?? s).userRating ?? 0) }
    public func rating(artist id: String) -> Int { outbox.ratings[id] ?? outbox.rated[id] ?? (outbox.served ?? outbox.artists)?[id] ?? 0 }
    public func rate(_ songs: [Song], _ stars: Int) {
        for s in songs where rating(s) != stars { outbox.ratings[s.id] = min(5, max(0, stars)) }
        saveOutbox(); sendMarks(); Task { await pick() }
    }
    public func steer(_ songs: [Song], _ to: Steer) {
        for s in songs { let n = rating(s), new = to.stars(from: n); if n != new, !(n == 3 && new == 0) { outbox.ratings[s.id] = new } }
        saveOutbox(); sendMarks(); Task { await pick() }
    }
    public func steer(artist id: String, _ to: Steer) {
        let n = rating(artist: id), new = to.stars(from: n)
        if n != new { outbox.ratings[id] = new }
        saveOutbox(); sendMarks(); Task { await pick() }
    }
    /// Somebody never wants to have it suggested, or nothing by one of its artists.
    public func isNeverSuggested(_ s: Song) -> Bool { rating(s) == 1 || Self.artists(of: s).contains { rating(artist: $0) == 1 } }
    private static func artists(of s: Song) -> [String] { s.artists.isEmpty ? [s.artistID].compactMap(\.self) : s.artists.map(\.id) }
    /// What was ruled out, to be able to take it back.
    public var neverSuggested: (songs: [Song], artists: [(id: String, name: String)]) {
        var artists: [String: String] = [:]
        for a in catalogue.albums { for s in a.songs { for x in s.artists where artists[x.id] == nil && rating(artist: x.id) == 1 { artists[x.id] = x.name } } }
        for a in catalogue.artists where rating(artist: a.id) == 1 { artists[a.id] = a.name }
        return (catalogue.albums.flatMap(\.songs).filter { rating($0) == 1 }, artists.map { (id: $0.key, name: $0.value) }.sorted { ($0.name, $0.id) < ($1.name, $1.id) })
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

    /// Reads what other devices played and rated. A quiet look comes every few seconds, so this doesn't happen each time.
    func readShared() async {
        guard let client, !prefersOffline else { return }
        if let readAt, .now - readAt < .seconds(60) { return }
        readAt = .now
        do {
            let known = heard?.last?.id, new = try await client.plays(after: known)
            guard client === self.client else { return }
            if heard == nil || !new.isEmpty { heard = (heard ?? []) + new; await heardFile.save(heard) }
            let sent = outbox.rated, all = try await client.ratings()
            guard client === self.client else { return }
            let before = outbox
            outbox.served = all; for (id, n) in sent where outbox.rated[id] == n { outbox.rated[id] = nil }
            if outbox != before { saveOutbox() }
        } catch ClientError.notAllowed, ClientError.notSubsonic, ClientError.signedOut {
            // Only Subsonic here. The songs' ratings come with the library, the artists' in their own list.
            guard client === self.client, let list = try? await client.artists(), client === self.client else { return }
            let all = Dictionary(list.flatMap(\.artists).compactMap { a in a.userRating.map { (a.id, $0) } }) { a, _ in a }
            if outbox.artists != all { outbox.artists = all; saveOutbox() }
        } catch {}
    }

    /// Works out what to propose. It goes by what the server knew when the day began, so that every device of a person finds the same,
    /// and nothing changes because a song was heard. Playlists and ratings have no date there; they count as they are.
    public func pick(now: Date = .now) async {
        guard isRestored, connection != .connecting, !catalogue.isEmpty else { return }
        let day = Calendar.current.startOfDay(for: now), lists = playlists.map(\.songIDs)
        var ratings = (outbox.served ?? outbox.artists ?? [:]).merging(outbox.rated) { $1 }.merging(outbox.ratings) { $1 }
        ratings = ratings.filter { $0.value > 0 || outbox.served == nil }
        var past = history
        if let heard {
            // Those that wait to be sent count on the other devices as soon as they've arrived.
            let all = heard.map { ($0.songID, $0.at) } + outbox.plays.map { ($0.songID, $0.at) }
            past = History(server: all.map { .init(songID: $0.0, albumID: "", at: $0.1, isWhole: true) })
        }
        var e = Taste.Evidence(catalogue: catalogue, history: past, playlists: lists, loved: hearts.ids(until: day), ratings: ratings, knowsRatings: outbox.served != nil, now: day)
        var h = Hasher()
        h.combine(day); h.combine(catalogue.fetched); h.combine(e.loved); h.combine(lists); h.combine(ratings); h.combine(past.plays.count); h.combine(past.plays.last); h.combine(connection == .connected)
        // Something went unanswered. After ten minutes that's reason enough to try again.
        h.combine(unheardAt.map { .now - $0 > .seconds(600) } ?? false)
        let f = h.finalize()
        guard f != picked else { return }
        picked = f
        let all = hearts.ids(until: now)
        /// The first day, something from today is better than nothing at all.
        func taste(_ e: Taste.Evidence) async -> (taste: Taste, evidence: Taste.Evidence) {
            await Task.detached(priority: .userInitiated) {
                let t = Taste(e)
                if t.isInformed { return (t, e) }
                var today = e; today.now = now; today.loved = all
                return (Taste(today), today)
            }.value
        }
        var t = await taste(e)
        guard picked == f else { return }
        e = t.evidence
        // The server may take a moment to answer. Until then there's what was picked before, or on the first start a mix without it.
        if picks.songs.isEmpty { let p = await Task.detached { [t] in t.taste.picks() }.value; guard picked == f else { return }; picks = p }
        /// With what's known by now about the sound.
        let settle = { [self] in
            guard picked == f else { return }
            if let like = sounds?.like, !like.isEmpty { e.sounds = like; t = await taste(e) }
            let p = await Task.detached(priority: .userInitiated) { [t] in t.taste.picks() }.value
            guard picked == f else { return }
            if picks != p { picks = p; await picksFile.save(Picked(picks: p)) }
        }
        let seeds = t.taste.seeds
        listening?.cancel()
        // Whoever connects or signs in doesn't wait for up to twelve answers.
        guard asks(seeds, day) else { return await settle() }
        listening = Task { await listen(seeds, day); await settle() }
    }

    private func asks(_ seeds: [String], _ day: Date) -> Bool {
        client != nil && connection == .connected && !prefersOffline && seeds.contains { sounds?.day != day || sounds?.like[$0] == nil }
    }

    /// Asks the server what sounds like these songs, once a day for each.
    private func listen(_ seeds: [String], _ day: Date) async {
        guard let client, connection == .connected, !prefersOffline, !seeds.isEmpty else { return }
        let old = sounds, known = old?.day == day ? old!.like : [:], missing = seeds.filter { known[$0] == nil }
        if missing.isEmpty { return }
        unheardAt = nil
        do {
            guard try await client.knowsSounds() else {
                if client === self.client, !Task.isCancelled, sounds != nil { sounds = nil; await soundsFile.save(nil) }
                return
            }
        } catch { if !Task.isCancelled { unheardAt = .now }; return }
        var now = known
        for id in missing {
            do { now[id] = try await client.soundsLike(songID: id).map(\.song.id) } catch {
                // A server in trouble isn't asked eleven times more. Yesterday's answers do for now.
                guard client === self.client, !Task.isCancelled else { return }
                unheardAt = .now
                if let old { sounds = Sounds(day: old.day, like: old.like.merging(now) { $1 }) } else { sounds = Sounds(day: .distantPast, like: now) }
                return
            }
            guard client === self.client, !Task.isCancelled else { return }
        }
        let new = Sounds(day: day, like: now)
        if sounds != new { sounds = new; await soundsFile.save(new) }
    }
    public var pickedSongs: [Song] { picks.songs.compactMap { catalogue.song($0.id) } }

    /// Playlists and albums that were put on, as long as they exist.
    public var recentSources: [QueueSource] {
        recent.filter { r in r.kind == .playlist ? playlists.contains { $0.id == r.id } : catalogue.album(r.id) != nil }
    }
}
