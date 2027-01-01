import Foundation

/// What the web player's server does for devices, in small: they find each other and pass words on. It also has room for
/// a device that only exists here and does as it's told.
final class MockLive: @unchecked Sendable {
    typealias JSON = [String: Any]
    private struct One { var name: String, kind: String; var now: Any = NSNull(); var state: JSON? = nil; var stated = Date.now, follows = "", isWanted = false; var out: AsyncStream<Data>.Continuation? = nil; var toy: Toy? = nil }
    private let lock = NSRecursiveLock()
    private var all: [String: One] = [:]
    private(set) var wishes: [String] = []

    private static func event(_ name: String, _ v: Any) -> Data {
        Data("event: \(name)\ndata: ".utf8) + ((try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed, .sortedKeys])) ?? Data()) + Data("\n\n".utf8)
    }

    func answer(_ q: HTTPRequest) -> HTTPResponse {
        lock.lock(); defer { lock.unlock() }
        guard let id = q.query["device"], !id.isEmpty else { return HTTPResponse(status: 400) }
        if q.method == "GET" {
            let (stream, out) = AsyncStream<Data>.makeStream()
            all[id]?.out?.finish()
            all[id] = One(name: q.query["name"] ?? "", kind: q.query["kind"] ?? "", out: out)
            tell()
            var r = HTTPResponse(type: "text/event-stream"); r.ranges = false; r.stream = stream
            r.onClose = { [weak self] in self?.leave(id) }
            return r
        }
        guard all[id] != nil else { return HTTPResponse(status: 409) }
        guard q.headers["x-needle"] != nil, let say = (try? JSONSerialization.jsonObject(with: q.body)) as? JSON else { return HTTPResponse(status: 400) }
        if let wish = say["do"] as? JSON {
            guard let to = say["to"] as? String, let there = all[to] else { return HTTPResponse(status: 404) }
            wishes.append(wish["do"] as? String ?? "")
            there.out?.yield(Self.event("do", ["from": id, "do": wish]))
            if var t = there.toy { t.carryOut(wish, from: id); all[to]?.toy = t; refresh(to) }
        }
        if let now = say["now"] { all[id]?.now = now }
        if let s = say["state"] as? JSON { all[id]?.state = s; all[id]?.stated = .now; for (_, o) in all where o.follows == id { show(id, to: o) } }
        if let f = say["follow"] as? String { all[id]?.follows = f; if let me = all[id] { show(f, to: me) } }
        tell()
        return HTTPResponse(status: 204)
    }

    private func leave(_ id: String) { lock.lock(); defer { lock.unlock() }; all[id] = nil; tell() }
    private func show(_ id: String, to o: One) {
        guard let d = all[id], let s = d.toy?.state ?? d.state else { return }
        o.out?.yield(Self.event("state", ["from": id, "age": d.toy == nil ? Int(Date.now.timeIntervalSince(d.stated) * 1000) : 0, "state": s]))
    }
    private func tell() {
        let list = all.sorted { $0.value.name + $0.key < $1.value.name + $1.key }.map { ["id": $0.key, "name": $0.value.name, "kind": $0.value.kind, "now": $0.value.now] as JSON }
        for (id, o) in all {
            o.out?.yield(Self.event("devices", list))
            let wanted = all.values.contains { $0.follows == id }
            if wanted != o.isWanted { all[id]?.isWanted = wanted; o.out?.yield(Self.event("wanted", wanted)) }
        }
    }

    // MARK: A device that isn't there

    func add(_ id: String, name: String, kind: String, toy: Toy) { lock.lock(); defer { lock.unlock() }; all[id] = One(name: name, kind: kind, toy: toy); refresh(id) }
    func remove(_ id: String) { leave(id) }
    private func refresh(_ id: String) {
        guard let t = all[id]?.toy else { return }
        all[id]?.now = t.brief
        for (_, o) in all where o.follows == id { show(id, to: o) }
        tell()
    }

    struct Toy {
        /// Title and artist of a song, by its id.
        var names: [String: (title: String, artist: String)]
        var queue: JSON, isPlaying = true, position = 0.0, since = Date.now, mode = "off", done: [String: Int] = [:]
        private func list(_ k: String) -> [[Any]] { queue[k] as? [[Any]] ?? [] }
        private var place: Double { isPlaying ? position + Date.now.timeIntervalSince(since) : position }
        private mutating func run(_ p: Double) { position = p; since = .now }
        var state: JSON { ["v": 1, "phase": list("current").isEmpty ? "stopped" : isPlaying ? "playing" : "paused", "position": place, "repeat": mode, "done": done, "queue": queue] }
        var brief: Any {
            guard let id = list("current").first?[1] as? String, let n = names[id] else { return NSNull() }
            return ["song": id, "title": n.title, "artist": n.artist, "playing": isPlaying] as JSON
        }
        mutating func carryOut(_ w: JSON, from: String) {
            let p = place
            switch w["do"] as? String {
            case "play": queue = w["queue"] as? JSON ?? queue; isPlaying = w["playing"] as? Bool ?? true; run(w["position"] as? Double ?? 0)
            case "arrange": if let q = w["queue"] as? JSON { for k in ["source", "shuffled", "added", "rest"] { queue[k] = q[k] } }
            case "resume": run(p); isPlaying = true
            case "pause": run(p); isPlaying = false
            case "next": for k in ["added", "rest"] { var l = list(k); if !l.isEmpty { queue["played"] = list("played") + list("current"); queue["current"] = [l.removeFirst()]; queue[k] = l; break } }; run(0)
            case "previous": if p <= 3, let b = list("played").last { queue["rest"] = list("current") + list("rest"); queue["current"] = [b]; queue["played"] = Array(list("played").dropLast()) }; run(0)
            case "seek": run(w["position"] as? Double ?? 0)
            case "repeat": mode = w["repeat"] as? String ?? "off"
            default: break
            }
            done[from] = w["n"] as? Int
        }
    }
}

