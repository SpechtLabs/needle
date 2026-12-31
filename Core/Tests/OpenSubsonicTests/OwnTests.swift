import Foundation
import MockServer
@testable import OpenSubsonic
import Testing

@Suite struct OwnTests {
    @Test func playsAndRatings() async throws {
        let mock = MockNavidrome(signIn: .password(user: "demo", password: "demo")), url = try await mock.start()
        let c = Client(server: url, credentials: .password(user: "demo", password: "demo"), access: .personal)
        let songs = try await c.randomSongs(size: 3), then = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(try await c.plays(after: nil).isEmpty)
        for s in songs { try await c.scrobble([.init(songID: s.id, date: then)]) }
        let all = try await c.plays(after: nil)
        #expect(all.map(\.songID) == songs.map(\.id) && all.allSatisfy { $0.at == then })
        #expect(try await c.plays(after: all[1].id) == [all[2]])
        try await c.setRating(id: songs[0].id, rating: 2); try await c.setRating(id: songs[1].artistID!, rating: 1)
        #expect(try await c.ratings() == [songs[0].id: 2, songs[1].artistID!: 1])
        // One sign-in is enough, and nobody else gets to see the password.
        #expect(mock.requests.filter { $0.endpoint == "login" }.count == 1 && !mock.requests.contains { $0.items.contains { $0.value == "demo" && $0.name != "u" } })
    }

    @Test func manyPlaysComeInPages() async throws {
        let mock = MockNavidrome(signIn: .password(user: "demo", password: "demo")), url = try await mock.start()
        let c = Client(server: url, credentials: .password(user: "demo", password: "demo"), access: .personal), s = try await c.randomSongs(size: 1)[0]
        for i in 0..<45 { try await c.scrobble((0..<50).map { .init(songID: s.id, date: Date(timeIntervalSince1970: 1_790_000_000 + Double(i * 50 + $0))) }) }
        let all = try await c.plays(after: nil)
        #expect(all.count == 2250 && zip(all, all.dropFirst()).allSatisfy { $0.id < $1.id })
        #expect(try await c.plays(after: all[2100].id).count == 149)
    }

    @Test func thePasswordStaysOffOpenNetworks() async throws {
        func may(_ s: String, _ c: Credentials = .password(user: "a", password: "b")) -> Bool { Client(server: URL(string: s)!, credentials: c).mayUseOwn }
        for s in ["https://music.example.com", "http://192.168.1.4:4533", "http://100.80.1.2", "http://nas", "http://nas.local", "http://music.tail1234.ts.net", "http://172.20.0.3", "http://[fd7a::1]:4533"] { #expect(may(s), "\(s)") }
        for s in ["http://music.example.com", "http://8.8.8.8", "http://172.32.0.1", "http://100.128.0.1", "http://[2001:db8::1]"] { #expect(!may(s), "\(s)") }
        #expect(!may("https://music.example.com", .apiKey("k")) && !may("https://music.example.com", .none))
        await #expect(throws: ClientError.notAllowed) { try await Client(server: URL(string: "http://music.example.com")!, credentials: .password(user: "a", password: "b")).ratings() }
    }
}
