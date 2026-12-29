import Foundation
import MockServer
import OpenSubsonic
@testable import Suggestions
import Testing

/// Stands in for a model: remembers what it was asked and gives a prepared answer.
private final class Model: @unchecked Sendable {
    private let lock = NSLock(); private var _asked: [HTTPRequest] = []
    var asked: [HTTPRequest] { lock.withLock { _asked } }
    private(set) var server: HTTPServer!
    let address: URL
    init(status: Int = 200, stop: String = "end_turn", _ text: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["content": [["type": "thinking", "thinking": ""], ["type": "text", "text": text]], "stop_reason": stop])
        let box = Box()
        let s = try HTTPServer { r in box.model?.note(r); var a = HTTPResponse(status: status, type: "application/json", body: body); if status == 302 { a.headers["Location"] = "http://127.0.0.1:9/" }; return a }
        address = try await s.start(); server = s; box.model = self
    }
    private final class Box: @unchecked Sendable { weak var model: Model? }
    private func note(_ r: HTTPRequest) { lock.withLock { _asked.append(r) } }
}

private func library() async throws -> [Album] {
    let mock = MockNavidrome(signIn: .proxy), client = Client(server: try await mock.start(), credentials: .none)
    var out: [Album] = []
    for try await a in client.allAlbums() { out.append(try await client.album(id: a.id)) }
    return out
}

@Suite struct SuggestionsTests {
    @Test func theWholeLibraryGoesAlongAndTheAnswerIsChecked() async throws {
        let albums = try await library(), list = Listing(albums), mine = Array(albums[3].songs.prefix(2))
        let good = list.songs[40], n = 41, inAlready = try #require(list.number(mine[0]))
        let m = try await Model("Here you go:\n{\"songs\":[{\"song\":\(n),\"reason\":\"slow piano, like the first one.\"},{\"song\":\(inAlready),\"reason\":\"in already\"},{\"song\":99999,\"reason\":\"made up\"},{\"song\":0,\"reason\":\"x\"},{\"song\":\(n),\"reason\":\"twice\"}]}")
        let got = try await MessagesModel(address: m.address, key: "k", model: "some-model").suggest(.init(name: "Late", songs: mine, wish: "more piano", albums: albums))
        #expect(got == [Suggestion(song: good, reason: "slow piano, like the first one")])

        let q = try #require(m.asked.first), body = try #require(try JSONSerialization.jsonObject(with: q.body) as? [String: Any])
        #expect(q.path == "/v1/messages" && q.headers["x-api-key"] == "k" && body["model"] as? String == "some-model")
        let text = String(decoding: q.body, as: UTF8.self)
        #expect(text.contains("more piano") && text.contains("Late"))
        // Only what a model needs: no server IDs, no paths.
        #expect(!text.contains(good.id) && list.songs.count == albums.reduce(0) { $0 + $1.songs.count })
        // The part with the library is the same next time, so it can be kept.
        let system = try #require(body["system"] as? [[String: Any]])
        #expect((system[1]["text"] as? String)?.hasSuffix(list.text) == true && system[1]["cache_control"] != nil)
        // Only Claude's own address gets what only Claude understands.
        #expect(body["fallbacks"] == nil)
        #expect(try MessagesModel(key: "k", model: "x").request(.init(name: "", songs: [], albums: []), list).value(forHTTPHeaderField: "anthropic-beta") != nil)
    }

    @Test func reasonsWhyThereIsNothing() async throws {
        let albums = Array(try await library().prefix(2))
        func problem(_ status: Int, _ stop: String = "end_turn", _ text: String = "{\"songs\":[]}") async throws -> String? {
            let m = try await Model(status: status, stop: stop, text)
            do { _ = try await MessagesModel(address: m.address, key: "secret-key", model: "m").suggest(.init(name: "", songs: [], albums: albums)); return nil } catch let e as SuggestionError { return e.sentence }
        }
        #expect(try await problem(200) == nil)
        #expect(try await problem(401) == "The key wasn't accepted.")
        #expect(try await problem(404)?.contains("no model called m") == true)
        #expect(try await problem(302)?.contains("somewhere else") == true)
        #expect(try await problem(529)?.contains("529") == true)
        #expect(try await problem(200, "refusal") == "The model declined to answer.")
        #expect(try await problem(200, "end_turn", "No idea.") == "The model's answer couldn't be read.")
        await #expect(throws: SuggestionError("The model at 127.0.0.1 can't be reached.")) { try await MessagesModel(address: URL(string: "http://127.0.0.1:9")!, key: "", model: "m").suggest(.init(name: "", songs: [], albums: albums)) }
    }

    @Test func aTitleCantBreakOutOfItsLine() {
        #expect(Listing.line("One\n# Two\r\nThree") == "One # Two Three")
    }

    @Test func applesModelGetsAShortlistNearThePlaylist() async throws {
        let albums = try await library(), mine = Array(albums[5].songs.prefix(3))
        let near = AppleModel.near(.init(name: "", songs: mine, albums: albums), 30)
        #expect(near.count == 30 && Set(near.map(\.id)).isDisjoint(with: mine.map(\.id)))
        #expect(Dictionary(grouping: near) { $0.artist ?? "" }.values.allSatisfy { $0.count <= 3 })
        #expect(near.prefix(3).contains { $0.artist == mine[0].artist })
        // A wish counts more than the playlist.
        #expect(AppleModel.near(.init(name: "", songs: mine, wish: "vesper lanes", albums: albums), 30).first?.artist == "Vesper Lanes")
    }

    /// Asks a real model: `NEEDLE_MODEL_KEY=… swift test --filter aRealModel`. Uses the invented library.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["NEEDLE_MODEL_KEY"] != nil)) func aRealModelAnswers() async throws {
        let e = ProcessInfo.processInfo.environment, albums = try await library()
        let m = MessagesModel(address: e["NEEDLE_MODEL_ADDRESS"].flatMap(URL.init) ?? MessagesModel.claude, key: e["NEEDLE_MODEL_KEY"]!, model: e["NEEDLE_MODEL"] ?? "claude-opus-5-6")
        let t = ContinuousClock.now, got = try await m.suggest(.init(name: "Sunday Morning, Slowly", songs: Array(albums[5].songs.prefix(3)), albums: albums))
        print(ContinuousClock.now - t); for g in got { print(g.song.title, "|", g.song.artist ?? "", "|", g.reason) }
        #expect(!got.isEmpty)
    }
}
