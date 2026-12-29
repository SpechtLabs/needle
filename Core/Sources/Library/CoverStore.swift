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
        if let d = onDisk(id, size) { return d }
        let key = "\(id)-\(size.rawValue)"
        guard let client, !missing.contains(id) else { return size == .full ? onDisk(id, .small) : nil }
        let task = running[key] ?? Task { await fetch(client.coverArtURL(id: id, size: size.rawValue), id, size) }
        running[key] = task
        let d = await task.value
        running[key] = nil
        return d ?? (size == .full ? onDisk(id, .small) : nil)
    }

    private func fetch(_ url: URL, _ id: String, _ size: Size) async -> Data? {
        guard let (d, r) = try? await session.data(from: url), let h = r as? HTTPURLResponse else { return nil }
        guard h.statusCode == 200, h.mimeType?.hasPrefix("image/") == true else { if h.statusCode == 404 || h.mimeType?.hasSuffix("json") == true { missing.insert(id) }; return nil }
        try? d.write(to: file(id, size), options: .atomic)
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
