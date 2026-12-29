import Foundation
import Testing
@testable import MockServer
@testable import OpenSubsonic

@Suite struct SignInTests {
    @Test func passwordIsSentAsASaltedToken() async throws {
        let (mock, client) = try await setUp()
        try await client.ping()
        try await client.ping()
        let sent = mock.requests
        #expect(sent.allSatisfy { $0.value("p") == nil && $0.value("u") == "demo" })
        #expect(sent[0].value("s") != sent[1].value("s"))
        #expect(sent[0].value("t") == MD5.hex(password + sent[0].value("s")!))
        #expect(!sent.flatMap(\.items).contains { $0.value?.contains(password) == true })
    }

    @Test func apiKey() async throws {
        let (mock, client) = try await setUp(.apiKey("k3y-+&"))
        try await client.ping()
        let sent = try #require(mock.requests.last)
        #expect(sent.value("apiKey") == "k3y-+&" && sent.value("u") == nil && sent.value("t") == nil)
    }

    @Test func recognisedByAProxy() async throws {
        let (mock, client) = try await setUp(.proxy)
        try await client.ping()
        let sent = try #require(mock.requests.last)
        #expect(["u", "t", "s", "p", "apiKey"].allSatisfy { sent.value($0) == nil })
    }

    @Test(arguments: [Credentials.password(user: "demo", password: "wrong"), .password(user: "nobody", password: password),
                      .apiKey("wrong"), .none])
    func refused(_ credentials: Credentials) async throws {
        let (mock, client) = try await setUp(credentials: credentials)
        _ = mock
        let error = await failure { try await client.ping() }
        // With no credentials at all the server asks for the missing name instead.
        if credentials == .none { #expect(error == .server(code: 10, message: "missing parameter: 'u'")) } else { #expect(error == .signedOut) }
    }

    @Test func wrongKeyAndRejectedSignIn() async throws {
        let (mock, client) = try await setUp(.apiKey("right"), credentials: .apiKey("left"))
        #expect(await failure { try await client.ping() } == .signedOut)
        let (other, signedIn) = try await setUp()
        _ = mock
        other.setSignInRejected(true)
        #expect(await failure { try await signedIn.albumList(.newest) } == .signedOut)
        other.setSignInRejected(false)
        try await signedIn.ping()
    }

    @Test func secretsStayOutOfDescriptions() async throws {
        let secret = "very-secret-value"
        for credentials in [Credentials.password(user: "demo", password: secret), .apiKey(secret)] {
            let client = Client(server: URL(string: "https://user:\(secret)@music.invalid/x?apiKey=\(secret)")!, credentials: credentials)
            var dumped = ""
            dump(credentials, to: &dumped)
            dump(client, to: &dumped)
            #expect(!"\(dumped) \(credentials) \(String(reflecting: credentials))".contains(secret))
            #expect(client.server.absoluteString == "https://music.invalid/x")
        }
    }

    @Test func secretsStayOutOfErrors() async throws {
        let (mock, client) = try await setUp(.apiKey("sekrit"))
        mock.setResponse(HTTPResponse(type: "application/json", body: Data(
            #"{"subsonic-response":{"status":"failed","error":{"code":0,"message":"bad key sekrit"}}}"#.utf8)), for: "ping")
        #expect(await failure { try await client.ping() } == .server(code: 0, message: "bad key …"))
        mock.setResponse(nil, for: "ping")
        mock.setReachable(false)
        let error = await failure { try await client.ping() }
        #expect(error == .unreachable)
        let text = "\(String(describing: error)) \(error?.localizedDescription ?? "")"
        #expect(!text.contains("sekrit"))
    }
}
