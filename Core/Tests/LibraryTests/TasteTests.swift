import Foundation
@testable import Library
import MockServer
import OpenSubsonic
import Testing

@Suite struct TasteTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static func library() async throws -> Catalogue {
        let mock = MockNavidrome(signIn: .password(user: "demo", password: "demo"))
        let client = Client(server: try await mock.start(), credentials: .password(user: "demo", password: "demo"))
        var full: [Album] = []
        for try await a in client.allAlbums() {
            var b = try await client.album(id: a.id)
            // The demo has plays and stars of its own. Here only what a test says counts.
            for i in b.songs.indices { b.songs[i].playCount = nil; b.songs[i].userRating = nil }
            full.append(b)
        }
        return Catalogue(albums: full)
    }
    private func plays(_ songs: [Song], _ c: Catalogue, daysAgo: Double, times: Int = 1) -> History {
        var h = History()
        for s in songs { for _ in 0..<times { h.add(.init(songID: s.id, albumID: c.album(ofSong: s.id)!.id, at: Self.now - daysAgo * 86400, isWhole: true)) } }
        return h
    }

    @Test func whatIsPlayedShapesWhatIsPicked() async throws {
        let c = try await Self.library(), low = try #require(c.albums.first { $0.name == "Low Sun Motel" })
        let t = Taste(.init(catalogue: c, history: plays(Array(low.songs.prefix(5)), c, daysAgo: 3, times: 4), playlists: [], loved: [], now: Self.now))
        let reservoir = try #require(c.albums.first { $0.name == "The Long Way Round the Reservoir" })
        let same = t.fit(reservoir.songs[0], reservoir)
        // Same artist, same genre: ahead of everything by others.
        #expect(same.reason == .artist("The Paper Meridians"))
        for a in c.albums where !a.artists.contains(where: { $0.name == "The Paper Meridians" }) { #expect(a.songs.allSatisfy { t.fit($0, a).score < same.score }) }
        let p = t.picks()
        #expect(p.albums.first?.id == reservoir.id && !p.albums.contains { $0.id == low.id })
        #expect(p.songs.contains { c.album(ofSong: $0.id)?.id == reservoir.id })
    }

    @Test func aMixIsVariedAndHasSurprises() async throws {
        let c = try await Self.library(), low = try #require(c.albums.first { $0.name == "Low Sun Motel" })
        let p = Taste(.init(catalogue: c, history: plays(low.songs, c, daysAgo: 1, times: 9), playlists: [], loved: [], now: Self.now)).picks()
        #expect(p.songs.count == 25 && Set(p.songs.map(\.id)).count == 25)
        let who = p.songs.compactMap { c.song($0.id)?.artist }
        #expect(Dictionary(grouping: who) { $0 }.values.allSatisfy { $0.count <= 4 })
        #expect(zip(who, who.dropFirst()).allSatisfy { $0 != $1 })
        #expect(p.songs.filter { $0.reason == .detour }.count >= 3)
        // Heard yesterday, so not again today.
        #expect(p.songs.filter { c.album(ofSong: $0.id)?.id == low.id }.count <= 1)
    }

    @Test func theChoiceHoldsForADayAndThenChanges() async throws {
        let c = try await Self.library(), songs = c.albums.flatMap { $0.songs.prefix(1) }
        func on(_ d: Date) -> Taste.Picks { Taste(.init(catalogue: c, history: plays(songs, c, daysAgo: 60), playlists: [], loved: [], now: d)).picks() }
        #expect(on(Self.now) == on(Self.now))
        #expect(on(Self.now).songs != on(Self.now + 86400).songs)
    }

    @Test func oldPlaysFadeAndSkipsCountAgainst() async throws {
        let c = try await Self.library(), a = try #require(c.albums.first { $0.name == "Low Sun Motel" }), b = try #require(c.albums.first { $0.name == "Glasshouse Weather" })
        var h = plays(Array(a.songs.prefix(3)), c, daysAgo: 300)
        for s in b.songs.prefix(3) { h.add(.init(songID: s.id, albumID: b.id, at: Self.now - 86400, isWhole: true)) }
        func fit(_ h: History, _ x: Album) -> Double { Taste(.init(catalogue: c, history: h, playlists: [], loved: [], now: Self.now)).fit(x.songs[5], x).score }
        #expect(fit(h, b) > fit(h, a) * 3)
        let before = fit(h, b)
        for s in b.songs.prefix(6) { h.addSkip(.init(songID: s.id, albumID: b.id, at: Self.now, isWhole: false)) }
        for s in a.songs.prefix(3) { h.add(.init(songID: s.id, albumID: a.id, at: Self.now, isWhole: true)) }
        #expect(fit(h, b) < before)
    }

    @Test func ratingsSteer() async throws {
        let c = try await Self.library(), low = try #require(c.albums.first { $0.name == "Low Sun Motel" }), h = plays(low.songs, c, daysAgo: 40, times: 3)
        func picks(_ r: [String: Int], _ d: Int = 0) -> [Song] { Taste(.init(catalogue: c, history: h, playlists: [], loved: [], ratings: r, now: Self.now + Double(d) * 86400)).picks().songs.compactMap { c.song($0.id) } }
        let artist = try #require(low.songs[0].artists.first?.id)
        func count(_ r: [String: Int]) -> Int { (0..<20).reduce(0) { n, d in n + picks(r, d).filter { $0.artists.contains { $0.id == artist } }.count } }
        let usual = count([:]), less = count([artist: 2])
        #expect(usual > 20 && less * 10 < usual * 6 && count([artist: 1]) == 0, "\(usual) \(less) \(count([artist: 1]))")
        let song = picks([:])[0]
        #expect(!picks([song.id: 1]).contains { $0.id == song.id })
    }

    @Test func companyInPlaylistsCounts() async throws {
        let c = try await Self.library()
        func first(_ n: String) throws -> Album { try #require(c.albums.first { $0.name == n }) }
        let liked = try first("Low Sun Motel"), beside = try first("Small Hours Almanac"), other = try first("Night Ferry Timetable")
        let h = plays(liked.songs, c, daysAgo: 1, times: 3)
        let lone = Taste(.init(catalogue: c, history: h, playlists: [], loved: [], now: Self.now))
        let shared = Taste(.init(catalogue: c, history: h, playlists: [[liked.songs[0].id, beside.songs[0].id]], loved: [], now: Self.now))
        #expect(shared.fit(beside.songs[1], beside).score > lone.fit(beside.songs[1], beside).score + 0.1)
        #expect(abs(shared.fit(other.songs[1], other).score - lone.fit(other.songs[1], other).score) < 0.1)
    }

    @Test func withoutAnyEvidenceThereIsStillAMix() async throws {
        let c = try await Self.library()
        let t = Taste(.init(catalogue: c, history: History(), playlists: [], loved: [], now: Self.now)), p = t.picks()
        #expect(!t.isInformed && p.songs.count == 25 && p.albums.count == 12)
        #expect(Taste(.init(catalogue: Catalogue(), history: History(), playlists: [], loved: [], now: Self.now)).picks() == Taste.Picks())
    }

    @Test func ourOwnPlaysArentCountedAgainFromTheServer() {
        let start = Self.now - 1000
        var h = History()
        h.add(.init(songID: "a", albumID: "x", at: start - 500, isWhole: true))
        #expect(h.shared(until: Self.now).isEmpty)
        h.share(from: start); h.share(from: start + 300)
        for t in [0.0, 100, 900] { h.add(.init(songID: "a", albumID: "x", at: start + t, isWhole: true)) }
        #expect(h.shared(until: start + 500) == ["a": 2], "neither the one from before nor the one after the library was read")
        #expect(h.shared(until: nil).isEmpty)
    }

    @Test func aHistoryFromBeforeSkipsCanBeRead() throws {
        #expect(try JSONDecoder().decode(History.self, from: Data(#"{"plays":[]}"#.utf8)).skips.isEmpty)
    }
}
