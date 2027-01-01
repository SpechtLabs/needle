import Foundation

/// A play the server knows about, whichever device or app it came from.
public struct ServerPlay: Sendable, Codable, Hashable {
    /// Grows with each play that reaches the server.
    public var id: Int
    public var songID: String, at: Date
    public init(id: Int, songID: String, at: Date) { self.id = id; self.songID = songID; self.at = at }
}

/// What only Navidrome's own interface tells: every play with its time, and all ratings in one list. Subsonic has a number of plays and
/// the last one. This only reads.
extension Client {
    /// Plays that came in after `known`, the oldest first.
    public func plays(after known: Int?) async throws -> [ServerPlay] {
        struct Row: Decodable { var id: Int, mediaFileId: String, submissionTime: Double }
        var found: [Int: ServerPlay] = [:]
        // The next look mostly finds nothing or a few, the first one everything.
        var size = known == nil ? 2000 : 50, start = 0
        while true {
            let rows: [Row] = try await own("scrobble", ["_sort": "id", "_order": "DESC", "_start": "\(start)", "_end": "\(start + size)"])
            for r in rows where r.id > known ?? .min { found[r.id] = ServerPlay(id: r.id, songID: r.mediaFileId, at: Date(timeIntervalSince1970: r.submissionTime)) }
            guard rows.count == size, rows.allSatisfy({ $0.id > known ?? .min }) else { break }
            start += size; size = 2000
        }
        return found.values.sorted { $0.id < $1.id }
    }

    /// The person's ratings of songs and artists, by id. Without a rating there's no entry.
    public func ratings() async throws -> [String: Int] {
        struct Row: Decodable { var id: String, rating: Int? }
        var out: [String: Int] = [:]
        for kind in ["song", "artist"] {
            var start = 0
            while true {
                let rows: [Row] = try await own(kind, ["has_rating": "true", "_sort": "id", "_order": "ASC", "_start": "\(start)", "_end": "\(start + 500)"])
                for r in rows { if let n = r.rating, n > 0 { out[r.id] = n } }
                start += 500
                if rows.count < 500 { break }
            }
        }
        return out
    }

    /// Navidrome's own interface wants the password itself, where Subsonic takes a token made from it. So it's only used where nobody
    /// on the way can read along: over HTTPS, or inside a private network.
    nonisolated var mayUseOwn: Bool {
        guard case .password = credentials else { return false }
        return server.scheme == "https" || Self.isPrivate(server.host() ?? "")
    }

    static func isPrivate(_ host: String) -> Bool {
        let h = host.lowercased().trimmingCharacters(in: ["[", "]"])
        if h.contains(":") { return h == "::1" || ["fc", "fd", "fe8", "fe9", "fea", "feb"].contains { h.hasPrefix($0) } }
        let n = h.split(separator: ".", omittingEmptySubsequences: false).compactMap { Int($0) }
        if n.count == 4 {
            return n[0] == 10 || n[0] == 127 || n[0] == 192 && n[1] == 168 || n[0] == 172 && (16...31).contains(n[1]) || n[0] == 100 && (64...127).contains(n[1]) || n[0] == 169 && n[1] == 254
        }
        return !h.isEmpty && !h.contains(".") || [".local", ".lan", ".internal", ".home.arpa", ".ts.net"].contains { h.hasSuffix($0) }
    }

    /// The name of the account. Behind a proxy that signs people in only Navidrome's own page says it. Nil when the server answers
    /// and doesn't tell; one that can't be reached throws.
    public func accountName() async throws -> String? {
        if case .password(let user, _) = credentials, !user.isEmpty { return user }
        guard case .none = credentials else { return nil }
        do { return Self.accountName(inPage: String(decoding: try await send(URLRequest(url: server.appending(path: "app/", directoryHint: .isDirectory))), as: UTF8.self)) }
        catch let e as ClientError where [.notFound, .notSubsonic, .signedOut, .notAllowed].contains(e) { return nil }
    }

    /// The page carries its settings as JSON inside of a string. There's a token next to the name, and that's left alone.
    static func accountName(inPage page: String) -> String? {
        struct Settings: Decodable { struct Auth: Decodable { var username: String? }; var auth: Auth? }
        guard let m = page.firstMatch(of: /__APP_CONFIG__\s*=\s*("(?:[^"\\]|\\.)*")/),
              let text = try? JSONDecoder().decode(String.self, from: Data(m.1.utf8)),
              let name = try? JSONDecoder().decode(Settings.self, from: Data(text.utf8)).auth?.username, !name.isEmpty else { return nil }
        return name
    }

    private func own<T: Decodable>(_ path: String, _ items: KeyValuePairs<String, String>) async throws -> T {
        guard mayUseOwn, !isOwnClosed else { throw ClientError.notAllowed }
        var parts = URLComponents(url: server.appending(path: "api/\(path)"), resolvingAgainstBaseURL: true)!
        parts.percentEncodedQuery = Self.encode(items.map { URLQueryItem(name: $0.key, value: $0.value) })
        var data: Data?
        // The first try may have a token that's too old by now.
        if let ownToken { do { data = try await ask(parts.url!, ownToken) } catch ClientError.signedOut { self.ownToken = nil } }
        if data == nil { data = try await ask(parts.url!, try await openOwn()) }
        do { return try JSONDecoder().decode(T.self, from: data!) } catch { throw ClientError.notSubsonic }
    }

    private func ask(_ url: URL, _ token: String) async throws -> Data {
        var r = URLRequest(url: url)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "X-ND-Authorization")
        return try await send(r)
    }

    private func openOwn() async throws -> String {
        struct Answer: Decodable { var token: String }
        guard case .password(let user, let password) = credentials else { throw ClientError.notAllowed }
        var r = URLRequest(url: server.appending(path: "auth/login"))
        r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(["username": user, "password": password])
        do {
            let d = try await send(r)
            guard let a = try? JSONDecoder().decode(Answer.self, from: d) else { throw ClientError.notSubsonic }
            ownToken = a.token; return a.token
        } catch let e as ClientError {
            // Another kind of server, or a sign-in page in front of this one. Asking again wouldn't help, and Navidrome counts failed attempts.
            if [.notSubsonic, .signedOut, .notAllowed].contains(e) { isOwnClosed = true }
            throw e
        }
    }
}
