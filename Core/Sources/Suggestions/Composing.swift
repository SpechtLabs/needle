import Foundation
import OpenSubsonic
import Synchronization

/// What needle's own server says while a model writes a playlist.
public enum ComposeEvent: Sendable, Equatable {
    /// `choosing` once the model has read the library, and `length` is what somebody asked for.
    /// `more` says that the server looks for further songs to reach that.
    case choosing, more, understood(String), name(String), lacks(String), length(minutes: Int?, songs: Int?)
    /// `after` is the song it comes behind, "" the top of the list, and nil its end.
    case add(String, after: String?, why: String), remove(String), clear, done, trouble(Trouble)

    /// Why there's no playlist. The first ones are the server's words, and `cut` is an app that was closed in the middle.
    public enum Trouble: String, Codable, Sendable { case away, budget, busy, refused, large, failed, offline, slow, nothing, cut }
}

/// Asks needle's server, which asks a model. The model and its key are the server's business: a device only knows whether
/// it can ask.
public struct Composing: Sendable {
    /// The server needle's own part runs on, and who's asking.
    public var address: URL, header: String?
    private let session: URLSession

    public init(address: URL, header: String?) {
        self.address = address; self.header = header
        let c = URLSessionConfiguration.ephemeral
        // The server says something every ten seconds while the model thinks.
        c.timeoutIntervalForRequest = 60; c.timeoutIntervalForResource = 600; c.httpCookieStorage = nil
        session = URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
    }

    /// Whether the server has a gateway that works right now. Navidrome alone answers with something else.
    public func isPossible() async -> Bool {
        struct Answer: Decodable { var compose: Bool? }
        var q = request("session"); q.timeoutInterval = 10
        guard let (data, r) = try? await session.data(for: q), (r as? HTTPURLResponse)?.statusCode == 200 else { return false }
        return (try? JSONDecoder().decode(Answer.self, from: data))?.compose == true
    }

    public struct Question: Encodable, Sendable {
        public enum Mode: String, Encodable, Sendable { case playlist, suggest }
        public struct List: Encodable, Sendable { public var name: String, songs: [String]; public init(name: String, songs: [String]) { self.name = name; self.songs = songs } }
        struct Line: Encodable, Sendable { var id: String, title: String, artist: String, seconds: Int }
        struct Shelf: Encodable, Sendable { var name: String, artist: String, year: Int, genre: String, songs: [Line] }
        var mode: Mode, wish: String, before: [String], name: String, list: [String], count: Int, lists: [List], albums: [Shelf]
        /// Fills up a list that broke off or is too short, to this length if one was asked for.
        public var goesOn = false, minutes: Int?, songs: Int?

        /// The albums always stand in the same order, so the model's provider can keep what it has read.
        public init(_ mode: Mode, wish: String, before: [String] = [], name: String = "", list: [String] = [], count: Int = 0, lists: [List] = [], albums: [Album]) {
            self.mode = mode; self.wish = wish; self.before = before; self.name = name; self.list = list; self.count = count; self.lists = lists
            self.albums = albums.filter { !$0.songs.isEmpty }.map { a in
                Shelf(name: a.name, artist: a.artist ?? "", year: a.year ?? 0, genre: Set(a.songs.flatMap(\.genres)).sorted().prefix(3).joined(separator: ", "),
                      songs: a.songs.map { Line(id: $0.id, title: $0.title, artist: $0.artist == a.artist ? "" : $0.artist ?? "", seconds: Int($0.duration ?? 0)) })
            }
        }
    }

    /// How many events are on their way to somebody who takes them one by one.
    public final class Waiting: Sendable {
        private let n = Mutex(0)
        public init() {}
        public var count: Int { n.withLock { $0 } }
        func came() { n.withLock { $0 += 1 } }
        public func taken() { n.withLock { $0 -= 1 } }
    }

