import Foundation
import OpenSubsonic
import Playback
import Storage
#if canImport(UIKit)
import UIKit
#endif

/// needle on another device, signed in to the same account.
public struct Device: Identifiable, Sendable, Equatable, Codable {
    public enum Kind: String, Codable, Sendable { case tv, phone, pad, mac, web }
    /// What every device shows of itself.
    public struct Brief: Sendable, Equatable, Codable { public var song, title, artist: String; public var playing: Bool }
    public var id: String, name: String, kind: Kind, now: Brief?

    public init(id: String, name: String, kind: Kind, now: Brief? = nil) { self.id = id; self.name = name; self.kind = kind; self.now = now }
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id); name = try c.decode(String.self, forKey: .name)
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .web; now = try? c.decodeIfPresent(Brief.self, forKey: .now)
    }
    /// "on Apple TV", but "in Chrome on Mac".
    public var place: String { "\(kind == .web ? "in" : "on") \(name)" }

    /// The one this runs on.
    @MainActor static func this(id: String) -> Device {
        #if os(macOS)
        Device(id: id, name: Host.current().localizedName ?? "Mac", kind: .mac)
        #elseif os(tvOS)
        Device(id: id, name: UIDevice.current.name, kind: .tv)
        #else
        Device(id: id, name: UIDevice.current.name, kind: UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone)
        #endif
    }
}

/// What the devices say to each other. The web player speaks the same; its server passes the words on.
enum Wire {
    /// A song in a queue: `["<uuid>", "<song>", 0 or 1 for added, place in the source]`.
    struct Item: Codable, Sendable, Equatable {
        var id: String, song: String, isAdded: Bool, order: Int
        init(_ e: PlayQueue.Entry) { id = e.id.uuidString.lowercased(); song = e.songID; isAdded = e.isAdded; order = e.order }
        init(from d: any Decoder) throws { var c = try d.unkeyedContainer(); id = try c.decode(String.self); song = try c.decode(String.self); isAdded = try c.decode(Int.self) != 0; order = try c.decode(Int.self) }
        func encode(to e: any Encoder) throws { var c = e.unkeyedContainer(); try c.encode(id); try c.encode(song); try c.encode(isAdded ? 1 : 0); try c.encode(order) }
    }
    struct Queue: Codable, Sendable, Equatable { var source: QueueSource?; var shuffled: Bool; var played: [Item], current: [Item], added: [Item], rest: [Item] }
    struct State: Codable, Sendable {
        var v = 1
        var phase: String, position: Double, `repeat`: String
        /// Missing where needle has no volume of its own.
        var volume: Double?
        /// The last wish it carried out, for each device that had one.
        var done: [String: Int], queue: Queue
    }
    struct Wish: Codable, Sendable { var n = 0; var `do`: String; var queue: Queue?; var position: Double?; var playing: Bool?; var `repeat`: String?; var volume: Double? }

    struct Told: Decodable, Sendable { var from: String, age: Double, state: State }
    struct Asked: Decodable, Sendable { var from: String, `do`: Wish }

    /// Everything a device can say at once. What's nil isn't mentioned.
    struct Say: Encodable, Sendable {
        /// The inner nil says that nothing is on.
        var now: Device.Brief??, state: State?, follow: String?, to: String?, wish: Wish?
        enum Key: String, CodingKey { case now, state, follow, to, `do` }
        func encode(to e: any Encoder) throws {
            var c = e.container(keyedBy: Key.self)
            if let now { try c.encode(now, forKey: .now) }
            try c.encodeIfPresent(state, forKey: .state); try c.encodeIfPresent(follow, forKey: .follow); try c.encodeIfPresent(to, forKey: .to); try c.encodeIfPresent(wish, forKey: .do)
        }
    }
    static func phase(_ p: Player.Phase) -> String { switch p { case .playing: "playing"; case .waiting: "waiting"; case .paused: "paused"; case .stopped: "stopped" } }
    static func phase(_ s: String) -> Player.Phase { switch s { case "playing": .playing; case "waiting": .waiting; case "paused": .paused; default: .stopped } }
    static func mode(_ m: Player.Repeat) -> String { switch m { case .off: "off"; case .all: "all"; case .one: "one" } }
    static func mode(_ s: String) -> Player.Repeat { s == "all" ? .all : s == "one" ? .one : .off }
}

extension PlayQueue {
    var wire: Wire.Queue { .init(source: source, shuffled: isShuffled, played: played.map(Wire.Item.init), current: current.map { [.init($0)] } ?? [], added: added.map(Wire.Item.init), rest: rest.map(Wire.Item.init)) }
}

/// The line to the other devices: a stream that stays open for what they say, and short requests for what this one says.
@MainActor final class Link {
    enum News: Sendable { case open, lost(isUnknown: Bool), devices([Device]), wanted(Bool), told(Wire.Told), asked(Wire.Asked) }

