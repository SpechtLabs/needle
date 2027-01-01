import Foundation
import MockServer
import OpenSubsonic
@testable import Suggestions
import Testing

private func library() async throws -> [Album] {
    let mock = MockNavidrome(signIn: .proxy), client = Client(server: try await mock.start(), credentials: .none)
    var out: [Album] = []
    for try await a in client.allAlbums() { out.append(try await client.album(id: a.id)) }
    return out
}

@Suite struct SuggestionsTests {
    /// Unknown numbers, songs that are in already, repetitions and full stops are dropped.
    @Test func anAnswerIsChecked() async throws {
        let albums = try await library(), list = Listing(albums), mine = Array(albums[3].songs.prefix(2)), inAlready = try #require(list.number(mine[0]))
        let picks = try #require(Answer.picks(in: "Here you go:\n{\"songs\":[{\"song\":41,\"reason\":\"slow piano, like the first one.\"},{\"song\":\(inAlready),\"reason\":\"in already\"},{\"song\":99999,\"reason\":\"made up\"},{\"song\":41,\"reason\":\"again\"}]}"))
        #expect(Answer.check(picks, list.songs, .init(name: "Late", songs: mine, albums: albums)) == [Suggestion(song: list.songs[40], reason: "slow piano, like the first one")])
        #expect(Answer.picks(in: "No idea.") == nil)
    }

    @Test func theServersModelSaysWhyThereIsNothing() async throws {
        let albums = Array(try await library().prefix(2))
        for (status, sentence) in [(503, "The model can't be reached right now."), (429, "The server is busy with another playlist. Give it a minute."), (302, "The model couldn't answer."), (404, "The model couldn't answer.")] {
            let s = try HTTPServer { _ in var a = HTTPResponse(status: status); if status == 302 { a.headers["Location"] = "http://127.0.0.1:9/" }; return a }
            let c = Composing(address: try await s.start(), header: "Needle x")
            await #expect(throws: SuggestionError(sentence)) { try await c.suggest(.init(name: "", songs: [], albums: albums)) }
            #expect(await !c.isPossible())
        }
        await #expect(throws: SuggestionError("The server can't be reached.")) { try await Composing(address: URL(string: "http://127.0.0.1:9")!, header: nil).suggest(.init(name: "", songs: [], albums: albums)) }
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
}
