import Foundation

/// What needle's server does with a description, in small and without a model: it takes songs by words and by chance, and
/// says so at about the speed a model would.
final class MockCompose: @unchecked Sendable {
    typealias JSON = [String: Any]
    /// Seconds before the first word, and between two songs.
    let wait: Double, pause: Double
    private let lock = NSLock()
    private var asked: [JSON] = [], code: String?, limit = 0, prepared: [(title: String, reason: String)] = []
    init(wait: Double, pause: Double) { self.wait = wait; self.pause = pause }

    var trouble: String? { get { lock.withLock { code } } set { lock.withLock { code = newValue } } }
    /// The connection breaks after so many lines, once.
    var breaks: Int { get { lock.withLock { limit } } set { lock.withLock { limit = newValue } } }
    var picks: [(title: String, reason: String)] { get { lock.withLock { prepared } } set { lock.withLock { prepared = newValue } } }
    var questions: [JSON] { lock.withLock { asked } }

    func answer(_ q: HTTPRequest) -> HTTPResponse {
        guard let ask = (try? JSONSerialization.jsonObject(with: q.body)) as? JSON, q.headers["x-needle"] != nil else { return HTTPResponse(status: 400) }
        lock.withLock { asked.append(ask) }
        var lines = trouble.map { [("error", ["code": $0])] } ?? [("choosing", [:])] + Self.write(ask, picks)
        if breaks > 0 { lines = Array(lines.prefix(breaks + 1)); breaks = 0 }
        let all = lines, (stream, out) = AsyncStream<Data>.makeStream(), (wait, pause) = (wait, pause)
        let t = Task {
            out.yield(Data(": reading\n\n".utf8))
            try? await Task.sleep(for: .seconds(wait))
            for (name, v) in all {
                if Task.isCancelled { break }
                out.yield(Data("event: \(name)\ndata: ".utf8) + ((try? JSONSerialization.data(withJSONObject: v)) ?? Data()) + Data("\n\n".utf8))
                try? await Task.sleep(for: .seconds(pause))
            }
            out.finish()
        }
        var r = HTTPResponse(type: "text/event-stream"); r.ranges = false; r.stream = stream
        r.onClose = { t.cancel() }
        return r
    }

    private static func write(_ q: JSON, _ picks: [(title: String, reason: String)]) -> [(String, JSON)] {
        let wish = (q["wish"] as? String ?? "").lowercased(), list = q["list"] as? [String] ?? []
        struct Known { var id: String, title: String, artist: String, text: String }
        let all = (q["albums"] as? [JSON] ?? []).flatMap { a in
            (a["songs"] as? [JSON] ?? []).map { s in
                let by = s["artist"] as? String ?? "", title = s["title"] as? String ?? ""
                return Known(id: s["id"] as? String ?? "", title: title, artist: by.isEmpty ? a["artist"] as? String ?? "" : by, text: "\(title) \(a["name"] ?? "") \(a["genre"] ?? "")".lowercased())
            }
        }
        let words = wish.split { !$0.isLetter }.filter { $0.count > 3 }
        var rest = all.enumerated().filter { !list.contains($0.element.id) }.map { i, s in (s, Double(words.count { s.text.contains($0) }) + Double((i * 7919 + wish.count * 31) % 101) / 101) }.sorted { $0.1 > $1.1 }.map(\.0)
        // Nobody twice in a row.
        func take(_ n: Int) -> [Known] { var out: [Known] = []; while out.count < n, !rest.isEmpty { out.append(rest.remove(at: rest.firstIndex { $0.artist != out.last?.artist } ?? 0)) }; return out }
        if q["mode"] as? String == "suggest" {
            let known = picks.compactMap { p in all.first { $0.title == p.title }.map { ("add", ["id": $0.id, "why": p.reason] as JSON) } }
            if !known.isEmpty { return known + [("done", [:])] }
            return take(q["count"] as? Int ?? 10).map { ("add", ["id": $0.id, "why": "the same quiet room"]) } + [("done", [:])]
        }
        let hours = wish.contains("3 hours") ? [("length", ["minutes": 180])] as [(String, JSON)] : []
        // Goes on with one that broke off.
        if wish.hasPrefix("this broke off") { return take(max(4, 18 - list.count)).map { ("add", ["id": $0.id]) } + [("done", [:])] }
        if wish.contains("nothing at all") { return [("done", [:])] }
        if list.isEmpty {
            return [("understood", ["text": "Warm, unhurried songs with real instruments, and nothing that shouts."]), ("name", ["text": "Slow Afternoon"])] + hours
                + (wish.contains("harp") ? [("lacks", ["text": "There's hardly any harp in your library, so a few neighbours fill in."])] : []) + take(18).map { ("add", ["id": $0.id]) } + (hours.isEmpty ? [] : [("more", [:])] + take(24).suffix(6).map { ("add", ["id": $0.id]) }) + [("done", [:])]
        }
        if wish.contains("mix it up") { return [("understood", ["text": "Turns the order around."]), ("clear", [:])] + list.reversed().map { ("add", ["id": $0]) } + [("done", [:])] }
        let named = rest.filter { wish.contains($0.title.lowercased()) }.prefix(3)
        if !named.isEmpty { return [("understood", ["text": "Adds what you named where it fits."])] + named.map { ("add", ["id": $0.id, "after": list[min(list.count - 1, 2)]]) } + [("done", [:])] }
        let out = list.enumerated().filter { $0.offset % 5 == 2 }.prefix(4).map(\.element)
        return [("understood", ["text": "Swaps the loud ones for quieter songs."])] + zip(out, take(out.count)).flatMap { old, new in [("add", ["id": new.id, "after": old]), ("remove", ["id": old])] as [(String, JSON)] } + [("done", [:])]
    }
}

extension MockNavidrome {
    /// A server that can ask a model. Without it, it knows nothing about descriptions.
    public func setModel(_ on: Bool, wait: Double = 0, pause: Double = 0) { state.with { $0.compose = on ? MockCompose(wait: wait, pause: pause) : nil } }
    /// What goes wrong: "budget", "away" and the like.
    public func setModelTrouble(_ code: String?) { state.with { $0.compose }?.trouble = code }
    /// Breaks the connection after so many lines, once.
    public func breakModel(after n: Int) { state.with { $0.compose }?.breaks = n }
    /// What it suggests, by title, instead of songs by chance.
    public func setPicks(_ p: [(title: String, reason: String)]) { state.with { $0.compose }?.picks = p }
    /// What was asked so far, as it came over the line.
    public var questions: [Data] { (state.with { $0.compose }?.questions ?? []).compactMap { try? JSONSerialization.data(withJSONObject: $0) } }

    func compose(_ q: HTTPRequest) -> HTTPResponse? {
        guard let c = state.with({ $0.compose }) else { return nil }
        if q.path.hasSuffix("/session") { return HTTPResponse(type: "application/json", body: Data(#"{"user":"","compose":true}"#.utf8)) }
        return q.path.hasSuffix("/compose") && q.method == "POST" ? c.answer(q) : nil
    }
}