    private let device: Device
    private let session: URLSession
    private var address: URL?, header: String?
    private var stream: Task<Void, Never>?, beat: Task<Void, Never>?, line: Task<Bool, Never>?
    private var heardAt = ContinuousClock.now
    private(set) var isOpen = false
    var id: String { device.id }
    var kind: Device.Kind { device.kind }
    var onNews: (News) -> Void = { _ in }
    /// Says now and then that this device is still here. The server forgets one that's silent for over a minute.
    var onBeat: () -> Void = {}
    /// Seconds before the next try. A server that doesn't know about devices is asked rarely.
    var pauses = (first: 1.0, most: 30.0, unknown: 300.0)

    init(_ d: Device) {
        device = d
        let c = URLSessionConfiguration.ephemeral
        // The server says something every twenty seconds.
        c.timeoutIntervalForRequest = 50; c.timeoutIntervalForResource = 7 * 86400
        session = URLSession(configuration: c)
    }
    // The session isn't invalidated: a stream that's just about to open would crash on that.
    isolated deinit { stream?.cancel(); beat?.cancel() }

    /// Nil hangs up.
    func use(_ address: URL?, header: String?) {
        guard address != self.address || header != self.header || stream == nil else { return wake() }
        hangUp(); self.address = address; self.header = header
        if address != nil { begin() }
    }
    /// After a sleep the stream looks open and is dead.
    func wake() { if address != nil, !isOpen || .now - heardAt > .seconds(25) { begin() } }
    func hangUp() { stream?.cancel(); beat?.cancel(); stream = nil; beat = nil; isOpen = false; address = nil }

    private func begin() {
        stream?.cancel(); beat?.cancel(); isOpen = false
        guard let address else { return }
        var q = request(address); q.url?.append(queryItems: [.init(name: "name", value: device.name), .init(name: "kind", value: device.kind.rawValue)])
        q.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let request = q
        stream = Task { [weak self, session, pauses] in
            var wait = pauses.first
            while !Task.isCancelled {
                var isUnknown = false
                for await n in Self.news(request, session) {
                    guard let self, !Task.isCancelled else { return }
                    self.heardAt = .now
                    switch n { case .open: self.isOpen = true; wait = pauses.first; case .lost(let u): self.isOpen = false; isUnknown = u; default: break }
                    self.onNews(n)
                }
                try? await Task.sleep(for: .seconds(isUnknown ? pauses.unknown : wait)); wait = min(pauses.most, wait * 2)
            }
        }
        beat = Task { [weak self] in while !Task.isCancelled { try? await Task.sleep(for: .seconds(25)); guard let self, !Task.isCancelled else { return }; if self.isOpen { self.onBeat() } } }
    }

    private func request(_ u: URL) -> URLRequest {
        var q = URLRequest(url: u.appending(queryItems: [.init(name: "device", value: device.id)]))
        q.setValue(header, forHTTPHeaderField: "Authorization"); q.setValue("1", forHTTPHeaderField: "X-Needle")
        return q
    }

    /// Read and taken apart away from the screen: a long queue is a lot of text.
    private nonisolated static func news(_ q: URLRequest, _ session: URLSession) -> AsyncStream<News> {
        AsyncStream { out in
            let t = Task.detached {
                var isUnknown = false
                do {
                    let (bytes, answer) = try await session.bytes(for: q)
                    let a = answer as? HTTPURLResponse
                    // Navidrome alone answers with an error or with its own web page.
                    guard a?.statusCode == 200, a?.mimeType == "text/event-stream" else { isUnknown = (a?.statusCode ?? 0) < 500 && a?.statusCode != 429; throw URLError(.badServerResponse) }
                    out.yield(.open)
                    var name = ""
                    let json = JSONDecoder()
                    for try await l in bytes.lines {
                        if l.hasPrefix("event: ") { name = String(l.dropFirst(7)); continue }
                        guard l.hasPrefix("data: ") else { continue }
                        let d = Data(l.dropFirst(6).utf8)
                        switch name {
                        case "devices": if let v = try? json.decode([Device].self, from: d) { out.yield(.devices(v)) }
                        case "wanted": out.yield(.wanted(d == Data("true".utf8)))
                        case "state": if let v = try? json.decode(Wire.Told.self, from: d), v.state.v == 1 { out.yield(.told(v)) }
                        case "do": if let v = try? json.decode(Wire.Asked.self, from: d) { out.yield(.asked(v)) }
                        default: break
                        }
                    }
                } catch {}
                out.yield(.lost(isUnknown: isUnknown)); out.finish()
            }
            out.onTermination = { _ in t.cancel() }
        }
    }

    /// One after the other, so that words arrive in the order they were said. What's said is looked up when it's due.
    @discardableResult func say(_ what: @escaping @MainActor () -> Wire.Say) -> Task<Bool, Never> {
        let before = line
        let t = Task { [weak self] in
            _ = await before?.value
            guard let self, let address = self.address else { return false }
            var q = self.request(address); q.httpMethod = "POST"; q.timeoutInterval = 8
            q.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let words = what(), session = self.session
            q.httpBody = await Task.detached { try? JSONEncoder().encode(words) }.value
            guard let (_, a) = try? await session.data(for: q) else { return false }
            return (a as? HTTPURLResponse)?.statusCode == 204
        }
        line = t
        return t
    }
}
