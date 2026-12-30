import Foundation
import OpenSubsonic
import Storage

/// Everything the library holds, as it was at the last look. A value, so the interface reads it without waiting and
/// browsing works the same without a server.
public struct Catalogue: Sendable {
    public struct ArtistEntry: Sendable, Identifiable, Hashable {
        public var id: String, name: String, sortName: String
        public var albumIDs: [String]
    }

    /// Sorted by artist, then year, then name.
    public private(set) var albums: [Album] = []
    public private(set) var artists: [ArtistEntry] = []
    /// When the server last looked through its folders, by its own account.
    public var scanned: Date?
    public var fetched: Date?
    /// Songs the server had at that look.
    var counted: Int?
    private var albumAt: [String: Int] = [:]
    private var songAt: [String: (album: Int, song: Int)] = [:]
    private var words: [(text: String, hit: Hit)] = []
    private var songWords: [(title: String, artist: String, album: String, id: String)] = []

    public init() {}

    public init(albums: [Album], scanned: Date? = nil, fetched: Date? = nil) {
        self.scanned = scanned; self.fetched = fetched
        // The ID settles ties, so two editions of an album don't swap places between looks.
        let key: (Album) -> (String, Int, String, String) = { (Self.fold($0.artists.first?.name ?? $0.artist ?? ""), $0.originalReleaseDate?.year ?? $0.year ?? 9999, Self.fold($0.sortName ?? $0.name), $0.id) }
        self.albums = albums.map { ($0, key($0)) }.sorted { $0.1 < $1.1 }.map(\.0)
        var byArtist: [String: ArtistEntry] = [:]
        for (i, a) in self.albums.enumerated() {
            albumAt[a.id] = i
            for (j, s) in a.songs.enumerated() { songAt[s.id] = (i, j) }
            let id = a.artistID ?? a.artists.first?.id ?? a.artist ?? "", name = a.artist ?? a.artists.first?.name ?? "Unknown artist"
            byArtist[id, default: ArtistEntry(id: id, name: name, sortName: Self.fold(name), albumIDs: [])].albumIDs.append(a.id)
        }
        artists = byArtist.values.sorted { ($0.sortName, $0.id) < ($1.sortName, $1.id) }
        for a in artists { words.append((a.sortName, .artist(a.id))) }
        for a in self.albums {
            words.append((Self.fold(a.name + " " + (a.artist ?? "")), .album(a.id)))
            for s in a.songs { songWords.append((Self.fold(s.title), Self.fold(s.artist ?? a.artist ?? ""), Self.fold(a.name), s.id)); words.append((Self.fold([s.title, s.artist ?? "", a.name].joined(separator: " ")), .song(s.id))) }
        }
    }

    public var isEmpty: Bool { albums.isEmpty }
    public var songCount: Int { songAt.count }
    public func album(_ id: String) -> Album? { albumAt[id].map { albums[$0] } }
    public func song(_ id: String) -> Song? { songAt[id].map { albums[$0.album].songs[$0.song] } }
    public func album(ofSong id: String) -> Album? { songAt[id].map { albums[$0.album] } }
    public func albums(by artist: ArtistEntry) -> [Album] { artist.albumIDs.compactMap { album($0) } }

    // MARK: Search

    public enum Hit: Sendable, Hashable { case artist(String), album(String), song(String) }

    /// Finds by the beginnings of words, in any order, without regard for case and accents. "mar gl" finds "Odile Marrow, Glasshouse Weather".
    public func search(_ query: String, limit: Int = 60) -> [Hit] {
        let parts = Self.fold(query).split(separator: " ").map(String.init)
        guard let first = parts.first else { return [] }
        var found: [(Hit, Int)] = []
        for (n, w) in words.enumerated() {
            guard parts.allSatisfy({ Self.begins(w.text, $0) }) else { continue }
            // Names that start with the query first, then artists before albums before songs, then the library's order.
            var rank = w.text.hasPrefix(first) ? 0 : 1 << 24
            switch w.hit { case .artist: break; case .album: rank += 1 << 22; case .song: rank += 2 << 22 }
            found.append((w.hit, rank + n))
        }
        return found.sorted { $0.1 < $1.1 }.prefix(limit).map(\.0)
    }

