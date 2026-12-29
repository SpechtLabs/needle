import Foundation
import Library
import Observation
import OpenSubsonic
import Playback
import Storage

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
    struct Session: Codable, Sendable { var songIDs: [String]; var index: Int; var position: Double; var mode: Player.Repeat }

    public private(set) var settings: Settings
    public private(set) var connection: Connection = .noServer
    public private(set) var catalogue = Catalogue()
    public private(set) var progress: (done: Int, of: Int)?
    public private(set) var history: History
    public private(set) var now = Player.Snapshot()
    public private(set) var output: OutputInfo?
    public private(set) var kept: Set<String>
    /// Copies on this device, by song.
    public private(set) var here: [String: Rendition] = [:]
    public private(set) var arriving: [String: Double] = [:]
    public private(set) var space: (kept: Int, cached: Int) = (0, 0)
    public private(set) var isOffline = false
    public private(set) var prefersOffline = false
    public private(set) var playlists: [Playlist] = []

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
    @ObservationIgnored private let sessionFile: Keeper<Session>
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
            let items = s.songIDs.compactMap { id in catalogue.song(id).map { item($0) } }
            if !items.isEmpty { await player.restore(items, at: min(s.index, items.count - 1), position: s.position); await player.setRepeat(s.mode) }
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
        if isOther { await player.stop(); catalogue = Catalogue() }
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
            playlists = (try? await client.playlists()) ?? playlists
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
        return SoundPath(song: c.song, rendition: r, format: f, isLevelled: now.isLevelled, isHere: here[c.song.id] == r, output: output)
    }

    private func item(_ s: Song) -> QueueItem { QueueItem(s.ref) }

    public func play(_ album: Album, from song: Song? = nil) async { await play(album.songs, at: song.flatMap { s in album.songs.firstIndex { $0.id == s.id } } ?? 0) }
    public func play(_ songs: [Song], at i: Int = 0) async { system?.activate(); await player.play(songs.map(item), at: i) }
    /// Every song once, in no order.
    public func shuffle(_ songs: [Song]) async { await play(songs.shuffled()) }
    public func playNext(_ songs: [Song]) async { system?.activate(); await player.insertNext(songs.map(item)) }
    public func playLast(_ songs: [Song]) async { system?.activate(); await player.append(songs.map(item)) }
    public func toggle() async { system?.activate(); await player.toggle() }
    public func resume() async { system?.activate(); await player.resume() }
    public func pause() async { await player.pause() }
    public func next() async { await player.next() }
    public func previous() async { await player.previous() }
    public func seek(to s: Double) async { await player.seek(to: s) }
    public func jump(to id: UUID) async { await player.jump(to: id) }
    public func removeFromQueue(_ ids: Set<UUID>) async { await player.remove(ids) }
    public func reorderQueue(_ ids: [UUID]) async { await player.reorder(ids) }
    public func setRepeat(_ m: Player.Repeat) async { await player.setRepeat(m) }
    public func clearQueue() async { await player.stop() }

    private func received(_ s: Player.Snapshot) {
        let old = now
        now = s
        if s.format != old.format, let f = s.format, settings.matchesOutputRate { device?.match(f.rate); output = device?.info }
        if s.phase == .stopped { device?.restore() }
        Task { await sessionFile.save(Session(songIDs: s.items.map(\.song.id), index: s.index ?? 0, position: s.position, mode: s.repeat)) }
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
        await sessionFile.save(Session(songIDs: s.items.map(\.song.id), index: s.index ?? 0, position: s.position, mode: s.repeat))
        await sessionFile.flush(); await historyFile.flush(); await keptFile.flush(); await settingsFile.flush(); await store.flush()
    }
}
