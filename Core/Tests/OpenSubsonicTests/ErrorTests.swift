import Foundation
import Testing
@testable import MockServer
@testable import OpenSubsonic

private func answer(_ json: String) -> HTTPResponse {
    var r = HTTPResponse(type: "application/json", body: Data(json.utf8))
    r.ranges = false
    return r
}

private func failed(_ code: Int) -> HTTPResponse {
    answer(#"{"subsonic-response":{"status":"failed","version":"1.16.1","error":{"code":\#(code),"message":"m"}}}"#)
}

@Suite struct ErrorTests {
    @Test(arguments: [(40, ClientError.signedOut), (41, .signedOut), (42, .signedOut), (43, .signedOut), (44, .signedOut),
                      (50, .notAllowed), (70, .notFound), (0, .server(code: 0, message: "m")), (10, .server(code: 10, message: "m"))])
    func codes(_ code: Int, _ expected: ClientError) async throws {
        let (mock, client) = try await setUp()
        mock.setResponse(failed(code), for: "getAlbum")
        #expect(await failure { try await client.album(id: "a") } == expected)
    }

    @Test(arguments: [(404, ClientError.notSubsonic), (401, .signedOut), (403, .notAllowed), (502, .server(code: 502, message: "HTTP error"))])
    func statuses(_ status: Int, _ expected: ClientError) async throws {
        let (mock, client) = try await setUp()
        mock.setResponse(HTTPResponse(status: status, type: "text/html", body: Data("<html></html>".utf8)), for: "ping")
        #expect(await failure { try await client.ping() } == expected)
    }

    @Test(arguments: ["<!DOCTYPE html><html><body>Sign in</body></html>", "{}", #"{"status":"ok"}"#, ""])
    func somethingElseAnswers(_ body: String) async throws {
        let (mock, client) = try await setUp()
        mock.setResponse(HTTPResponse(type: "text/html", body: Data(body.utf8)), for: "ping")
        #expect(await failure { try await client.ping() } == .notSubsonic)
    }

    @Test func notFoundFromTheMock() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        #expect(await failure { try await client.song(id: "nope") } == .notFound)
        #expect(await failure { try await client.playlist(id: "nope") } == .notFound)
    }

    @Test func nothingListening() async throws {
        let client = Client(server: URL(string: "http://127.0.0.1:1")!, session: session())
        #expect(await failure { try await client.ping() } == .unreachable)
    }

    @Test func slowAndStopped() async throws {
        let (mock, client) = try await setUp(timeout: 0.4)
        mock.setDelay(.seconds(2))
        #expect(await failure { try await client.ping() } == .timedOut)
        // With all the time in the world, or a slow machine times out before it's stopped.
        let (slow, patient) = try await setUp(timeout: 60)
        slow.setDelay(.seconds(30))
        let work = Task { await failure { try await patient.ping() } }
        try await Task.sleep(for: .milliseconds(100))
        work.cancel()
        #expect(await work.value == .cancelled)
    }

    @Test func slowButSteadyStillArrives() async throws {
        let (mock, client) = try await setUp()
        mock.setBytesPerSecond(40_000)
        #expect(try await client.albumList(.newest, size: 10).count == 10)
    }

    @Test func brokenOff() async throws {
        let (mock, client) = try await setUp()
        mock.setCutAfter(200)
        #expect(await failure { try await client.albumList(.newest) } == .unreachable)
        mock.setCutAfter(nil)
        #expect(try await client.albumList(.newest).count == 32)
    }

    @Test func oneBadItemIsSkipped() async throws {
        let (mock, client) = try await setUp()
        mock.setResponse(answer("""
        {"subsonic-response":{"status":"ok","albumList2":{"album":[
          {"id":"1","name":"Good","songCount":"many","explicitStatus":"sometimes","releaseTypes":["Mixtape",7],"year":0},
          {"name":"No id"}, 5, null,
          {"id":2,"created":"not a date","originalReleaseDate":{},"artists":[{"id":"x"},{"id":"y","name":"Y"}]}
        ]}}}
        """), for: "getAlbumList2")
        let albums = try await client.albumList(.newest)
        #expect(albums.map(\.id) == ["1", "2"])
        #expect(albums[0].songCount == 0 && albums[0].explicitStatus == nil && albums[0].year == nil && albums[0].releaseTypes == ["Mixtape"])
        #expect(albums[1].name == "" && albums[1].created == nil && albums[1].originalReleaseDate == nil && albums[1].artists.map(\.name) == ["Y"])
        // Five entries in a page of five means there may be more, however many could be read.
        mock.clearRequests()
        var seen = 0
        for try await _ in client.allAlbums(pageSize: 5) {
            seen += 1
            if seen == 4 { break }
        }
        #expect(mock.requests.map { $0.value("offset") } == ["0", "5"])
    }

    @Test func emptyAnswers() async throws {
        let (mock, client) = try await setUp()
        mock.setResponse(answer(#"{"subsonic-response":{"status":"ok","playlists":{},"searchResult3":{}}}"#), for: "getPlaylists")
        #expect(try await client.playlists().isEmpty)
        mock.setResponse(answer(#"{"subsonic-response":{"status":"ok"}}"#), for: "search3")
        #expect(try await client.search("x") == SearchResult())
        mock.setResponse(answer(#"{"subsonic-response":{"status":"ok"}}"#), for: "getAlbum")
        #expect(await failure { try await client.album(id: "a") } == .notSubsonic)
    }

    @Test func everyErrorHasASentence() {
        for error in [ClientError.unreachable, .timedOut, .notSubsonic, .signedOut, .notAllowed, .notFound,
                      .server(code: 0, message: "x"), .readOnly, .cancelled] {
            #expect(error.sentence.hasSuffix(".") && error.localizedDescription == error.sentence)
        }
    }

    @Test func modelsSurviveEncoding() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        func check<T: Codable & Equatable>(_ value: T) throws {
            #expect(try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value)) == value)
        }
        let search = try await client.search("", artistCount: 500, albumCount: 500, songCount: 500)
        try check(search)
        try check(try await client.album(id: search.albums[0].id))
        try check(try await client.artists())
        try check(try await client.playlists())
        try check(try await client.genres())
        try check(try await client.scanStatus())
        try check(try await client.lyrics(songID: client.song(on: "Low Sun Motel", track: 4).id))
    }
}