    /// Songs only, by the beginnings of words in title, artist and album. A match in the title comes before one in the artist.
    public func songs(matching query: String) -> [Song] {
        let parts = Self.fold(query).split(separator: " ").map(String.init)
        guard !parts.isEmpty else { return [] }
        var found: [(rank: Int, id: String)] = []
        for w in songWords {
            var rank = 0, fits = true
            for p in parts {
                if w.title.hasPrefix(p) { continue }
                if Self.begins(w.title, p) { rank += 1 } else if Self.begins(w.artist, p) { rank += 2 } else if Self.begins(w.album, p) { rank += 3 } else { fits = false; break }
            }
            if fits { found.append((rank, w.id)) }
        }
        return found.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.compactMap { song($0.element.id) }
    }

    private static func begins(_ text: String, _ part: String) -> Bool {
        var from = text.startIndex
        while let r = text.range(of: part, range: from..<text.endIndex) {
            if r.lowerBound == text.startIndex || text[text.index(before: r.lowerBound)] == " " { return true }
            // Japanese and Chinese have no spaces between words, so there every place counts.
            if let u = part.unicodeScalars.first, u.value > 0x2E80 { return true }
            from = r.upperBound
        }
        return false
    }

    static func fold(_ s: String) -> String {
        let f = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        // "Don't" is found by "dont", and "AC/DC" by "dc".
        return String(f.compactMap { c in c == "'" || c == "’" ? nil : c.isLetter || c.isNumber ? c : " " }).split(separator: " ").joined(separator: " ")
    }
}

public extension Song {
    /// What storage and playback need to know.
    var ref: SongRef {
        SongRef(id: id, duration: duration ?? 0, suffix: suffix ?? "", size: size ?? 0, kbps: bitRate ?? 0, sampleRate: samplingRate ?? 0, bitDepth: bitDepth)
    }
}

/// Fetches the catalogue and keeps it on disk.
public actor CatalogueStore {
    private struct Saved: Codable { var albums: [Album]; var scanned: Date?; var fetched: Date?; var counted: Int? }

    private let file: URL
    public init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appending(path: "catalogue.json")
    }

    public func load() -> Catalogue {
        guard let d = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(Saved.self, from: d) else { return Catalogue() }
        var c = Catalogue(albums: s.albums, scanned: s.scanned, fetched: s.fetched); c.counted = s.counted
        return c
    }

    /// Looks whether the library changed, and if so fetches all of it. Nil if there's nothing new. An album's page
    /// doesn't say when its tags changed, so after a scan every album is read again; 250 of them take a few seconds.
    /// A quiet look happens every few seconds, and some servers scan every few minutes. If the number of songs is the same,
    /// it reads the albums again after a quarter of an hour at the earliest.
    public func refresh(from client: Client, current: Catalogue, force: Bool = false, isQuiet: Bool = false, progress: @Sendable (Int, Int) -> Void = { _, _ in }) async throws -> Catalogue? {
        let status = try await client.scanStatus()
        if !force, !current.isEmpty, let last = status.lastScan, last == current.scanned { return nil }
        if isQuiet, !current.isEmpty, status.isScanning || status.count == current.counted && current.fetched.map({ Date.now.timeIntervalSince($0) < 900 }) == true { return nil }
        var list: [Album] = []
        for try await a in client.allAlbums() { list.append(a) }
        progress(0, list.count)
        var full: [Album] = [], next = list.makeIterator()
        try await withThrowingTaskGroup(of: Album.self) { g in
            for _ in 0..<6 { if let a = next.next() { g.addTask { try await client.album(id: a.id) } } }
            while let a = try await g.next() {
                full.append(a); progress(full.count, list.count)
                if let n = next.next() { g.addTask { try await client.album(id: n.id) } }
            }
        }
        var c = Catalogue(albums: full, scanned: status.lastScan, fetched: .now); c.counted = status.count
        try JSONEncoder().encode(Saved(albums: full, scanned: status.lastScan, fetched: c.fetched, counted: status.count)).write(to: file, options: .atomic)
        return c
    }
}
