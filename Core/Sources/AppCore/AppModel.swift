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
        var isUnreachable: Bool { if case .unreachable = self { true } else { false } }
    }

    /// What a song or album looks like in a list.
    /// `here` came with playing and may leave again; `kept` was asked for and stays. `waiting` was asked for and isn't on its way yet.
    public enum Presence: Equatable, Sendable { case away, waiting, arriving(Double), here, kept }

    /// What survives a restart of the app.
    struct Session: Codable, Sendable { var queue: PlayQueue.Saved; var position: Double; var mode: Player.Repeat }

    public private(set) var settings: Settings
    public private(set) var connection: Connection = .noServer
    public private(set) var catalogue = Catalogue() { didSet { findKept(); tell() } }
    public private(set) var progress: (done: Int, of: Int)?
    public private(set) var history: History
    /// What plays: here, or on the device that's controlled from here.
    public var now: Player.Snapshot { far?.now ?? ownNow }
    private(set) var ownNow = Player.Snapshot() { didSet { if isNews(since: oldValue) { tell() } } }
    /// The current song, the ones added by hand, and the rest of the playlist or album.
    public private(set) var queue: PlayQueue { get { far?.queue ?? ownQueue } set { if far != nil { far?.queue = newValue } else { ownQueue = newValue } } }
    var ownQueue = PlayQueue() { didSet { if ownQueue != oldValue { tell() } } }
    var far: Far?
    /// needle on other devices of this account, wherever it's open.
    public internal(set) var devices: [Device] = []
    /// Whether the server lets devices find each other.
    public internal(set) var isLinked = false
    /// Something to say that nobody here asked for.
    public internal(set) var notice: Notice?
    @ObservationIgnored var talk = Talk()
    @ObservationIgnored let link: Link
    /// Who's signed in on the server. Empty when it doesn't say.
    @ObservationIgnored var account: String?
    @ObservationIgnored var liveHeader: String?
    /// Playlists and albums that were put on, last one first.
    public private(set) var recent: [QueueSource] = []
    /// Favorites. They are the server's stars; a change shows at once and is sent when the server can be reached.
    public internal(set) var hearts = Hearts() { didSet { if hearts != oldValue { findKept() } } }
    /// What somebody might want to hear next, worked out on this device.
    public internal(set) var picks = Taste.Picks()
    /// What they were made from, to notice when that changed.
    @ObservationIgnored var picked: Int?
    /// Every play the server knows of, from all devices. Nil if it doesn't tell.
    @ObservationIgnored var heard: [ServerPlay]?
    @ObservationIgnored let heardFile: Keeper<[ServerPlay]?>
    @ObservationIgnored var readAt: ContinuousClock.Instant?
    @ObservationIgnored var sendingMarks: Task<Void, Never>?
    @ObservationIgnored var syncingMarks: Task<Void, Never>?
    @ObservationIgnored var marksAgain = false
    @ObservationIgnored let heartsFile: Keeper<Hearts>
    /// Ratings and plays the server hasn't confirmed.
    var outbox = Outbox()
    @ObservationIgnored let outboxFile: Keeper<Outbox>
    @ObservationIgnored let picksFile: Keeper<Picked?>
    @ObservationIgnored var sounds: Sounds?
    @ObservationIgnored let soundsFile: Keeper<Sounds?>
    /// When the server last failed to say what sounds alike.
    @ObservationIgnored var unheardAt: ContinuousClock.Instant?
    @ObservationIgnored var listening: Task<Void, Never>?
    public private(set) var output: OutputInfo?
    /// What stays on this device: "album:…", "playlist:…" and "songs:…".
    public private(set) var kept: Set<String> { didSet { findKept() } }
    /// The songs that makes, whether they've arrived or not.
    public private(set) var keptSongs: Set<String> = []
    @ObservationIgnored private var lettingGo: Task<Void, Never>?
    /// Whether the network costs nothing. Downloads wait for one that does.
    public private(set) var isFree = true
    /// Copies on this device, by song.
    public private(set) var here: [String: Rendition] = [:]
    public private(set) var arriving: [String: Double] = [:]
    public private(set) var space: (kept: Int, cached: Int) = (0, 0)
    public private(set) var isOffline = false
    public private(set) var prefersOffline = false
    /// A song somebody listens into. The music waits, and the queue doesn't know about it.
    public private(set) var preview: Preview?
    /// Songs a model suggests for the open playlist, or what became of asking.
    public internal(set) var suggesting: Suggesting?
    @ObservationIgnored var suggestionRun: UUID?
    /// Playlists from a description, by a model the server asks.
    public let composer: Composer
    /// What can be taken back, the last change at the end.
    public internal(set) var steps: [Step] = []
    /// All of them, also deleted ones the server hasn't heard of yet.
    var allPlaylists: [SavedPlaylist] = [] { didSet { findKept() } }
    /// Who shares what with whom.
    public internal(set) var shares = Shares() { didSet { if shares != oldValue { theirs = shares.theirs.map { SavedPlaylist($0) }; findKept() } } }
    /// Playlists other people share with this account. They're changed through needle's server and never only here.
    public private(set) var theirs: [SavedPlaylist] = []
    @ObservationIgnored let sharesFile: Keeper<Shares>
    @ObservationIgnored var sharing: Task<Bool, Never>?
    @ObservationIgnored var sharesAsked = 0
    /// Without what was changed here since.
    @ObservationIgnored var sharesSaid: Shares?

    public let covers: CoverStore
    public let network: NetworkWatch
    @ObservationIgnored public private(set) var client: Client?
    @ObservationIgnored private(set) var store: MusicStore!
    @ObservationIgnored private(set) var player: Player!
    @ObservationIgnored private var system: SystemPlayer?
    @ObservationIgnored var report: SystemReport?
    @ObservationIgnored private let source: Source
    @ObservationIgnored private let device: OutputDevice?
    @ObservationIgnored private let sound: AudioOutput
    /// What the Mac can play on.
    public private(set) var outputs: [OutputChoice] = []
    /// The one picked for needle alone.
    public private(set) var chosenOutput: String?
    @ObservationIgnored private var beforeMute = 1.0
    @ObservationIgnored let secrets: SecretStore
    @ObservationIgnored private let catalogues: CatalogueStore
    @ObservationIgnored private let settingsFile: Keeper<Settings>
    @ObservationIgnored private let historyFile: Keeper<History>
    @ObservationIgnored private let keptFile: Keeper<[String]>
    @ObservationIgnored let playlistsFile: Keeper<[SavedPlaylist]>
    @ObservationIgnored private let sessionFile: Keeper<Session>
    @ObservationIgnored let access: Client.Access
    /// For kept songs: transfers the system carries on without the app. Without them needle fetches them itself.
    @ObservationIgnored private let transfers: URLSessionConfiguration?
    @ObservationIgnored var syncing: Task<Void, Never>?
    /// Counts the times the queue was told to go somewhere. The player's snapshots say which one they know.
    @ObservationIgnored private var requests = 0
    @ObservationIgnored var syncsAgain = false
    @ObservationIgnored var sending: Task<Void, Never>?
    @ObservationIgnored private let recentFile: Keeper<[QueueSource]>
    @ObservationIgnored private let shared: Shared
    @ObservationIgnored private var work: [Task<Void, Never>] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var refreshes = 0
    @ObservationIgnored private var looked: ContinuousClock.Instant?
    @ObservationIgnored private var savingVolume: Task<Void, Never>?

    @ObservationIgnored private var interrupted: (position: Double, wasPlaying: Bool, mode: Player.Repeat)?
    @ObservationIgnored private var previewed: Set<UUID> = []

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
    /// device is left alone; tests and demos run like that. Without `access` nothing on the server can be changed.
    public init(folder: URL, output: AudioOutput = RendererOutput(), network: NetworkWatch = NetworkWatch(), secrets: SecretStore = Keychain(), system wantsSystem: Bool = true, access: Client.Access = .readOnly, transfers: URLSessionConfiguration? = nil, name: String? = nil) throws {
        self.access = access; self.transfers = transfers
        settingsFile = Keeper(folder.appending(path: "settings.json")); historyFile = Keeper(folder.appending(path: "history.json"))
        keptFile = Keeper(folder.appending(path: "kept.json")); sessionFile = Keeper(folder.appending(path: "session.json"))
        playlistsFile = Keeper(folder.appending(path: "playlists.json")); allPlaylists = playlistsFile.load() ?? []
        sharesFile = Keeper(folder.appending(path: "shares.json")); let known = sharesFile.load() ?? Shares(); shares = known; sharesSaid = known; theirs = known.theirs.map { SavedPlaylist($0) }
        recentFile = Keeper(folder.appending(path: "recent.json")); recent = recentFile.load() ?? []
        heartsFile = Keeper(folder.appending(path: "hearts.json")); hearts = heartsFile.load() ?? Hearts()
        outboxFile = Keeper(folder.appending(path: "outbox.json")); outbox = outboxFile.load() ?? Outbox()
        picksFile = Keeper(folder.appending(path: "picks.json")); if let p = picksFile.load() ?? nil { picks = p.picks }
        soundsFile = Keeper(folder.appending(path: "sounds.json")); sounds = soundsFile.load() ?? nil
        heardFile = Keeper(folder.appending(path: "heard.json")); heard = heardFile.load() ?? nil
        // Kept, so that a device that was away for a moment is the same one when it's back.
        let names = Keeper<String>(folder.appending(path: "device.json")), id = names.load() ?? UUID().uuidString.lowercased()
        Task { await names.save(id) }
        var this = Device.this(id: id); if let name { this.name = name }
        link = Link(this)
        let s = settingsFile.load() ?? Settings()
        settings = s; history = historyFile.load() ?? History(); kept = Set(keptFile.load() ?? [])
        self.network = network; self.secrets = secrets
        source = Source(); shared = Shared(s.quality)
        catalogues = try CatalogueStore(folder: folder); covers = try CoverStore(folder: folder.appending(path: "covers"))
        device = wantsSystem ? OutputDevice() : nil
        sound = output; composer = Composer(folder: folder)
        #if os(macOS)
        output.volume = Self.gain(s.volume)
        #endif
        let music = try MusicStore(folder: folder.appending(path: "music"), source: source, limit: s.cacheLimit)
        store = music
        let shared = shared
        player = Player(store: music, output: output, policy: .init(quality: { shared.quality }, network: { network.state }))
        composer.model = self
        link.onNews = { [weak self] in self?.heard($0) }; link.onBeat = { [weak self] in self?.tell() }
        if wantsSystem { system = SystemPlayer(self); report = SystemReport(read: { [weak self] in self?.forSystem }) { [weak self] in self?.system?.show($0) } }
    }

    /// The queue is back from disk, so a press on play means something. The server may still be on its way.
    public private(set) var isRestored = false

    /// Reads what's on disk, brings back the queue, then talks to the server. The first two don't wait for the third.
    public func start() async {
        catalogue = await catalogues.load()
        if let transfers { try? await store.useCourier(transfers) }
        await countHere()
        outputChanged()
        device?.watch { [weak self] in Task { @MainActor in self?.outputChanged() } }
        network.onChange { [weak self] in Task { @MainActor in self?.networkChanged() } }
        work.append(Task { [weak self, player] in for await s in await player!.snapshots() { guard let self else { return }; self.received(s) } })
        work.append(Task { [weak self, store] in for await c in await store!.changes() { guard let self else { return }; await self.received(c) } })
        await player.setOnHeard { [weak self] item, seconds in Task { @MainActor in if let self, !self.previewed.contains(item.id) { self.remember(item, seconds) } } }
        if let s = sessionFile.load() {
            ownQueue = PlayQueue(s.queue) { catalogue.song($0) }
            if let c = ownQueue.current { await player.setRepeat(s.mode); await player.restore(ownQueue.items, at: ownQueue.index, position: c.songID == s.queue.current?.song ? s.position : 0) }
        }
        isRestored = true
        await connect()
        await pick()
    }

    public func stop() { for w in work { w.cancel() }; loading?.cancel(); retry?.cancel(); sending?.cancel(); sendingMarks?.cancel(); syncingMarks?.cancel(); listening?.cancel(); watching?.cancel(); link.hangUp(); device?.restore() }

    // MARK: Server

    /// Tries a server before it's saved. Returns the reason if it doesn't work.
    public func use(_ server: Server, secret: String?) async -> String? {
        do { _ = try await Client(server: server.address, credentials: server.credentials(secret)).ping() } catch { return Self.sentence(error) }
        if server.signIn != .none { secrets.set(secret, for: server) }
        let isOther = settings.server?.address != server.address || settings.server?.user != server.user
        change { $0.server = server }
        if isOther {
            // What's on its way still belongs to the old one.
            controlHere(); devices = []; client = nil; syncing?.cancel(); await syncing?.value; syncingMarks?.cancel(); await syncingMarks?.value
            composer.forget(); await clearQueue(); await forgetShares(); allPlaylists = []; steps = []; await playlistsFile.save([]); recent = []; kept = []; hearts = Hearts(); outbox = Outbox(); await outboxFile.save(outbox); picks = .init(); picked = nil; heard = nil; readAt = nil; await heardFile.save(nil); await picksFile.save(nil); sounds = nil; await soundsFile.save(nil); await heartsFile.save(hearts); await recentFile.save([]); await saveKept(); catalogue = Catalogue(); await store.bring([])
        }
        await connect(secret: secret)
        return nil
    }

    /// The server is there and doesn't take the password any more. Stays until it lets needle in again.
    public private(set) var isLockedOut = false

    public func connect(secret: String? = nil) async {
        guard let s = settings.server else { connection = .noServer; return }
        let c = Client(server: s.address, credentials: s.credentials(secret ?? (s.signIn == .none ? nil : secrets.secret(for: s))), access: access)
        client = c; source.set(c); account = nil
        // One token for as long as needle runs. The server remembers that it fits.
        liveHeader = s.credentials(secret ?? (s.signIn == .none ? nil : secrets.secret(for: s))).header
        if talk.wasActive { linkUp(true) }
        await refresh()
    }

    /// Asks the server at once and then again and again, so that what another device changed shows up by itself. Nil stops
    /// it: a phone in a pocket has nobody to show it to.
    public func watch(every pause: Duration?) {
        let before = watching
        before?.cancel()
        linkUp(pause != nil)
        guard let pause else { watching = nil; return }
        watching = Task { [weak self] in
            await before?.value
            var isBack = true
            while !Task.isCancelled {
                await self?.look(isBack: isBack); isBack = false
                try? await Task.sleep(for: pause)
            }
        }
    }

    /// A server that doesn't answer is asked at once when somebody comes back; in between `tryAgainLater` does that.
    private func look(isBack: Bool) async {
        guard isRestored, refreshes == 0, connection == .connected || isBack && connection.isUnreachable else { return }
        if isBack, connection == .connected, let looked, .now - looked < .seconds(5) { return }
        await refresh(isQuiet: true)
    }

    /// Looks for new music and for the server itself. A quiet look shows only what it finds and leaves the rest alone.
    public func refresh(force: Bool = false, isQuiet: Bool = false) async {
        guard let client, !prefersOffline else { return }
        refreshes += 1; defer { refreshes -= 1 }
        let wasConnected = connection == .connected, lists = allPlaylists, loved = hearts, had = theirs
        if !wasConnected, !isQuiet { connection = .connecting }
        let rated = outbox.rated
        do {
            let new = try await catalogues.refresh(from: client, current: catalogue, force: force, isQuiet: isQuiet) { done, of in
                if !isQuiet { Task { @MainActor [weak self] in self?.progress = done < of ? (done, of) : nil } }
            }
            // Somebody chose another server in the meantime.
            guard client === self.client else { return }
            // It has every rating that was on the server before it was read.
            if let new { catalogue = new; if outbox.served == nil { for (id, stars) in rated where outbox.rated[id] == stars { outbox.rated[id] = nil } } }
            let given = Task { await syncShares() }
            await syncPlaylists(); await syncMarks(); if force { readAt = nil }; await readShared()
            guard client === self.client else { return }
            looked = .now
            if isQuiet, wasConnected, connection == .connected {
                await given.value
                if new != nil || lists != allPlaylists || had != theirs || loved != hearts { await loadByItself() }
                Task { await composer.look() }
                await pick()
                return
            }
            connection = .connected; isLockedOut = false; progress = nil; network.set(reachable: true); retry?.cancel(); retry = nil
            await loadByItself()
        } catch {
            guard client === self.client else { return }
            // Stopped because the app went away. That says nothing about the server.
            if isQuiet, Task.isCancelled { return }
            progress = nil
            if case .signedOut? = error as? ClientError { isLockedOut = true }
            switch error as? ClientError {
            case .signedOut, .notAllowed, .notSubsonic: connection = .refused(Self.sentence(error))
            case .cancelled: break
            default: connection = .unreachable(Self.sentence(error)); network.set(reachable: false); tryAgainLater()
            }
        }
        isOffline = network.state.kind == .none
        Task { await composer.look() }
        await pick()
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

    // MARK: Loudness and output

    public var volume: Double { far != nil ? far?.volume ?? 1 : settings.volume }
    /// Ears hear steps in level, not in amplitude, so half the slider is an eighth of the amplitude.
    static func gain(_ v: Double) -> Float { Float(v * v * v) }

    public func setVolume(_ v: Double) {
        let v = min(1, max(0, v))
        if v == 0, volume > 0 { beforeMute = volume }
        guard far != nil else { return setVolumeHere(v) }
        far?.volume = v; talk.louder?.cancel()
        talk.louder = Task { try? await Task.sleep(for: .milliseconds(80)); if !Task.isCancelled { ask(.init(do: "volume", volume: v)) } }
    }
    func setVolumeHere(_ v: Double) {
        let v = min(1, max(0, v))
        sound.volume = Self.gain(v)
        settings.volume = v; tell()
        savingVolume?.cancel()
        savingVolume = Task { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { await settingsFile.save(settings) } }
    }
    public func toggleMute() { setVolume(volume == 0 ? beforeMute : 0) }

    public func chooseOutput(_ id: String?) {
        #if os(macOS)
        device?.chosen = id
        #endif
        chosenOutput = id; sound.route(to: id); output = device?.info
        if ownIsPlaying, settings.matchesOutputRate, let f = ownNow.format { device?.match(f.rate) }
    }

    private func outputChanged() {
        #if os(macOS)
        outputs = device?.all ?? []
        // The picked device was unplugged: back to what the Mac uses.
        if let c = chosenOutput, !outputs.contains(where: { $0.id == c }) { chooseOutput(nil) }
        #endif
        output = device?.info
    }

    // MARK: Playing

    public var isPlaying: Bool { now.phase == .playing || now.phase == .waiting }
    public var ownIsPlaying: Bool { ownNow.phase == .playing || ownNow.phase == .waiting }
    public var currentSong: Song? { now.current.flatMap { catalogue.song($0.song.id) } }
    public var currentAlbum: Album? { now.current.flatMap { catalogue.album(ofSong: $0.song.id) } }
    /// What's on this device, whatever is controlled from it.
    public var ownSource: QueueSource? { ownQueue.source }
    /// Nil for a song that was added by hand.
    public var ownFrom: QueueSource? { ownQueue.current?.isAdded == true ? nil : ownQueue.source }
    public var ownSong: Song? { ownNow.current.flatMap { catalogue.song($0.song.id) } }
    public var ownAlbum: Album? { ownNow.current.flatMap { catalogue.album(ofSong: $0.song.id) } }

    /// Seconds into the song at a moment, for views that draw it.
    public func position(at t: ContinuousClock.Instant = .now) -> Double { Self.position(now, t) }
    func ownPosition() -> Double { Self.position(ownNow, .now) }
    private static func position(_ now: Player.Snapshot, _ t: ContinuousClock.Instant) -> Double {
        guard now.phase == .playing else { return now.position }
        let c = (t - now.at).components
        let passed = Double(c.seconds) + Double(c.attoseconds) / 1e18, end = now.current?.song.duration ?? .infinity
        return min(end, now.position + passed)
    }

    public var soundPath: SoundPath? {
        // The other device doesn't say how it gets there.
        guard far == nil, let c = now.current, let r = now.rendition, let f = now.format else { return nil }
        return SoundPath(song: c.song, rendition: r, format: f, isLevelled: now.isLevelled, isHere: here[c.song.id] == r, output: output, network: network.state.kind, volume: volume)
    }

    /// Puts something on, starting at one of its songs. Songs that were added by hand stay in front of the rest.
    public func play(_ source: QueueSource, _ songs: [Song], at i: Int = 0) async {
        guard songs.indices.contains(i) else { return }
        step("Play", isPlay: true); queue.play(source, songs.map(\.ref), at: i); note(source); await begin()
    }
    public func shuffle(_ source: QueueSource, _ songs: [Song]) async {
        guard !songs.isEmpty else { return }
        step("Shuffle", isPlay: true); queue.shuffle(source, songs.map(\.ref)); note(source); await begin()
    }
    /// One song from a search or a list that isn't a playlist or an album. Afterwards the queue goes on as it was.
    public func playNow(_ song: Song) async { step("Play", isPlay: true); queue.playNow(song.ref); await begin() }
    public func play(_ a: Album, from song: Song? = nil) async { await play(QueueSource(.album, id: a.id, title: a.name), a.songs, at: song.flatMap { s in a.songs.firstIndex { $0.id == s.id } } ?? 0) }

    /// Right after the current song, in front of everything added before.
    public func playNext(_ songs: [Song]) async { await add("Play Next") { $0.playNext(songs.map(\.ref)) } }
    /// After everything added before, in front of the rest of the playlist or album.
    public func addToQueue(_ songs: [Song]) async { await add("Add to Queue") { $0.addToQueue(songs.map(\.ref)) } }
    private func add(_ name: String, _ body: (inout PlayQueue) -> Void) async {
        let wasEmpty = queue.isEmpty
        step(name); body(&queue)
        // Adding never makes a sound by itself: the first song waits at its start.
        if !wasEmpty { await arrange() } else if far != nil { changeThere { $0.phase = .paused; $0.run(from: 0) }; putOnThere() } else if preview == nil { await player.restore(queue.items, at: queue.index, position: 0) }
    }

    public func jump(to id: UUID) async { let old = queue; if queue.go(to: id) { step("Play", isPlay: true, old); await begin() } }
    public func removeFromQueue(_ ids: Set<UUID>) async { step("Remove"); queue.remove(ids); await arrange() }
    public func moveInQueue(_ ids: [UUID], toAdded: Bool, before other: UUID?) async { reorder(ids, toAdded, other); await arrange() }
    /// The same for a list that is being reordered: its songs must have moved when this returns.
    public func moveInQueueNow(_ ids: [UUID], toAdded: Bool, before other: UUID?) { reorder(ids, toAdded, other); Task { await arrange() } }
    private func reorder(_ ids: [UUID], _ toAdded: Bool, _ other: UUID?) { step("Move"); queue.move(ids, toAdded: toAdded, before: other) }
    public func clearAdded() async { guard !queue.added.isEmpty else { return }; step("Clear Queue"); queue.clearAdded(); await arrange() }
    public func setShuffled(_ on: Bool) async { queue.setShuffled(on); await arrange() }
    public func clearQueue() async {
        if far != nil { queue.clear(); steps.removeAll { $0.isQueue }; return await begin() }
        queue.clear(); steps.removeAll { $0.isQueue }; preview = nil; interrupted = nil; await player.stop()
    }

    private func begin() async {
        if far != nil { changeThere { $0.phase = $0.queue.isEmpty ? .stopped : .playing; $0.run(from: 0) }; return putOnThere() }
        await beginHere(at: 0, playing: true)
    }
    func beginHere(at seconds: Double, playing: Bool) async {
        let queue = ownQueue
        guard !queue.isEmpty else { return await player.stop() }
        requests += 1; let mine = requests
        if let i = interrupted { interrupted = nil; preview = nil; await player.setRepeat(i.mode) }
        guard playing else { return await player.restore(queue.items, at: queue.index, position: seconds, request: mine) }
        system?.activate()
        await player.play(queue.items, at: queue.index, from: seconds, request: mine)
    }
    private func arrange() async { if far != nil { arrangeThere() } else { await arrangeHere() } }
    /// What was put on is a list that has changed since.
    func follow(_ songs: [String], as source: QueueSource) async { queue.follow(source, songs.compactMap { catalogue.song($0)?.ref }); await arrange() }
    func arrangeHere() async { if preview == nil { await player.arrange(ownQueue.items) } }
    /// The player's news are on their way. Whoever asked for something gets them with the answer.
    func settle() async { received(await player.snapshot) }
    func forget(_ playlist: String) {
        recent.removeAll { $0.kind == .playlist && $0.id == playlist }
        Task { await recentFile.save(recent) }
    }
    func note(_ s: QueueSource) {
        guard s.kind == .playlist || s.kind == .album else { return }
        recent.removeAll { $0.kind == s.kind && $0.id == s.id }; recent.insert(s, at: 0); recent = Array(recent.prefix(30))
        Task { await recentFile.save(recent) }
    }

    // While somebody listens into a song, every control first goes back to the music.
    /// Whether this is what was put on, playing or not. Titles may have changed since.
    public func isOn(_ s: QueueSource) -> Bool { queue.current != nil && queue.source?.kind == s.kind && queue.source?.id == s.id }
    public func plays(_ s: QueueSource) -> Bool { isOn(s) && isPlaying }
    /// What the large button of a page does: puts it on, and once it's on, pauses it and goes on where it was.
    public func playOrPause(_ s: QueueSource, _ songs: [Song]) async { if isOn(s) { await toggle() } else { await play(s, songs) } }
    public func toggle() async { if far != nil { return isPlaying ? await pause() : await resume() }; system?.activate(); if preview != nil { await stopListening(playing: true) } else { await player.toggle() } }
    public func resume() async {
        guard far != nil else { return await resumeHere() }
        guard !queue.isEmpty else { return }
        changeThere { $0.phase = .playing }; ask(.init(do: "resume"))
    }
    public func pause() async {
        guard far != nil else { return await pauseHere() }
        changeThere { $0.phase = $0.queue.isEmpty ? .stopped : .paused }; ask(.init(do: "pause"))
    }
    func resumeHere() async { system?.activate(); await stopListening(playing: true); await player.resume() }
    func pauseHere() async { await stopListening(playing: false); await player.pause() }
    public func next() async {
        if far != nil {
            if let n = queue.upcoming.first { queue.go(to: n.id); changeThere { $0.run(from: 0) } }
            return ask(.init(do: "next"))
        }
        await stopListening(); await player.next()
    }
    public func previous() async {
        if far != nil {
            if position() <= 3, let p = queue.played.last { queue.go(to: p.id) }
            changeThere { $0.run(from: 0) }
            return ask(.init(do: "previous"))
        }
        await stopListening(); await player.previous()
    }
    public func seek(to s: Double) async {
        if far != nil { changeThere { $0.run(from: max(0, s)) }; return ask(.init(do: "seek", position: max(0, s))) }
        await player.seek(to: s)
    }
    public func setRepeat(_ m: Player.Repeat) async {
        if far != nil { far?.mode = m; return ask(.init(do: "repeat", repeat: Wire.mode(m))) }
        await stopListening(); await player.setRepeat(m)
    }

    // MARK: Listening into a song

    public struct Preview: Equatable, Sendable { public var song: Song; var id: UUID; public var now = Player.Snapshot() }

    /// Plays a song from its middle while the music waits. Queue, history and lock screen don't change.
    public func listen(to song: Song) async {
        if preview == nil {
            interrupted = (ownPosition(), ownIsPlaying, ownNow.repeat)
            ownNow.position = ownPosition(); ownNow.at = .now
            if ownNow.phase != .stopped { ownNow.phase = .paused }
        }
        let item = QueueItem(song.ref)
        preview = Preview(song: song, id: item.id); previewed.insert(item.id)
        system?.activate()
        await player.setRepeat(.off)
        await player.play([item], from: (song.duration ?? 0) / 2)
    }
    /// Goes back to the second at which the music was interrupted.
    public func stopListening(playing: Bool? = nil) async {
        guard preview != nil, let i = interrupted else { return }
        preview = nil; interrupted = nil
        await player.setRepeat(i.mode)
        guard !ownQueue.isEmpty else { return await player.stop() }
        await player.restore(ownQueue.items, at: ownQueue.index, position: i.position)
        if playing ?? i.wasPlaying { await player.resume() }
    }

    // MARK: Taking back

    /// A change that can be taken back.
    public struct Step: Sendable {
        enum What: Sendable {
            case queue(PlayQueue, position: Double, wasPlaying: Bool, isPlay: Bool)
            case playlist(String, before: Songs, after: Songs)
            case theirs(String, added: [String], removed: [String])
            case draft(Draft)
        }
        struct Songs: Sendable, Equatable { var name: String, ids: [String], comment: String? }
        public let name: String
        let what: What
        var isQueue: Bool { if case .queue = what { true } else { false } }
        var draft: Draft? { if case .draft(let d) = what { d } else { nil } }
    }
    func step(_ name: String, draft: Draft) { steps.append(Step(name: name, what: .draft(draft))); if steps.count > 50 { steps.removeFirst() } }
    private func step(_ name: String, isPlay: Bool = false, _ old: PlayQueue? = nil) {
        let q = old ?? queue, interrupted = far == nil ? interrupted : nil
        steps.append(Step(name: name, what: .queue(q, position: interrupted?.position ?? position(), wasPlaying: interrupted?.wasPlaying ?? isPlaying, isPlay: isPlay)))
        if steps.count > 50 { steps.removeFirst() }
    }

    /// Takes back the last change. After a Play, the interrupted song goes on at the second it was cut off.
    public func undo() async {
        guard let s = steps.popLast() else { return }
        switch s.what {
        case .playlist(let id, let before, let after): restore(id, before, after)
        case .theirs(let id, let added, let removed): undoTheirs(id, added: added, removed: removed)
        case .draft(let d): composer.bringBack(d)
        case .queue(let old, let position, let wasPlaying, let isPlay):
            guard isPlay || old.isEmpty else { queue.bringBack(old); return await arrange() }
            queue = old
            if far != nil { changeThere { $0.phase = old.isEmpty ? .stopped : wasPlaying ? .playing : .paused; $0.run(from: position) }; return putOnThere() }
            requests += 1; let mine = requests
            if let i = interrupted { interrupted = nil; preview = nil; await player.setRepeat(i.mode) }
            guard !old.isEmpty else { return await player.stop() }
            await player.restore(old.items, at: old.index, position: position, request: mine)
            if wasPlaying { await player.resume() }
        }
    }

    /// Keeps the queue in step with the player when it goes on by itself.
    private func follow(_ s: Player.Snapshot) {
        // A snapshot from before the last change says nothing about the queue as it is now.
        guard s.request == requests, let c = s.current, c.id != ownQueue.current?.id, s.items.map(\.id) == ownQueue.items.map(\.id) else { return }
        if s.repeat == .all, ownQueue.upcoming.isEmpty, c.id == ownQueue.played.first?.id { ownQueue.startOver(at: c.id) } else { ownQueue.go(to: c.id) }
        Task { await arrangeHere() }
    }

    /// The songs behind a playlist or an album, as they are now.
    public func songs(_ s: QueueSource) -> [Song] {
        switch s.kind {
        case .playlist: list(s.id).map(songs) ?? []
        case .album: catalogue.album(s.id)?.songs ?? []
        case .artist: catalogue.artists.first { $0.id == s.id }.map { catalogue.albums(by: $0).flatMap(\.songs) } ?? []
        case .songs: s.id == "favorites" ? lovedSongs : s.id == "downloaded" ? keptWholes.flatMap(songs).once() + keptSingles : catalogue.song(s.id).map { [$0] } ?? []
        }
    }

    /// Whether the others have to hear about it. That time passes, they know.
    private func isNews(since old: Player.Snapshot) -> Bool {
        let n = ownNow
        return n.phase != old.phase || n.repeat != old.repeat || n.current?.id != old.current?.id || abs(Self.position(old, n.at) - n.position) > 1
    }

    func received(_ s: Player.Snapshot) {
        if let p = preview {
            if s.phase == .stopped, p.now.phase != .stopped { Task { await stopListening() } } else if s.current?.id == p.id { preview?.now = s }
            return
        }
        // Late news about a song that was only listened into.
        if s.items.contains(where: { previewed.contains($0.id) }) { return }
        let old = ownNow
        ownNow = s
        follow(s)
        if s.format != old.format, let f = s.format, settings.matchesOutputRate { device?.match(f.rate); output = device?.info }
        if s.phase == .stopped { device?.restore() }
        let session = Session(queue: ownQueue.saved, position: s.position, mode: s.repeat)
        Task { await sessionFile.save(session) }
        if let system, let id = ownAlbum?.coverArt, s.phase != .stopped {
            if !system.hasCover(for: id), let small = covers.onDisk(id, .small) { system.setCover(small, for: id) }
            if old.current != s.current {
                Task { if let big = await covers.cover(id, .full, from: client), ownAlbum?.coverArt == id { system.setCover(big, for: id); if preview == nil { report?.again() } } }
            }
        }
        report?.changed()
    }

    /// What the lock screen, a car or headphones should show at this moment.
    var forSystem: (SystemReport.Info, SystemReport.Motion)? {
        // Nothing sounds here. A key for play and pause means the music that's controlled from here.
        guard far == nil else { return nil }
        let s = ownNow
        guard let song = ownSong, let album = ownAlbum, s.phase != .stopped else { return nil }
        let info = SystemReport.Info(title: song.title, artist: song.artist ?? album.artist ?? "", album: album.name, duration: song.duration ?? 0, position: ownPosition(),
                                     isPlaying: ownIsPlaying, index: s.index ?? 0, count: s.items.count, artworkID: album.coverArt)
        return (info, s.phase == .playing ? .playing : s.phase == .waiting ? .waiting : .paused)
    }

    /// Writes a song into the history once half of it or four minutes were heard. Skipping past one doesn't count.
    private func remember(_ item: QueueItem, _ seconds: Double) {
        let length = item.song.duration
        guard let a = catalogue.album(ofSong: item.song.id) else { return }
        if seconds < min(240, length / 2) {
            // Left within half a minute while the music went on: that says something. Stopping doesn't.
            guard seconds < 30, ownIsPlaying, ownNow.current?.song.id != item.song.id else { return }
            history.addSkip(.init(songID: item.song.id, albumID: a.id, at: .now, isWhole: false))
        } else {
            let p = History.Play(songID: item.song.id, albumID: a.id, at: .now, isWhole: seconds > length * 0.9)
            history.add(p); if access != .readOnly { history.share(from: p.at) }
            // A server wants to know when it began.
            count(item.song.id, at: p.at.addingTimeInterval(-seconds))
        }
        Task { await historyFile.save(history) }
    }

    /// For tests.
    func remember(played p: History.Play) { history.add(p) }
    func remember(skipped p: History.Play) { history.addSkip(p) }

    /// Songs heard last, each once.
    public func recentSongs(_ n: Int = 30) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for p in history.plays.reversed() where out.count < n && seen.insert(p.songID).inserted { if let s = catalogue.song(p.songID) { out.append(s) } }
        return out
    }

    // MARK: On this device

    private static func key(_ s: QueueSource) -> String { "\(s.kind.rawValue):\(s.id)" }
    private func source(_ key: String) -> QueueSource? {
        guard let i = key.firstIndex(of: ":"), let kind = QueueSource.Kind(rawValue: String(key[..<i])) else { return nil }
        return QueueSource(kind, id: String(key[key.index(after: i)...]), title: "")
    }
    public func isKept(_ s: QueueSource) -> Bool { kept.contains(Self.key(s)) }

    public func presence(_ s: Song) -> Presence {
        let isWanted = keptSongs.contains(s.id)
        if here[s.id] != nil { return isWanted ? .kept : .here }
        return arriving[s.id].map { .arriving($0) } ?? (isWanted ? .waiting : .away)
    }

    public func presence(_ s: QueueSource) -> Presence {
        let songs = songs(s), n = songs.count { here[$0.id] != nil }
        if n == songs.count, n > 0 { return isKept(s) ? .kept : .here }
        guard isKept(s) else { return .away }
        let part = songs.reduce(Double(n)) { $0 + (here[$1.id] == nil ? arriving[$1.id] ?? 0 : 0) }
        return isFree && !songs.isEmpty ? .arriving(part / Double(songs.count)) : .waiting
    }
    /// How many of its songs are here.
    public func arrived(_ s: QueueSource) -> (here: Int, of: Int) { let all = songs(s); return (all.count { here[$0.id] != nil }, all.count) }

    /// Whether it would make a sound now.
    public func canPlay(_ s: Song) -> Bool { far != nil || !isOffline || here[s.id] != nil }

    public func keep(_ s: QueueSource) async { kept.insert(Self.key(s)); await saveKept(); await loadByItself() }
    public func release(_ s: QueueSource) async {
        guard kept.remove(Self.key(s)) != nil else { return }
        await saveKept(); await lettingGo?.value; await loadByItself(); await countHere()
    }
    /// Songs by themselves, without their playlist or album.
    public func keep(_ songs: [Song]) async { kept.formUnion(songs.map { Self.key(.init(.songs, id: $0.id, title: "")) }); await saveKept(); await loadByItself() }
    public func release(_ songs: [Song]) async { kept.subtract(songs.map { Self.key(.init(.songs, id: $0.id, title: "")) }); await saveKept(); await lettingGo?.value; await loadByItself(); await countHere() }
    public func isKeptByItself(_ s: Song) -> Bool { isKept(.init(.songs, id: s.id, title: "")) }
    /// The playlists and albums somebody downloaded, and Favorites, each with its name.
    public var keptWholes: [QueueSource] {
        let lists = (playlists + theirs).map { QueueSource(.playlist, id: $0.id, title: $0.name) }.filter(isKept)
        let albums = kept.compactMap(source).filter { $0.kind == .album }.compactMap { catalogue.album($0.id) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let loved = QueueSource(.songs, id: "favorites", title: "Favorites")
        return (isKept(loved) ? [loved] : []) + lists + albums.map { QueueSource(.album, id: $0.id, title: $0.name) }
    }
    /// Downloaded songs that came with none of those.
    public var keptSingles: [Song] {
        let covered = Set(keptWholes.flatMap(songs).map(\.id))
        return keptSongs.subtracting(covered).compactMap(catalogue.song).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    /// What a song was kept with.
    public func keeper(of s: Song) -> QueueSource? {
        for k in kept.sorted() {
            guard var q = source(k), q.kind != .songs || q.id == "favorites", songs(q).contains(where: { $0.id == s.id }) else { continue }
            q.title = switch q.kind { case .playlist: list(q.id)?.name ?? ""; case .album: catalogue.album(q.id)?.name ?? ""; default: "Favorites" }
            return q
        }
        return nil
    }

    /// Works out the kept songs again. One that was taken out of everything that's kept becomes an ordinary copy; one that's
    /// missing from the library stays, because the library may only be away for a while.
    private func findKept() {
        let all = kept.isEmpty ? [] : Set(kept.compactMap(source).flatMap(songs).map(\.id))
        guard all != keptSongs else { return }
        let gone = keptSongs.subtracting(all).filter { catalogue.song($0) != nil }
        keptSongs = all
        guard !gone.isEmpty else { return }
        lettingGo = Task { [lettingGo, store] in await lettingGo?.value; for id in gone where !keptSongs.contains(id) { await store?.release(id) } }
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
        case .changed(let id): let there = await store.available(id); arriving[id] = nil; here[id] = there; space = await store.sizes()
        case .waiting: break
        }
    }

    /// Fetches what's kept and, on a network that costs nothing, the playlists and albums put on last. One song after
    /// the other, so the song that plays has the line to itself.
    func loadByItself() async {
        loading?.cancel(); isFree = network.state.kind == .open
        guard isFree, !catalogue.isEmpty else { return }
        await lettingGo?.value
        let plan = LoadPlan(kept: kept.sorted().compactMap(source).flatMap(songs), keepAs: settings.keepsOriginals ? .original : .transcoded(settings.quality.codec, kbps: 192),
                            recent: settings.loadsRecent ? recent.map(songs) : [], here: here, room: settings.cacheLimit / 2)
        loading = Task { [store, transfers] in
            // What's here already is safe at once, however long the line is.
            for w in plan.songs where w.isKept && here[w.song.id] == w.rendition { try? await store!.keep(w.song, as: w.rendition) }
            if transfers != nil { await store!.bring(plan.songs.filter(\.isKept).map { ($0.song, $0.rendition) }) }
            for w in plan.songs where transfers == nil || !w.isKept {
                if Task.isCancelled { return }
                if w.isKept { try? await store!.keep(w.song, as: w.rendition) } else { try? await store!.prefetch(w.song, as: w.rendition) }
                while !Task.isCancelled, await store!.isFetching(w.song.id) { try? await Task.sleep(for: .milliseconds(100)) }
            }
        }
    }

    /// The system started the app because songs arrived. Takes them in and returns.
    public func collectArrivals() async { await store.collect(); await countHere() }

    /// Writes everything that waits to be written. Called when the app goes to the background.
    public func flush() async {
        let s = await player.snapshot
        received(s)
        // The volume waits a moment before it's saved.
        savingVolume?.cancel(); await settingsFile.save(settings)
        await sessionFile.save(Session(queue: ownQueue.saved, position: interrupted?.position ?? s.position, mode: interrupted?.mode ?? s.repeat))
        // What just changed may still be on its way to the files.
        await playlistsFile.save(allPlaylists); await recentFile.save(recent); await historyFile.save(history); await heartsFile.save(hearts); await outboxFile.save(outbox)
        await composer.flush(); await playlistsFile.flush(); await sharesFile.flush(); await recentFile.flush(); await sessionFile.flush(); await historyFile.flush(); await heartsFile.flush(); await outboxFile.flush(); await picksFile.flush(); await soundsFile.flush(); await heardFile.flush(); await keptFile.flush(); await settingsFile.flush(); await store.flush()
    }
}

private extension [Song] {
    /// Each song where it comes first.
    func once() -> [Song] { var seen = Set<String>(); return filter { seen.insert($0.id).inserted } }
}