    /// Ends after `done` or `trouble`. Whoever stops listening stops the model too.
    public func ask(_ question: Question, waiting: Waiting = Waiting()) -> AsyncStream<ComposeEvent> {
        var q = request("compose"); q.httpMethod = "POST"
        q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let request = q
        return AsyncStream { out in
            func say(_ e: ComposeEvent) { waiting.came(); out.yield(e) }
            let t = Task.detached {
                defer { out.finish() }
                do {
                    var q = request
                    q.httpBody = try JSONEncoder().encode(question)
                    let (bytes, r) = try await session.bytes(for: q)
                    guard let r = r as? HTTPURLResponse, r.statusCode == 200, r.mimeType == "text/event-stream" else {
                        return say(.trouble(Self.trouble((r as? HTTPURLResponse)?.statusCode ?? 0)))
                    }
                    var name = ""
                    for try await l in bytes.lines {
                        if l.hasPrefix("event: ") { name = String(l.dropFirst(7)); continue }
                        guard l.hasPrefix("data: "), let e = Self.event(name, Data(l.dropFirst(6).utf8)) else { continue }
                        say(e)
                        switch e { case .done, .trouble: return; default: break }
                    }
                    say(.trouble(.offline))
                } catch { if !Task.isCancelled { say(.trouble(.offline)) } }
            }
            out.onTermination = { _ in t.cancel() }
        }
    }

    static func trouble(_ status: Int) -> ComposeEvent.Trouble {
        switch status { case 429: .busy; case 503: .away; case 413: .large; case 502, 504: .offline; default: .failed }
    }
    static func event(_ name: String, _ data: Data) -> ComposeEvent? {
        struct Said: Decodable { var text: String?, id: String?, after: String?, why: String?, code: String?, minutes: Int?, songs: Int? }
        guard let s = try? JSONDecoder().decode(Said.self, from: data) else { return nil }
        return switch name {
        case "choosing": .choosing
        case "more": .more
        case "length": .length(minutes: s.minutes, songs: s.songs)
        case "understood": s.text.map { .understood($0) }
        case "name": s.text.map { .name($0) }
        case "lacks": s.text.map { .lacks($0) }
        case "add": s.id.map { .add($0, after: s.after, why: s.why ?? "") }
        case "remove": s.id.map { .remove($0) }
        case "clear": .clear
        case "done": .done
        case "error": .trouble(s.code.flatMap(ComposeEvent.Trouble.init) ?? .failed)
        default: nil
        }
    }

    private func request(_ path: String) -> URLRequest {
        var q = URLRequest(url: address.appending(path: path))
        q.setValue(header, forHTTPHeaderField: "Authorization"); q.setValue("1", forHTTPHeaderField: "X-Needle")
        return q
    }
}

/// Songs for a playlist, chosen by the server's model from the whole library.
extension Composing: Suggester {
    public func suggest(_ r: SuggestionRequest) async throws -> [Suggestion] {
        let songs = Dictionary(r.albums.flatMap(\.songs).map { ($0.id, $0) }) { a, _ in a }
        var out: [Suggestion] = []
        for await e in ask(Question(.suggest, wish: r.wish, name: r.name, list: r.songs.map(\.id), count: r.count, albums: r.albums)) {
            switch e {
            case .add(let id, _, let why): if let s = songs[id] { out.append(Suggestion(song: s, reason: why)) }
            case .trouble(let t): if out.isEmpty { throw SuggestionError(Self.sentence(t)) }
            default: break
            }
        }
        try Task.checkCancellation()
        return out
    }
    static func sentence(_ t: ComposeEvent.Trouble) -> String {
        switch t {
        case .away: "The model can't be reached right now."
        case .budget: "The budget for this is used up for now."
        case .busy: "The server is busy with another playlist. Give it a minute."
        case .refused: "The model wouldn't take this one. Try other words."
        case .large: "The library is too large for the model."
        case .offline: "The server can't be reached."
        case .slow, .failed, .cut: "The model couldn't answer."
        case .nothing: "Nothing in the library seems to fit."
        }
    }
}

/// Who's asking goes to the address of the server, and nowhere else.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? { nil }
}
