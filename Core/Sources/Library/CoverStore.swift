import Foundation
import OpenSubsonic

/// Covers on disk in two sizes: a small one for lists, fetched for the whole library so browsing works offline, and
/// the full one once it's been looked at.
public actor CoverStore {
    public enum Size: Int, Sendable, CaseIterable { case small = 480, full = 1400 }

    private let folder: URL, session: URLSession
    private var running: [String: Task<Data?, Never>] = [:]
    /// Covers the server hasn't got, so it isn't asked on every scroll.
    private var missing: Set<String> = []
    /// Covers that aren't square and were asked for again, larger.
    private var widened: Set<String> = []

    public init(folder: URL, session: URLSession = .shared) throws {
        self.folder = folder; self.session = session
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private nonisolated func file(_ id: String, _ size: Size) -> URL {
        folder.appending(path: "\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id)-\(size.rawValue)")
    }

    public nonisolated func onDisk(_ id: String, _ size: Size) -> Data? { try? Data(contentsOf: file(id, size)) }

    /// The cover, from disk or from the server. While the full one is out of reach the small one has to do.
    public func cover(_ id: String, _ size: Size, from client: Client?) async -> Data? {
        let key = "\(id)-\(size.rawValue)"
        let old = onDisk(id, size)
        // One from before needle cropped covers may be too small for it.
        if let old, client == nil || widened.contains(key) || Self.wider(old, size) == nil { return old }
        guard let client, !missing.contains(id) else { return old ?? (size == .full ? onDisk(id, .small) : nil) }
        let task = running[key] ?? Task { await fetch(id, size, client) }
        running[key] = task
        let d = await task.value
        running[key] = nil
        return d ?? old ?? (size == .full ? onDisk(id, .small) : nil)
    }

    /// The server shrinks by the long side, so a wide cover comes too small to be cropped. Then it's asked for a larger one;
    /// nil if this one will do or the server has nothing larger.
    private static func wider(_ d: Data, _ size: Size) -> Int? {
        guard let s = Square.size(d), max(s.w, s.h) == size.rawValue else { return nil }
        let n = Square.long(s, for: size.rawValue)
        return n > size.rawValue * 21 / 20 ? n : nil
    }

    private func fetch(_ id: String, _ size: Size, _ client: Client) async -> Data? {
        guard var d = await load(client.coverArtURL(id: id, size: size.rawValue), id) else { return nil }
        if let n = Self.wider(d, size), let large = await load(client.coverArtURL(id: id, size: n), id) { d = large; widened.insert("\(id)-\(size.rawValue)") }
        try? d.write(to: file(id, size), options: .atomic)
        return d
    }

    private func load(_ url: URL, _ id: String) async -> Data? {
        guard let (d, r) = try? await session.data(from: url), let h = r as? HTTPURLResponse else { return nil }
        guard h.statusCode == 200, h.mimeType?.hasPrefix("image/") == true else { if h.statusCode == 404 || h.mimeType?.hasSuffix("json") == true { missing.insert(id) }; return nil }
        return d
    }

    /// Fetches the small covers that aren't here yet, a few at a time.
    public func fill(_ ids: [String], from client: Client) async {
        var next = ids.filter { !FileManager.default.fileExists(atPath: file($0, .small).path) }.makeIterator()
        await withTaskGroup(of: Void.self) { g in
            for _ in 0..<4 { if let id = next.next() { g.addTask { _ = await self.cover(id, .small, from: client) } } }
            while await g.next() != nil { if Task.isCancelled { return }; if let id = next.next() { g.addTask { _ = await self.cover(id, .small, from: client) } } }
        }
    }
}
