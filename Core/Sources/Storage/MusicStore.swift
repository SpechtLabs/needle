import Foundation

/// The songs on this device. Everything that plays goes through here first, so playing, loading ahead and keeping are
/// one path. Songs somebody asked to keep stay; the rest leaves when the limit is reached, longest unused first.
public actor MusicStore {
    public struct Entry: Codable, Sendable, Hashable {
        public var song: SongRef
        public var rendition: Rendition
        public var size: Int
        public var isComplete: Bool
        public var lastUsed: Date
        /// Asked for by somebody, so the limit doesn't touch it.
        public var isKept: Bool
        /// The server's mark for this version of the file; a half-fetched song continues only if it still fits.
        var validator: String?
        var name: String
    }

    public enum Change: Sendable, Equatable {
        case progress(songID: String, fraction: Double), changed(songID: String), waiting(songID: String, Bool)
    }

    struct Key: Hashable { let song: String; let rendition: Rendition }

    private let folder: URL
    private let source: SongSource
    private let session: URLSession
    public nonisolated let throughput = Throughput()
    private var entries: [Key: Entry] = [:]
    private var files: [Key: SongFile] = [:]
    private var fetches: [Key: (task: Task<Void, Never>, priority: Int)] = [:]
    private var inUse: [Key: Int] = [:]
    private var listeners: [UUID: AsyncStream<Change>.Continuation] = [:]
    private var saving: Task<Void, Never>?
    private var courier: Courier?
    /// For songs nobody asked to keep.
    public private(set) var limit: Int

    public init(folder: URL, source: SongSource, limit: Int = 10 << 30, session: URLSession? = nil) throws {
        self.folder = folder; self.source = source; self.limit = limit
        if let session { self.session = session } else {
            let c = URLSessionConfiguration.default
            c.urlCache = nil; c.requestCachePolicy = .reloadIgnoringLocalCacheData; c.httpMaximumConnectionsPerHost = 4
            self.session = URLSession(configuration: c)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Music can be fetched again, so it doesn't belong into a backup.
        var f = folder, v = URLResourceValues(); v.isExcludedFromBackup = true
        try? f.setResourceValues(v)
        entries = Self.load(folder)
    }

    deinit {
        for f in fetches.values { f.task.cancel() }
        for f in files.values { f.end(.failed("The store is closed.")) }
    }

    private static func load(_ folder: URL) -> [Key: Entry] {
        let saved = (try? Data(contentsOf: folder.appending(path: "index.json"))).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        var kept: [Key: Entry] = [:]
        for var e in saved {
            let size = (try? folder.appending(path: e.name).resourceValues(forKeys: [.fileSizeKey]))?.fileSize
            // What the disk says counts. A shorter file than noted was cut off by a crash or a full disk.
            guard let size, !e.isComplete || size == e.size, e.isComplete || e.rendition.isOriginal || e.isKept else {
                try? FileManager.default.removeItem(at: folder.appending(path: e.name)); continue
            }
            e.size = size
            kept[Key(song: e.song.id, rendition: e.rendition)] = e
        }
        let known = Set(kept.values.map(\.name) + ["index.json", "arriving"])
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !known.contains(f) {
            try? FileManager.default.removeItem(at: folder.appending(path: f))
        }
        return kept
    }

    // MARK: Looking

    public var all: [Entry] { Array(entries.values) }

    public func entry(_ songID: String) -> Entry? {
        let mine = entries.values.filter { $0.song.id == songID }
        return mine.first { $0.isComplete && $0.rendition.isOriginal } ?? mine.first { $0.isComplete } ?? mine.first
    }

    /// The best complete copy, if there is one.
    public func available(_ songID: String) -> Rendition? { entry(songID).flatMap { $0.isComplete ? $0.rendition : nil } }

    public func isFetching(_ songID: String) -> Bool { fetches.keys.contains { $0.song == songID } }

    public func sizes() -> (kept: Int, cached: Int) {
        entries.values.reduce(into: (0, 0)) { if $1.isKept { $0.0 += $1.size } else { $0.1 += $1.size } }
    }

    public func changes() -> AsyncStream<Change> {
        let id = UUID(), (stream, out) = AsyncStream<Change>.makeStream(bufferingPolicy: .bufferingNewest(500))
        listeners[id] = out
        out.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        return stream
    }
    private func forget(_ id: UUID) { listeners[id] = nil }
    private func tell(_ c: Change) { for l in listeners.values { l.yield(c) } }

    // MARK: Getting

    /// The song's file, at once: complete, half there, or just begun. Balance with ``close(_:)`` so the limit leaves it alone meanwhile.
    public func open(_ song: SongRef, as rendition: Rendition) throws -> SongFile {
        let file = try begin(song, rendition)
        let key = Key(song: song.id, rendition: rendition)
        inUse[key, default: 0] += 1
        entries[key]?.lastUsed = .now
        save()
        return file
    }

    public func close(_ file: SongFile) {
        let key = Key(song: file.song.id, rendition: file.rendition)
        inUse[key] = inUse[key].flatMap { $0 > 1 ? $0 - 1 : nil }
        trim()
    }

    /// Brings a song here without playing it.
    public func prefetch(_ song: SongRef, as rendition: Rendition) throws { _ = try begin(song, rendition) }

    /// Stops fetching songs nobody waits for, for instance after the queue changed.
    public func stopPrefetching(except wanted: Set<String>) {
        for (key, f) in fetches where !wanted.contains(key.song) && inUse[key] == nil && entries[key]?.isKept != true { f.task.cancel() }
    }

    private func begin(_ song: SongRef, _ rendition: Rendition) throws -> SongFile {
        let key = Key(song: song.id, rendition: rendition)
        if let f = files[key] { if case .failed = f.state { files[key] = nil } else { return f } }
        let known = entries[key]
        let name = known?.name ?? "\(UUID().uuidString).\(song.suffix(of: rendition))"
        let url = folder.appending(path: name)
        if known?.isComplete != true, !rendition.isOriginal { try? FileManager.default.removeItem(at: url) }
        let file = try SongFile(song: song, rendition: rendition, url: url, complete: known?.isComplete == true)
        files[key] = file
        if known == nil {
            entries[key] = Entry(song: song, rendition: rendition, size: file.received, isComplete: false, lastUsed: .now, isKept: false, name: name)
        }
        if !file.isComplete { fetch(file, key) }
        return file
    }

    private func fetch(_ file: SongFile, _ key: Key) {
        let f = Fetch(file: file, request: source.request(for: file.song, as: file.rendition), session: session, throughput: throughput) { [weak self] waiting in
            Task { await self?.tell(.waiting(songID: key.song, waiting)) }
        }
        let validator = entries[key]?.validator
        let progress = Task { [weak self] in
            var last = -1.0
            while !Task.isCancelled {
                let now = file.fraction
                if now != last { last = now; await self?.tell(.progress(songID: key.song, fraction: now)) }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        let mark: @Sendable (String?) -> Void = { [weak self] v in Task { await self?.note(v, key) } }
        let task = Task { [weak self] in
            var failure: Fetch.Failure?
            do throws(Fetch.Failure) { try await f.run(validator: validator, onValidator: mark) } catch { failure = error }
            progress.cancel()
            await self?.finished(file, key, failure)
        }
        fetches[key] = (task, 0)
    }

    private func note(_ validator: String?, _ key: Key) { entries[key]?.validator = validator; save() }

    private func finished(_ file: SongFile, _ key: Key, _ failure: Fetch.Failure?) {
        fetches[key] = nil
        entries[key]?.size = file.received
        if let failure {
            file.end(.failed(String(describing: failure)))
            files[key] = nil
            // A half original can be continued later. Anything else starts over.
            if !file.rendition.isOriginal || failure == .notResumable || entries[key]?.validator == nil { drop(key, keepingEntry: entries[key]?.isKept == true) }
        } else {
            file.end(.complete)
            entries[key]?.isComplete = true
        }
        tell(.changed(songID: key.song))
        save()
        trim()
    }

    // MARK: Keeping

    /// Keeps a song on this device and fetches it if it isn't here.
    public func keep(_ song: SongRef, as rendition: Rendition) throws {
        _ = try begin(song, rendition)
        entries[Key(song: song.id, rendition: rendition)]?.isKept = true
        tell(.changed(songID: song.id)); save()
    }

    /// The song becomes an ordinary cached one, so a change of mind costs nothing until space is needed.
    public func release(_ songID: String) {
        for (k, e) in entries where e.song.id == songID && e.isKept {
            entries[k]?.isKept = false
            if !e.isComplete, inUse[k] == nil { fetches[k]?.task.cancel() }
        }
        if let courier { Task { await courier.drop(songID) } }
        tell(.changed(songID: songID)); save(); trim()
    }

    /// Goes on with everything that was asked for and isn't complete, for instance after a start or when the network is back.
    public func resumeKept() { for e in entries.values where e.isKept && !e.isComplete { _ = try? begin(e.song, e.rendition) } }

    public func setLimit(_ bytes: Int) { limit = bytes; trim() }

    /// Removes everything that nobody asked to keep and that isn't playing.
    public func clearCache() { trim(to: 0) }

    // MARK: Kept songs by the system's transfers

    /// From now on kept songs can be brought by transfers that outlive the app.
    public func useCourier(_ c: URLSessionConfiguration) throws {
        guard courier == nil else { return }
        courier = try Courier(configuration: c, folder: folder.appending(path: "arriving")) { [weak self] n in Task { await self?.heard(n) } }
    }

    /// Everything that's kept, whether it's here or not. What isn't gets fetched, and nothing else.
    public func bring(_ all: [(song: SongRef, rendition: Rendition)]) async {
        var missing: [(parcel: Courier.Parcel, request: URLRequest)] = []
        for w in all {
            let key = Key(song: w.song.id, rendition: w.rendition)
            if entries[key] != nil, entries[key]?.isKept != true { entries[key]?.isKept = true; save() }
            if entries[key]?.isComplete != true, fetches[key] == nil { missing.append((.init(song: w.song, rendition: w.rendition), source.request(for: w.song, as: w.rendition))) }
        }
        await courier?.bring(missing)
    }

    /// Waits until the system has handed over what arrived while the app was away.
    public func collect() async { 
        await courier?.settled()
        // What arrived lies in its folder until `heard` has taken it in.
        for _ in 0..<250 where (try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "arriving").path).isEmpty) == false { try? await Task.sleep(for: .milliseconds(20)) }
        flush()
     }

    private func heard(_ n: Courier.News) {
        switch n {
        case .progress(let p, let f): tell(.progress(songID: p.song.id, fraction: f))
        case .failed(let p): tell(.changed(songID: p.song.id))
        case .arrived(let p, let file):
            let key = Key(song: p.song.id, rendition: p.rendition)
            defer { tell(.changed(songID: p.song.id)); save() }
            // It was played meanwhile and is here, or arriving, that way.
            if entries[key]?.isComplete == true || fetches[key] != nil || inUse[key] != nil { entries[key]?.isKept = true; try? FileManager.default.removeItem(at: file); return }
            let name = "\(UUID().uuidString).\(p.song.suffix(of: p.rendition))", to = folder.appending(path: name)
            guard (try? FileManager.default.moveItem(at: file, to: to)) != nil, let size = (try? to.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > 0 else { return }
            if let old = entries[key] { try? FileManager.default.removeItem(at: folder.appending(path: old.name)) }
            files[key] = nil
            entries[key] = Entry(song: p.song, rendition: p.rendition, size: size, isComplete: true, lastUsed: .now, isKept: true, name: name)
        }
    }

    // MARK: Room

    private func trim() { trim(to: limit) }

    private func trim(to limit: Int) {
        var used = entries.values.reduce(0) { $0 + ($1.isKept ? 0 : $1.size) }
        guard used > limit else { return }
        for (key, e) in entries.filter({ !$0.value.isKept && inUse[$0.key] == nil && fetches[$0.key] == nil }).sorted(by: { $0.value.lastUsed < $1.value.lastUsed }) {
            guard used > limit else { break }
            used -= e.size
            drop(key)
            tell(.changed(songID: key.song))
        }
        save()
    }

    private func drop(_ key: Key, keepingEntry: Bool = false) {
        guard let e = entries[key] else { return }
        // Somebody may still read the file; the system keeps its contents until they're done.
        try? FileManager.default.removeItem(at: folder.appending(path: e.name))
        files[key] = nil
        if keepingEntry { entries[key]?.size = 0; entries[key]?.validator = nil } else { entries[key] = nil }
    }

    // MARK: Index

    private func save() {
        guard saving == nil else { return }
        saving = Task { try? await Task.sleep(for: .milliseconds(300)); flush() }
    }

    /// Writes the index now. Called when the app goes to the background.
    public func flush() {
        saving = nil
        guard let data = try? JSONEncoder().encode(Array(entries.values)) else { return }
        try? data.write(to: folder.appending(path: "index.json"), options: .atomic)
    }
}
