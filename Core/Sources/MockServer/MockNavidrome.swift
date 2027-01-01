import Foundation

/// A Navidrome with invented music, on this machine only. Used by tests and by the app's demo mode.
public final class MockNavidrome: Sendable {
    public enum SignIn: Sendable {
        /// Something in front of the server has already recognised the person.
        case proxy
        case password(user: String, password: String)
        case apiKey(String)
    }

    public struct Request: Sendable {
        public let method: String
        public let path: String
        /// The last part of the path, such as `getAlbum`.
        public let endpoint: String
        public let items: [URLQueryItem]
        public let headers: [String: String]

        public func values(_ name: String) -> [String] { items.filter { $0.name == name }.compactMap(\.value) }
        public func value(_ name: String) -> String? { values(name).first }
    }

    struct State {
        var requests: [Request] = []
        var server: HTTPServer?
        var bytesPerSecond: Int?
        var delay: Duration = .zero
        var cutAfter: Int?
        var ranges = true
        var rejected = false
        var transcoding = true
        var formPost = true
        var own = true
        var overrides: [String: HTTPResponse] = [:]
        var writes = MockWrites()
        var live: MockLive?
        var compose: MockCompose?
        var shares: MockShares?
    }

    let library: MockLibrary
    let signIn: SignIn
    let audio = AudioStore()
    let state: Mutexed<State>

    public init(catalogue: MockCatalogue = .invented, signIn: SignIn = .password(user: "demo", password: "demo")) {
        let library = MockLibrary(catalogue)
        self.library = library
        self.signIn = signIn
        var initial = State()
        initial.writes = MockWrites(catalogue: catalogue, library: library)
        state = Mutexed(initial)
    }

    deinit { state.with { $0.server }?.stop() }

    /// Starts listening and returns the server's address.
    public func start() async throws -> URL {
        let server = try HTTPServer { [weak self] request in
            await self?.answer(request) ?? HTTPResponse(status: 503)
        }
        let url = try await server.start()
        state.with { $0.server = server }
        return url
    }

    public func stop() { state.with { $0.server }?.stop() }

    // MARK: Knobs

    /// False refuses new connections and breaks the open ones.
    public func setReachable(_ yes: Bool) { state.with { $0.server }?.setReachable(yes) }
    /// Nil sends as fast as the reader takes it.
    public func setBytesPerSecond(_ rate: Int?) { state.with { $0.bytesPerSecond = rate } }
    /// Waits this long before answering.
    public func setDelay(_ delay: Duration) { state.with { $0.delay = delay } }
    /// Breaks every connection after this many bytes of an answer's body.
    public func setCutAfter(_ bytes: Int?) { state.with { $0.cutAfter = bytes } }
    public func setRanges(_ on: Bool) { state.with { $0.ranges = on } }
    public func setSignInRejected(_ on: Bool) { state.with { $0.rejected = on } }
    /// Off means every stream is the original and the transcoding extensions aren't offered.
    public func setTranscoding(_ on: Bool) { state.with { $0.transcoding = on } }
    /// Off leaves `formPost` out of the extensions.
    public func setFormPost(_ on: Bool) { state.with { $0.formPost = on } }
    /// Off is a server that isn't Navidrome: only Subsonic.
    public func setOwnInterface(_ on: Bool) { state.with { $0.own = on } }
    /// Answers an endpoint with exactly this, for instance a web page or a broken list. Nil goes back to normal.
    public func setResponse(_ response: HTTPResponse?, for endpoint: String) { state.with { $0.overrides[endpoint] = response } }

    // MARK: What happened

    public var requests: [Request] { state.with { $0.requests } }
    public func clearRequests() { state.with { $0.requests = [] } }
    /// Song, album and artist ids.
    public var stars: Set<String> { Set(state.with { $0.writes.stars.keys }) }
    public var ratings: [String: Int] { state.with { $0.writes.ratings } }
    public var scrobbles: [Scrobble] { state.with { $0.writes.scrobbles } }
    public var playbackReports: [PlaybackReport] { state.with { $0.writes.reports } }
    public var playlists: [Playlist] { state.with { $0.writes.playlists } }
    /// Whose playlist it is. Everybody's are listed, as Navidrome does for an admin.
    public func setOwner(_ owner: String, ofPlaylist name: String) { state.with { s in for i in s.writes.playlists.indices where s.writes.playlists[i].name == name { s.writes.playlists[i].owner = owner } } }
    public var playQueue: PlayQueue? { state.with { $0.writes.queue } }

