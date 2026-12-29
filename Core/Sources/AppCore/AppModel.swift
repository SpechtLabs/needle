import Foundation
import Library
import Observation
import OpenSubsonic
import Playback
import Storage

public struct SavedPlaylist: Codable, Sendable, Identifiable, Hashable { public var id: String, name: String, songIDs: [String], changed: Date? }

/// The app without its looks: what's in the library, what plays, what's on this device, and whether the server answers.
@MainActor @Observable public final class AppModel {
    public enum Connection: Equatable, Sendable {
        case noServer, connecting, connected
        /// Not reachable. The sentence says why, for people.
        case unreachable(String)
        /// The server answered and won't let us in.
        case refused(String)
    }

    /// What a song or album looks like in a list.
    public enum Presence: Equatable, Sendable { case away, arriving(Double), here, kept }

    /// What survives a restart of the app.
    struct Session: Codable, Sendable { var records: [RecordQueue.Saved]; var mode: Player.Repeat }

    public private(set) var settings: Settings
    public private(set) var connection: Connection = .noServer
    public private(set) var catalogue = Catalogue()
    public private(set) var progress: (done: Int, of: Int)?
    public private(set) var history: History
    public private(set) var now = Player.Snapshot()
    /// The queue, the playing record first.
    public var records: [Record] { queue.records }
    private var queue = RecordQueue()
    /// Where the needle was lifted, by album.
    public private(set) var marks: [String: Mark]
    /// The place the needle was moved away from last, until something else happens.
    public private(set) var undo: (item: UUID, position: Double)?
    public private(set) var output: OutputInfo?
    public private(set) var kept: Set<String>
    /// Copies on this device, by song.
    public private(set) var here: [String: Rendition] = [:]
    public private(set) var arriving: [String: Double] = [:]
    public private(set) var space: (kept: Int, cached: Int) = (0, 0)
    public private(set) var isOffline = false
    public private(set) var prefersOffline = false
    /// The server's playlists, kept here as well so that they're there without it.
    public private(set) var playlists: [SavedPlaylist] = []

    public let covers: CoverStore
    public let network: NetworkWatch
    @ObservationIgnored public private(set) var client: Client?
    @ObservationIgnored private var store: MusicStore!
    @ObservationIgnored private var player: Player!
    @ObservationIgnored private var system: SystemPlayer?
    @ObservationIgnored private let source: Source
    @ObservationIgnored private let device: OutputDevice?
    @ObservationIgnored private let secrets: SecretStore
    @ObservationIgnored private let catalogues: CatalogueStore
    @ObservationIgnored private let settingsFile: Keeper<Settings>
    @ObservationIgnored private let historyFile: Keeper<History>
    @ObservationIgnored private let keptFile: Keeper<[String]>
    @ObservationIgnored private let playlistsFile: Keeper<[SavedPlaylist]>
    @ObservationIgnored private let sessionFile: Keeper<Session>
    @ObservationIgnored private let marksFile: Keeper<[String: Mark]>
    @ObservationIgnored private let shared: Shared
    @ObservationIgnored private var work: [Task<Void, Never>] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var retry: Task<Void, Never>?

    /// Read by the player from other threads.
    private final class Shared: @unchecked Sendable {
        private let lock = NSLock(); private var q: Quality
        init(_ q: Quality) { self.q = q }
        var quality: Quality { get { lock.withLock { q } } set { lock.withLock { q = newValue } } }
    }

    private final class Source: SongSource, @unchecked Sendable {
        private let lock = NSLock(); private var client: Client?
        func set(_ c: Client?) { lock.withLock { client = c } }
        func request(for song: SongRef, as r: Rendition) -> URLRequest {
            guard let c = lock.withLock({ client }) else { return URLRequest(url: URL(string: "http://127.0.0.1:9/")!) }
            switch r {
            case .original: return URLRequest(url: c.streamURL(songID: song.id))
            case .transcoded(let codec, let kbps): return URLRequest(url: c.streamURL(songID: song.id, quality: .transcoded(format: codec == .opus ? .opus : .mp3, maxBitRate: kbps)))
            }
        }
    }

