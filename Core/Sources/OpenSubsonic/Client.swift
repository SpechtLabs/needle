import Foundation

/// Talks to an OpenSubsonic server such as Navidrome.
public actor Client {
    public enum Access: Sendable, Hashable {
        case readOnly
        /// May do what somebody does in the app: playlists, stars for songs, ratings, and counting what was heard. Nothing else.
        case personal
        case readWrite
    }

    public static let name = "needle"
    public static let apiVersion = "1.16.1"

    /// Longer addresses than this go as a form in the body when the server takes one.
    static let longestAddress = 2_000

    public nonisolated let server: URL
    public nonisolated let access: Access
    nonisolated let credentials: Credentials
    private let session: URLSession
    private var knownExtensions: [ServerExtension]?
    /// For Navidrome's own interface.
    var ownToken: String?, isOwnClosed = false

    /// Writing calls throw `ClientError.readOnly` unless `access` allows them.
    public init(server: URL, credentials: Credentials = .none, access: Access = .readOnly, session: URLSession? = nil) {
        // A name and password written into the address would otherwise travel on into every URL.
        var parts = URLComponents(url: server, resolvingAgainstBaseURL: true)
        parts?.user = nil
        parts?.password = nil
        parts?.query = nil
        parts?.fragment = nil
        self.server = parts?.url ?? server
        self.credentials = credentials
        self.access = access
        self.session = session ?? Self.defaultSession
    }

    /// Keeps nothing on disk, because addresses carry the sign-in.
    private static let defaultSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    // MARK: Addresses

    nonisolated func url(_ endpoint: String, _ items: [URLQueryItem]) -> URL {
        var parts = URLComponents(url: server.appending(path: "rest/\(endpoint)"), resolvingAgainstBaseURL: true)!
        parts.percentEncodedQuery = Self.encode(baseItems + items)
        return parts.url!
    }

    private nonisolated var baseItems: [URLQueryItem] {
        credentials.queryItems + [
            URLQueryItem(name: "v", value: Self.apiVersion),
            URLQueryItem(name: "c", value: Self.name),
            URLQueryItem(name: "f", value: "json"),
        ]
    }

    /// `URLComponents` leaves `+` and a few others alone, and the server would read `+` as a space.
    static func encode(_ items: [URLQueryItem]) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return items.map { item in
            "\(item.name.addingPercentEncoding(withAllowedCharacters: plain) ?? "")=\((item.value ?? "").addingPercentEncoding(withAllowedCharacters: plain) ?? "")"
        }.joined(separator: "&")
    }

    // MARK: Requests

    /// Calls an endpoint and returns what stands under `key` in the answer, or nil if the answer has no such key.
    func fetch<T: Decodable & Sendable>(_ endpoint: String, _ items: [URLQueryItem] = [], key: String, as type: T.Type = T.self) async throws -> T? {
        let data = try await send(try await request(endpoint, items))
        return try decode(data, as: Envelope<Payload<T>>.self, key: key).body.payload?.value
    }

    /// The same for an answer that must be there.
    func require<T: Decodable & Sendable>(_ endpoint: String, _ items: [URLQueryItem] = [], key: String, as type: T.Type = T.self) async throws -> T {
        guard let value = try await fetch(endpoint, items, key: key, as: type) else { throw ClientError.notSubsonic }
        return value
    }

    /// Calls an endpoint whose answer says nothing beyond having worked.
    func perform(_ endpoint: String, _ items: [URLQueryItem]) async throws {
        _ = try await fetch(endpoint, items, key: "", as: Skipped.self)
    }

    private func request(_ endpoint: String, _ items: [URLQueryItem]) async throws -> URLRequest {
        let address = url(endpoint, items)
        guard address.absoluteString.utf8.count > Self.longestAddress, try await takesForms() else { return URLRequest(url: address) }
        var request = URLRequest(url: server.appending(path: "rest/\(endpoint)"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.encode(baseItems + items).utf8)
        return request
    }

    private func takesForms() async throws -> Bool {
        if knownExtensions == nil { _ = try await extensions() }
        return knownExtensions?.contains { $0.name == "formPost" } ?? false
    }

    func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data: Data, response: URLResponse
        do {
            try Task.checkCancellation()
            (data, response) = try await session.data(for: request)
        } catch {
            // The system's error carries the whole address, sign-in included, so it stops here.
            throw Self.map(error)
        }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return data
        case 401, 407: throw ClientError.signedOut
        case 403: throw ClientError.notAllowed
        case 429, 500...: throw ClientError.server(code: (response as! HTTPURLResponse).statusCode, message: "HTTP error")
        default: throw ClientError.notSubsonic
        }
    }

    private static func map(_ error: any Error) -> ClientError {
        if error is CancellationError { return .cancelled }
        switch (error as? URLError)?.code {
        case .cancelled: return .cancelled
        case .timedOut: return .timedOut
        default: return .unreachable
        }
    }

    func decode<P: Decodable>(_ data: Data, as type: Envelope<P>.Type, key: String) throws -> Envelope<P> {
        let decoder = JSONDecoder()
        decoder.userInfo[.payloadKey] = key
        let envelope: Envelope<P>
        do { envelope = try decoder.decode(type, from: data) } catch { throw ClientError.notSubsonic }
        if let failure = envelope.body.failure { throw map(failure) }
        return envelope
    }

    private func map(_ failure: Failure) -> ClientError {
        switch failure.code {
        case 40...44: return .signedOut
        case 50: return .notAllowed
        case 70: return .notFound
        default:
            let message = credentials.secrets.filter { !$0.isEmpty }.reduce(failure.message) { $0.replacingOccurrences(of: $1, with: "…") }
            return .server(code: failure.code, message: message)
        }
    }

    func remember(_ extensions: [ServerExtension]) { knownExtensions = extensions }

    /// Throws before anything is sent when the client may only read.
    func requireWrite(personal: Bool = false) throws {
        guard access == .readWrite || personal && access == .personal else { throw ClientError.readOnly }
    }
}