    // MARK: Routing

    private func answer(_ q: HTTPRequest) async -> HTTPResponse {
        if let r = live(q) ?? compose(q) ?? shares(q) { return r }
        var endpoint = q.path.split(separator: "/").last.map(String.init) ?? ""
        if endpoint.hasSuffix(".view") { endpoint.removeLast(5) }
        let request = Request(method: q.method, path: q.path, endpoint: endpoint, items: q.items, headers: q.headers)
        let knobs = state.with { s -> State in
            s.requests.append(request)
            return s
        }
        var response: HTTPResponse
        if let override = knobs.overrides[endpoint] {
            response = override
        } else if q.path.contains("/api/") || q.path.hasSuffix("/auth/login") {
            response = own(request, body: q.body, knobs: knobs)
        } else if q.path.hasSuffix("/app/"), case .proxy = signIn {
            // Navidrome's page tells its own script who the proxy signed in.
            let settings = String(decoding: try! JSONSerialization.data(withJSONObject: ["version": "mock", "auth": ["username": "demo", "name": "Demo \"D\"", "isAdmin": true]]), as: UTF8.self)
            response = HTTPResponse(status: 200, type: "text/html", body: Data("<script>window.__APP_CONFIG__ = \(String(decoding: try! JSONEncoder().encode(settings), as: UTF8.self))</script>".utf8))
            response.ranges = false
        } else if !q.path.contains("/rest/") {
            response = HTTPResponse(status: 404, type: "text/plain", body: Data("404 page not found\n".utf8))
            response.ranges = false
        } else {
            response = await route(request, body: q.body, knobs: knobs)
        }
        if response.delay == .zero { response.delay = knobs.delay }
        response.bytesPerSecond = response.bytesPerSecond ?? knobs.bytesPerSecond
        response.cutAfter = response.cutAfter ?? knobs.cutAfter
        return response
    }

    private func route(_ r: Request, body: Data, knobs: State) async -> HTTPResponse {
        // Navidrome answers this one without a sign-in.
        if r.endpoint == "getOpenSubsonicExtensions" { return extensions(knobs) }
        if let refusal = refusal(of: r, rejected: knobs.rejected) { return Self.failure(refusal.0, refusal.1, r) }
        switch r.endpoint {
        case "stream", "download": return await media(r, knobs: knobs)
        case "getTranscodeStream": return await transcodeStream(r, knobs: knobs)
        case "getCoverArt": return coverArt(r)
        case "getTranscodeDecision": return transcodeDecision(r, body: body, knobs: knobs)
        default: break
        }
        do {
            return Self.success(try state.with { try reply(to: r, writes: &$0.writes) })
        } catch let e as MockError {
            return Self.failure(e.code, e.message, r)
        } catch {
            return Self.failure(0, "Internal Server Error", r)
        }
    }

    func refusal(of r: Request, rejected: Bool) -> (Int, String)? {
        for name in ["v", "c"] where r.value(name) == nil { return (10, "missing parameter: '\(name)'") }
        let wrong = (40, "Wrong username or password")
        if let key = r.value("apiKey") {
            if ["u", "p", "t", "s"].contains(where: { r.value($0) != nil }) { return (43, "Multiple conflicting authentication mechanisms provided") }
            if case .apiKey(let right) = signIn, key == right, !rejected { return nil }
            return (44, "Invalid API key")
        }
        if case .proxy = signIn { return rejected ? wrong : nil }
        guard let user = r.value("u") else { return (10, "missing parameter: 'u'") }
        guard case .password(let name, let password) = signIn, user == name, !rejected else { return wrong }
        if let plain = r.value("p") { return plain == password ? nil : wrong }
        return r.value("t") == MD5.hex(password + (r.value("s") ?? "")) ? nil : wrong
    }
}

struct MockError: Error {
    var code: Int
    var message: String
    static let notFound = MockError(code: 70, message: "data not found")
    static func missing(_ name: String) -> MockError { MockError(code: 10, message: "missing parameter: '\(name)'") }
}