    /// `folder` holds everything needle remembers. Without `system` nothing appears on the lock screen and the output
    /// device is left alone; tests and demos run like that.
    public init(folder: URL, output: AudioOutput = RendererOutput(), network: NetworkWatch = NetworkWatch(), secrets: SecretStore = Keychain(), system wantsSystem: Bool = true) throws {
        settingsFile = Keeper(folder.appending(path: "settings.json")); historyFile = Keeper(folder.appending(path: "history.json"))
        keptFile = Keeper(folder.appending(path: "kept.json")); sessionFile = Keeper(folder.appending(path: "session.json"))
        playlistsFile = Keeper(folder.appending(path: "playlists.json")); playlists = playlistsFile.load() ?? []
        marksFile = Keeper(folder.appending(path: "marks.json")); marks = marksFile.load() ?? [:]
        let s = settingsFile.load() ?? Settings()
        settings = s; history = historyFile.load() ?? History(); kept = Set(keptFile.load() ?? [])
        self.network = network; self.secrets = secrets
        source = Source(); shared = Shared(s.quality)
        catalogues = try CatalogueStore(folder: folder); covers = try CoverStore(folder: folder.appending(path: "covers"))
        device = wantsSystem ? OutputDevice() : nil
        let music = try MusicStore(folder: folder.appending(path: "music"), source: source, limit: s.cacheLimit)
        store = music
        let shared = shared
        player = Player(store: music, output: output, policy: .init(quality: { shared.quality }, network: { network.state }))
        if wantsSystem { system = SystemPlayer(self) }
    }

    /// Reads what's on disk, brings back the queue, then talks to the server. The first two don't wait for the third.
    public func start() async {
        catalogue = await catalogues.load()
        await countHere()
        output = device?.info
        device?.watch { [weak self] in Task { @MainActor in self?.output = self?.device?.info } }
        network.onChange { [weak self] in Task { @MainActor in self?.networkChanged() } }
        work.append(Task { [weak self, player] in for await s in await player!.snapshots() { guard let self else { return }; self.received(s) } })
        work.append(Task { [weak self, store] in for await c in await store!.changes() { guard let self else { return }; await self.received(c) } })
        await player.setOnHeard { [weak self] item, seconds in Task { @MainActor in self?.remember(item, seconds) } }
        if let s = sessionFile.load() {
            queue = RecordQueue(s.records) { catalogue.song($0) }
            if let first = queue.records.first { await player.setRepeat(s.mode); await player.restore(queue.songs, at: first.at, position: first.position) }
        }
        await connect()
    }

    public func stop() { for w in work { w.cancel() }; loading?.cancel(); retry?.cancel(); device?.restore() }

    // MARK: Server

    /// Tries a server before it's saved. Returns the reason if it doesn't work.
    public func use(_ server: Server, secret: String?) async -> String? {
        do { _ = try await Client(server: server.address, credentials: server.credentials(secret)).ping() } catch { return Self.sentence(error) }
        if server.signIn != .none { secrets.set(secret, for: server) }
        let isOther = settings.server?.address != server.address
        change { $0.server = server }
        if isOther { await clearQueue(); playlists = []; marks = [:]; await marksFile.save(marks); catalogue = Catalogue() }
        await connect(secret: secret)
        return nil
    }

    public func connect(secret: String? = nil) async {
        guard let s = settings.server else { connection = .noServer; return }
        let c = Client(server: s.address, credentials: s.credentials(secret ?? (s.signIn == .none ? nil : secrets.secret(for: s))))
        client = c; source.set(c)
        await refresh()
    }

    /// Looks for new music and for the server itself.
    public func refresh(force: Bool = false) async {
        guard let client, !prefersOffline else { return }
        if connection != .connected { connection = .connecting }
        do {
            let new = try await catalogues.refresh(from: client, current: catalogue, force: force) { done, of in Task { @MainActor [weak self] in self?.progress = done < of ? (done, of) : nil } }
            if let new { catalogue = new }
            await readPlaylists(client)
            connection = .connected; progress = nil; network.set(reachable: true); retry?.cancel(); retry = nil
            await loadByItself()
        } catch {
            progress = nil
            switch error as? ClientError {
            case .signedOut, .notAllowed, .notSubsonic: connection = .refused(Self.sentence(error))
            case .cancelled: break
            default: connection = .unreachable(Self.sentence(error)); network.set(reachable: false); tryAgainLater()
            }
        }
        isOffline = network.state.kind == .none
    }