extension MockNavidrome {
    /// Without it the server is one that knows nothing about other devices.
    public func setLive(_ on: Bool) { state.with { $0.live = on ? $0.live ?? MockLive() : nil } }
    /// What the devices asked each other for so far.
    public var wishes: [String] { state.with { $0.live?.wishes ?? [] } }
    /// A device that isn't there but plays these songs and does as it's told.
    public func addDevice(_ id: String = "toy-device", name: String, kind: String = "tv", source: (kind: String, id: String, title: String)? = nil, songs: [(id: String, title: String, artist: String)], at seconds: Double = 0) {
        setLive(true)
        func item(_ n: Int) -> [Any] { [UUID().uuidString.lowercased(), songs[n].id, 0, n] }
        let q: [String: Any] = ["source": source.map { ["kind": $0.kind, "id": $0.id, "title": $0.title] } as Any? ?? NSNull(), "shuffled": false, "played": [[Any]](), "current": songs.isEmpty ? [[Any]]() : [item(0)], "added": [[Any]](), "rest": songs.indices.dropFirst().map(item)]
        // Songs that are put on later have names as well.
        var names: [String: (title: String, artist: String)] = [:]
        for s in library.songs { names[s.id] = (s.title, s.artists.first ?? "") }
        for s in songs { names[s.id] = (s.title, s.artist) }
        state.with { $0.live }?.add(id, name: name, kind: kind, toy: .init(names: names, queue: q, position: seconds))
    }
    public func removeDevice(_ id: String = "toy-device") { state.with { $0.live }?.remove(id) }

    func live(_ q: HTTPRequest) -> HTTPResponse? {
        guard q.path.hasSuffix("/live"), let l = state.with({ $0.live }) else { return nil }
        if case .password = signIn {
            var t = (q.headers["authorization"] ?? "").replacingOccurrences(of: "Needle ", with: "").replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while t.count % 4 != 0 { t += "=" }
            let who = Data(base64Encoded: t).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
            let r = Request(method: "GET", path: "", endpoint: "ping", items: [.init(name: "v", value: "1"), .init(name: "c", value: "live")] + who.map { .init(name: $0.key, value: $0.value) }, headers: [:])
            if refusal(of: r, rejected: false) != nil { return HTTPResponse(status: 401) }
        }
        return l.answer(q)
    }
}
