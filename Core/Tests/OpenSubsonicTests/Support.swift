import Foundation
import Testing
@testable import MockServer
@testable import OpenSubsonic

let password = "s3cret+pass &=?"

/// A mock with short songs, listening, and a client signed in to it.
func setUp(_ signIn: MockNavidrome.SignIn = .password(user: "demo", password: password), credentials: Credentials? = nil,
           access: Client.Access = .readOnly, path: String = "", timeout: TimeInterval = 10) async throws -> (MockNavidrome, Client) {
    let mock = MockNavidrome(catalogue: .shortSongs, signIn: signIn)
    var url = try await mock.start()
    if !path.isEmpty { url.append(path: path) }
    let matching: Credentials = switch signIn {
    case .proxy: .none
    case .password(let user, let password): .password(user: user, password: password)
    case .apiKey(let key): .apiKey(key)
    }
    return (mock, Client(server: url, credentials: credentials ?? matching, access: access, session: session(timeout: timeout)))
}

func session(timeout: TimeInterval = 10) -> URLSession {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = timeout
    return URLSession(configuration: c)
}

func load(_ url: URL, range: String? = nil) async throws -> (Data, HTTPURLResponse) {
    var request = URLRequest(url: url)
    if let range { request.setValue(range, forHTTPHeaderField: "Range") }
    let (data, response) = try await session(timeout: 30).data(for: request)
    return (data, response as! HTTPURLResponse)
}

func failure(of work: () async throws -> some Sendable) async -> ClientError? {
    do {
        _ = try await work()
        return nil
    } catch {
        return error as? ClientError
    }
}

extension Client {
    /// The first song of the album with this name.
    func song(on album: String, track: Int = 1) async throws -> Song {
        let found = try #require(try await search(album, albumCount: 50).albums.first { $0.name == album })
        return try await self.album(id: found.id).songs[track - 1]
    }
}