    private func readPlaylists(_ client: Client) async {
        guard let all = try? await client.playlists() else { return }
        var new: [SavedPlaylist] = []
        for p in all {
            let old = playlists.first { $0.id == p.id }
            if let old, old.changed == p.changed, p.changed != nil { new.append(old); continue }
            guard let full = try? await client.playlist(id: p.id) else { if let old { new.append(old) }; continue }
            new.append(SavedPlaylist(id: p.id, name: p.name, songIDs: full.songs.map(\.id), changed: p.changed))
        }
        playlists = new; await playlistsFile.save(new)
    }
    public func songs(_ p: SavedPlaylist) -> [Song] { p.songIDs.compactMap { catalogue.song($0) } }

    private static func sentence(_ e: Error) -> String { (e as? ClientError)?.sentence ?? e.localizedDescription }

    private func tryAgainLater() {
        guard retry == nil else { return }
        retry = Task { [weak self] in
            var wait = 5.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(wait)); wait = min(60, wait * 1.5)
                guard let self, let client = self.client, !Task.isCancelled else { return }
                if (try? await client.ping()) != nil { self.retry = nil; await self.refresh(); return }
            }
        }
    }

    public func setOffline(_ yes: Bool) async {
        prefersOffline = yes; network.set(offline: yes); isOffline = network.state.kind == .none
        if !yes { await refresh() }
    }

    private func networkChanged() {
        let was = isOffline
        isOffline = network.state.kind == .none
        store.throughput.forget()
        if was, !isOffline { Task { await refresh() } } else { Task { await loadByItself() } }
    }

    // MARK: Settings

    public func change(_ body: (inout Settings) -> Void) {
        var s = settings; body(&s)
        guard s != settings else { return }
        let limit = s.cacheLimit != settings.cacheLimit
        settings = s; shared.quality = s.quality
        if !s.matchesOutputRate { device?.restore() }
        Task { await settingsFile.save(s); if limit { await store.setLimit(s.cacheLimit); await countHere() }; await loadByItself() }
    }

    // MARK: Playing

    public var isPlaying: Bool { now.phase == .playing || now.phase == .waiting }
    public var currentSong: Song? { now.current.flatMap { catalogue.song($0.song.id) } }
    public var currentAlbum: Album? { now.current.flatMap { catalogue.album(ofSong: $0.song.id) } }

    /// Seconds into the song at a moment, for views that draw it.
    public func position(at t: ContinuousClock.Instant = .now) -> Double {
        guard now.phase == .playing else { return now.position }
        let c = (t - now.at).components
        let passed = Double(c.seconds) + Double(c.attoseconds) / 1e18, end = now.current?.song.duration ?? .infinity
        return min(end, now.position + passed)
    }

    public var soundPath: SoundPath? {
        guard let c = now.current, let r = now.rendition, let f = now.format else { return nil }
        return SoundPath(song: c.song, rendition: r, format: f, isLevelled: now.isLevelled, isHere: here[c.song.id] == r, output: output, network: network.state.kind)
    }

    /// Puts a record on and plays it, from its start or from a place in it. What it interrupts waits underneath.
    public func play(_ r: Record) async { await catchUp(); queue.play(r); await begin() }
    public func play(_ album: Album, from song: Song? = nil, position: Double = 0) async {
        await play(Record(.album(album.id), album.songs, at: song.flatMap { s in album.songs.firstIndex { $0.id == s.id } } ?? 0, position: position))
    }
    /// Goes on where the album was left.
    public func resume(_ album: Album) async {
        if let r = queue.records.first(where: { $0.albumID == album.id }) { return await lift(r.id) }
        let m = marks[album.id]
        await play(album, from: m.flatMap { m in album.songs.first { $0.id == m.songID } }, position: m?.position ?? 0)
    }
    /// Every song once, in no order.
    public func shuffle(_ songs: [Song], as title: String) async { await play(Record(.shuffle(title), songs.shuffled())) }
    public func playNext(_ r: Record) async { queue.playNext(r); await arrange() }
    public func playLater(_ r: Record) async { queue.playLater(r); await arrange() }
    /// Brings a waiting record to the top, or goes to a song of the playing one.
    public func lift(_ id: UUID, to item: UUID? = nil) async {
        if queue.records.first?.id == id { if let item { undo = nil; await player.jump(to: item) } else { await resume() }; return }
        await catchUp(); queue.lift(id, to: item); await begin()
    }
    public func remove(_ id: UUID) async {
        let isFirst = queue.records.first?.id == id, was = isPlaying
        queue.remove(id)
        if isFirst { await begin(); if !was { await pause() } } else { await arrange() }
    }
    public func move(_ id: UUID, before other: UUID?) async { queue.move(id, before: other); await arrange() }
    public func clearQueue() async { queue.clear(); undo = nil; await player.stop() }

    /// The place in the playing record as of now, before another one is put on top of it.
    private func catchUp() async { now = await player.snapshot; follow(now) }

    private func begin() async {
        undo = nil
        guard let first = queue.records.first else { return await player.stop() }
        system?.activate()
        await player.play(queue.songs, at: first.at, from: first.position)
    }
    private func arrange() async { if now.current == nil { await begin() } else { await player.arrange(queue.songs) } }

    public func toggle() async { system?.activate(); await player.toggle() }
    public func resume() async { system?.activate(); await player.resume() }
    public func pause() async { await player.pause() }
    public func next() async { undo = nil; await player.next() }
    public func previous() async { undo = nil; await player.previous() }
    public func seek(to s: Double) async { undo = now.current.map { ($0.id, position()) }; await player.seek(to: s) }

    /// Puts the needle down anywhere in the playing record.
    public func drop(at n: Int, position s: Double) async {
        guard let r = queue.records.first, r.items.indices.contains(n) else { return }
        let from = now.current.map { ($0.id, position()) }
        if r.items[n].id == now.current?.id { await player.seek(to: s) } else { await player.play(queue.songs, at: n, from: s) }
        undo = from
    }
    /// Back to where the needle was before it was moved.
    public func takeBack() async {
        guard let u = undo, let n = queue.records.first?.items.firstIndex(where: { $0.id == u.item }) else { return }
        await drop(at: n, position: u.position); undo = nil
    }
    public func setRepeat(_ m: Player.Repeat) async { await player.setRepeat(m) }

    /// Where the needle stands, waits or was lifted in an album. Nothing if it hasn't begun or was heard to its end.
    public func mark(_ a: Album) -> Mark? {
        if let r = queue.records.first(where: { $0.albumID == a.id }) { return r.isBegun || r.id == queue.records.first?.id ? Mark(songID: r.items[r.at].song.id, position: r.position) : nil }
        return marks[a.id].flatMap { m in a.songs.contains { $0.id == m.songID } ? m : nil }
    }

    /// Keeps the queue of records and the marks in step with what the player does by itself.
    private func follow(_ s: Player.Snapshot) {
        // A snapshot from before the last change says nothing about the queue as it is now.
        guard let c = s.current, s.items.map(\.id) == queue.songs.map(\.id) else { return }
        let first = queue.records.first?.id
        for r in queue.follow(c.id, s.position, loops: s.repeat == .all) where r.at == r.items.count - 1 { if let a = r.albumID { marks[a] = nil } }
        if let u = undo, !(queue.records.first?.items.contains { $0.id == u.item } ?? false) { undo = nil }
        if queue.records.first?.id != first { Task { await arrange() } }
        if let r = queue.records.first, let a = r.albumID {
            let isOver = s.phase == .stopped && r.at == r.items.count - 1
            marks[a] = isOver || r.elapsed < 10 ? nil : Mark(songID: c.song.id, position: s.position)
        }
        let copy = marks
        Task { await marksFile.save(copy) }
        if queue.records.count == 1, s.repeat == .off, s.phase == .playing, settings.goesOn, c.id == queue.records[0].items.last?.id, let a = something() {
            queue.playLater(Record(.album(a.id), a.songs)); Task { await arrange() }
        }
    }

    /// An album that hasn't been heard for long and can be played now.
    public func something() -> Album? {
        let waiting = Set(queue.records.compactMap(\.albumID))
        return neglectedAlbums().filter { a in !waiting.contains(a.id) && a.songs.allSatisfy(canPlay) }.prefix(12).randomElement()
    }

    private func received(_ s: Player.Snapshot) {
        let old = now
        now = s
        follow(s)
        if s.format != old.format, let f = s.format, settings.matchesOutputRate { device?.match(f.rate); output = device?.info }
        if s.phase == .stopped { device?.restore() }
        let session = Session(records: queue.saved, mode: s.repeat)
        Task { await sessionFile.save(session) }
        guard let system else { return }
        guard let song = currentSong, let album = currentAlbum, s.phase != .stopped else { return system.show(nil, cover: nil) }
        let info = SystemPlayer.Info(title: song.title, artist: song.artist ?? album.artist ?? "", album: album.name, duration: song.duration ?? 0, position: s.position,
                                     isPlaying: s.phase == .playing, index: s.index ?? 0, count: s.items.count, artworkID: album.coverArt)
        let small = album.coverArt.flatMap { covers.onDisk($0, .small) }
        system.show(info, cover: small)
        if old.current != s.current, let id = album.coverArt {
            Task { if let big = await covers.cover(id, .full, from: client), currentAlbum?.coverArt == id { system.show(info, cover: big) } }
        }
    }

    /// Writes a song into the history once half of it or four minutes were heard. Skipping past one doesn't count.
    private func remember(_ item: QueueItem, _ seconds: Double) {
        let length = item.song.duration
        guard seconds >= min(240, length / 2), let a = catalogue.album(ofSong: item.song.id) else { return }
        history.add(.init(songID: item.song.id, albumID: a.id, at: .now, isWhole: seconds > length * 0.9))
        let copy = history
        Task { await historyFile.save(copy) }
    }

    /// Albums that haven't been heard for longest, first those never played.
    public func neglectedAlbums() -> [Album] {
        let known = Dictionary(catalogue.albums.compactMap { a in a.played.map { (a.id, $0) } }) { a, _ in a }
        return history.neglected(catalogue.albums.map(\.id), known: known).compactMap { catalogue.album($0) }
    }

    public func recentAlbums(_ n: Int = 30) -> [Album] { history.recentAlbums(n).compactMap { catalogue.album($0) } }

    // MARK: On this device

    public func presence(_ s: Song) -> Presence {
        if let p = arriving[s.id] { return .arriving(p) }
        guard here[s.id] != nil else { return .away }
        return catalogue.album(ofSong: s.id).map { kept.contains($0.id) } == true ? .kept : .here
    }

    public func presence(_ a: Album) -> Presence {
        let n = a.songs.reduce(0) { $0 + (here[$1.id] != nil ? 1 : 0) }
        if n == a.songs.count, n > 0 { return kept.contains(a.id) ? .kept : .here }
        if kept.contains(a.id) { return .arriving((Double(n) + a.songs.reduce(0) { $0 + (arriving[$1.id] ?? 0) }) / Double(max(1, a.songs.count))) }
        return .away
    }

    /// Whether it would make a sound now.
    public func canPlay(_ s: Song) -> Bool { !isOffline || here[s.id] != nil }

    public func keep(_ a: Album) async { kept.insert(a.id); await saveKept(); await loadByItself() }
    public func release(_ a: Album) async {
        kept.remove(a.id); await saveKept()
        for s in a.songs { await store.release(s.id) }
        await countHere()
    }
    private func saveKept() async { await keptFile.save(kept.sorted()) }

    public func clearCache() async { await store.clearCache(); await countHere() }

    private func countHere() async {
        var h: [String: Rendition] = [:]
        for e in await store.all where e.isComplete && (h[e.song.id] == nil || e.rendition.isOriginal) { h[e.song.id] = e.rendition }
        here = h; space = await store.sizes()
    }

    private func received(_ c: MusicStore.Change) async {
        switch c {
        case .progress(let id, let f): arriving[id] = f < 1 ? f : nil
        case .changed(let id): arriving[id] = nil; here[id] = await store.available(id); space = await store.sizes()
        case .waiting: break
        }
    }

    /// Fetches kept albums and, on a network that costs nothing, the ones heard last. One song after the other, so the
    /// song that plays has the line to itself.
    private func loadByItself() async {
        loading?.cancel()
        let kind = network.state.kind
        guard kind == .open, !catalogue.isEmpty else { return }
        let plan = LoadPlan(catalogue: catalogue, kept: kept.sorted(), keepAs: settings.keepsOriginals ? .original : .transcoded(settings.quality.codec, kbps: 192), history: history,
                            here: here, room: settings.cacheLimit / 2, loadsRecent: settings.loadsRecent)
        loading = Task { [store] in
            for w in plan.songs {
                if Task.isCancelled { return }
                if w.isKept { try? await store!.keep(w.song, as: w.rendition) } else { try? await store!.prefetch(w.song, as: w.rendition) }
                while !Task.isCancelled, await store!.isFetching(w.song.id) { try? await Task.sleep(for: .milliseconds(100)) }
            }
        }
    }

    /// Writes everything that waits to be written. Called when the app goes to the background.
    public func flush() async {
        let s = await player.snapshot
        received(s)
        await sessionFile.save(Session(records: queue.saved, mode: s.repeat))
        await playlistsFile.flush(); await marksFile.save(marks); await marksFile.flush(); await sessionFile.flush(); await historyFile.flush(); await keptFile.flush(); await settingsFile.flush(); await store.flush()
    }
}
