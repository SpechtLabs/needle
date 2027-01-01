import CoreMedia
import Foundation
import Storage

public struct QueueItem: Sendable, Identifiable, Hashable {
    public let id: UUID
    public var song: SongRef
    /// Levelling in dB, 0 for the sound as it is in the file.
    public var gain: Double
    /// Where the song begins when it comes up by itself, in seconds. For going on in the middle of something.
    public var start: Double = 0
    public init(_ song: SongRef, id: UUID = UUID(), gain: Double = 0) { self.id = id; self.song = song; self.gain = gain }
}

/// Plays a queue without gaps. Each song is opened through the store, decoded ahead of time and put on one timeline.
public actor Player {
    public enum Phase: Sendable, Equatable {
        case stopped, playing, paused
        /// Playing as soon as enough of the song has arrived.
        case waiting
    }

    public enum Repeat: String, Sendable, Codable { case off, all, one }

    public struct Snapshot: Sendable, Equatable {
        public var items: [QueueItem] = []
        public var index: Int?
        public var phase: Phase = .stopped
        /// Seconds into the song at the moment `at`. While it plays, the present is that much further.
        public var position: Double = 0
        public var at = ContinuousClock.now
        /// What is heard now: which copy, and what the file says about itself.
        public var rendition: Rendition?
        public var format: SoundFormat?
        public var isLevelled = false
        public var `repeat`: Repeat = .off
        /// Songs that were passed over because they aren't here and can't be fetched.
        public var skipped: Set<UUID> = []
        /// The last `play` or `restore` with a number that this already knows about.
        public var request = 0
        public init() {}
        public var current: QueueItem? { index.map { items[$0] } }
        public static func == (a: Self, b: Self) -> Bool {
            a.items == b.items && a.index == b.index && a.phase == b.phase && a.position == b.position && a.at == b.at && a.rendition == b.rendition
                && a.format == b.format && a.isLevelled == b.isLevelled && a.repeat == b.repeat && a.skipped == b.skipped && a.request == b.request
        }
    }

    /// Everything the player asks the app: which copy, given what's here and the network.
    public struct Policy: Sendable {
        public var quality: @Sendable () -> Quality
        public var network: @Sendable () -> NetworkState
        public init(quality: @escaping @Sendable () -> Quality, network: @escaping @Sendable () -> NetworkState) { self.quality = quality; self.network = network }
    }

    /// Times in seconds of sound or of waiting.
    struct Tuning: Sendable {
        var ahead = 15.0, toStart = 0.3, toResume = 2.0, patience = 6.0, tick = 0.05
        var prefetch = 3, prefetchMetered = 1
    }

    /// A stretch of the timeline that belongs to one song.
    private struct Segment { var item: QueueItem; var from: CMTime; var frame: Int; var to: CMTime?; var file: SongFile; var format: SoundFormat }

    private let store: MusicStore, output: AudioOutput, policy: Policy, tuning: Tuning
    private var items: [QueueItem] = [], current: UUID?
    private var phase: Phase = .stopped, mode: Repeat = .off
    private var segments: [Segment] = [], head = CMTime.zero
    private var session: DecodeSession?, feeding: UUID?
    private var heardFrom: CMTime?
    /// Goes up whenever the timeline is thrown away, so work that waited meanwhile knows it's stale.
    private var epoch = 0
    private var wantsToPlay = false, waitingSince: ContinuousClock.Instant?
    private var pausedAt: Double = 0
    private var lowered: [UUID: Rendition] = [:], failures: [UUID: Int] = [:], skipped: Set<UUID> = []
    private var feeder: Task<Void, Never>?, ticker: Task<Void, Never>?
    private var listeners: [UUID: AsyncStream<Snapshot>.Continuation] = [:]
    /// How long the current song was really heard, seeking and pauses left out.
    private var listening: (item: QueueItem, seconds: Double)?, lastClock: CMTime?
    private var onHeard: (@Sendable (QueueItem, Double) -> Void)?
    private var last = Snapshot()

    public init(store: MusicStore, output: AudioOutput, policy: Policy) { self.init(store: store, output: output, policy: policy, tuning: Tuning()) }

    init(store: MusicStore, output: AudioOutput, policy: Policy, tuning: Tuning) {
        self.store = store; self.output = output; self.policy = policy; self.tuning = tuning
        output.onLost { [weak self] in Task { await self?.rebuild() } }
    }

    deinit { feeder?.cancel(); ticker?.cancel(); session?.cancel() }

    // MARK: Watching

    public var snapshot: Snapshot { make() }

    /// The state now and after every change. Position isn't sent on every tick; it follows from `position` and `at`.
    public func snapshots() -> AsyncStream<Snapshot> {
        let id = UUID(), (stream, out) = AsyncStream<Snapshot>.makeStream(bufferingPolicy: .bufferingNewest(1))
        listeners[id] = out; out.yield(make())
        out.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        return stream
    }
    private func forget(_ id: UUID) { listeners[id] = nil }

    private func make() -> Snapshot {
        var s = Snapshot()
        let g = heard
        s.items = items; s.index = current.flatMap(index(of:)); s.phase = phase; s.position = position; s.at = .now
        s.rendition = g?.file.rendition; s.format = g?.format; s.isLevelled = (g?.item.gain ?? 0) != 0
        s.repeat = mode; s.skipped = skipped; s.request = request
        return s
    }

    private func publish() { last = make(); for l in listeners.values { l.yield(last) } }

    private func index(of id: UUID) -> Int? { items.firstIndex { $0.id == id } }
    private var heard: Segment? { let now = output.now; return segments.last { $0.item.id == current && $0.from <= now } ?? segments.first { $0.item.id == current } }

    private var position: Double {
        guard let g = heard else { return pausedAt }
        return max(0, Double(g.frame) / Double(g.format.rate) + (min(output.now, head) - g.from).seconds)
    }

    /// Called once a song is over or left, with the seconds that were heard of it.
    public func setOnHeard(_ handler: @escaping @Sendable (QueueItem, Double) -> Void) { onHeard = handler }

    private func listen(_ now: CMTime) {
        if phase == .playing, let g = heard, let last = lastClock, now > last {
            if listening?.item != g.item { stopListening(); listening = (g.item, 0) }
            listening?.seconds += (now - last).seconds
        }
        lastClock = now
    }
    private func stopListening() { if let l = listening, l.seconds > 0 { onHeard?(l.item, l.seconds) }; listening = nil }

    // MARK: Transport

    /// Whoever numbers requests can tell from a snapshot whether it's from before the last one.
    private var request = 0
    private func isLate(_ r: Int?) -> Bool { guard let r else { return false }; if r < request { return true }; request = r; return false }

    public func play(_ new: [QueueItem], at index: Int = 0, from seconds: Double = 0, request r: Int? = nil) async {
        if isLate(r) { return }
        items = new; skipped = []; lowered = [:]; failures = [:]
        guard new.indices.contains(index) else { return await stop() }
        await start(new[index].id, at: seconds, playing: true)
    }

    /// Brings back a queue without playing it.
    public func restore(_ new: [QueueItem], at index: Int, position: Double, request r: Int? = nil) async {
        if isLate(r) { return }
        items = new
        guard new.indices.contains(index) else { return }
        await start(new[index].id, at: position, playing: false)
    }

    public func pause() {
        wantsToPlay = false; waitingSince = nil
        guard phase != .stopped else { return }
        pausedAt = position
        output.setRunning(false, at: nil); phase = .paused; publish()
    }

    public func resume() async {
        guard current != nil else { return }
        wantsToPlay = true
        if phase == .stopped { return await start(current!, at: 0, playing: true) }
        phase = .waiting; waitingSince = .now; tick(); publish()
    }

    public func toggle() async { if phase == .playing || phase == .waiting { pause() } else { await resume() } }

    public func stop() async {
        stopListening()
        current = nil; phase = .stopped; pausedAt = 0; wantsToPlay = false
        await clear()
        publish()
    }

    public func seek(to seconds: Double) async {
        guard let current else { return }
        await start(current, at: max(0, seconds), playing: phase == .playing || phase == .waiting)
    }

    public func next() async {
        guard let current, let i = index(of: current) else { return }
        guard let n = i + 1 < items.count ? i + 1 : mode == .all ? 0 : nil else { return await stop() }
        await start(items[n].id, at: items[n].start, playing: phase != .paused)
    }

    /// Back to the start of the song, or to the one before if it has only just begun.
    public func previous() async {
        guard let current, let i = index(of: current) else { return }
        await start(items[position > 3 ? i : max(0, i - 1)].id, at: 0, playing: phase != .paused)
    }

    public func jump(to id: UUID) async { if index(of: id) != nil { await start(id, at: 0, playing: true) } }

    public func setRepeat(_ m: Repeat) async { mode = m; await queueChanged() }

    // MARK: Queue

    public func insertNext(_ new: [QueueItem]) async {
        guard let i = current.flatMap(index(of:)) else { return await play(new) }
        items.insert(contentsOf: new, at: i + 1); await queueChanged()
    }
    public func append(_ new: [QueueItem]) async {
        guard current != nil else { return await play(new) }
        items += new; await queueChanged()
    }
    public func remove(_ ids: Set<UUID>) async {
        if let current, ids.contains(current) {
            let after = items[(index(of: current)! + 1)...].first { !ids.contains($0.id) }, was = phase
            items.removeAll { ids.contains($0.id) }
            if let after { await start(after.id, at: after.start, playing: was != .paused) } else { await stop() }
            return
        }
        items.removeAll { ids.contains($0.id) }; await queueChanged()
    }
    /// Puts the songs into this order; ones that aren't named are left out, except the one that's playing.
    public func reorder(_ ids: [UUID]) async {
        let by = Dictionary(items.map { ($0.id, $0) }) { a, _ in a }
        var new = ids.compactMap { by[$0] }
        if let current, !ids.contains(current), let c = by[current] { new.insert(c, at: 0) }
        items = new; await queueChanged()
    }

    /// Replaces the queue around the song that's playing. If it isn't among the new ones, nothing changes.
    public func arrange(_ new: [QueueItem]) async {
        guard new != items, current == nil || new.contains(where: { $0.id == current }) else { return }
        items = new; await queueChanged()
    }

    /// What follows the current song may already be on the timeline. If it's no longer right, it's taken back.
    private func queueChanged() async {
        defer { publish() }
        // With repeat on, a song can lie on the timeline more than once; the one that's heard counts.
        let clock = output.now
        guard let current, let now = segments.lastIndex(where: { $0.item.id == current && $0.from <= clock }) else { return }
        let planned = segments[(now + 1)...].map(\.item.id) + (feeding.map { [$0] } ?? [])
        var expected: UUID? = current, wrong = false
        for id in planned where id != expected { expected = follower(expected!)?.id; if id != expected { wrong = true; break } }
        if !wrong {
            // The queue may have grown after its end was reached.
            if feeding == nil, let l = segments.last, let n = follower(l.item.id) { feeding = n.id; feed(from: n.start) }
            return
        }
        guard let end = segments[now].to else {
            // Nothing after this song is on the timeline yet.
            return
        }
        epoch += 1; let mine = epoch
        feeder?.cancel(); session?.cancel(); session = nil
        let ok = await output.flush(from: end)
        guard mine == epoch else { return }
        if !ok { let p = position; return await start(current, at: p, playing: wantsToPlay) }
        for s in segments[(now + 1)...] { await store.close(s.file) }
        segments.removeSubrange((now + 1)...); head = end
        let next = follower(current)
        feeding = next?.id
        feed(from: next?.start ?? 0)
    }

    private func beginning(_ id: UUID?) -> Double { items.first { $0.id == id }?.start ?? 0 }

    private func follower(_ id: UUID) -> QueueItem? {
        guard let i = index(of: id) else { return nil }
        if mode == .one { return items[i] }
        return i + 1 < items.count ? items[i + 1] : mode == .all ? items.first : nil
    }

    // MARK: The timeline

    private func clear() async {
        epoch += 1
        feeder?.cancel(); session?.cancel(); session = nil; feeding = nil
        output.setRunning(false, at: .zero); output.flush()
        let old = segments
        segments = []; head = .zero; heardFrom = nil
        for s in old { await store.close(s.file) }
    }

    private func start(_ id: UUID, at seconds: Double, playing: Bool) async {
        let before = epoch
        // Said before anything waits: a snapshot must never show the new queue with the song from before.
        if listening?.item.id != id { stopListening() }
        current = id; pausedAt = seconds; phase = playing ? .waiting : .paused
        await clear()
        // Somebody else started something meanwhile.
        guard epoch == before + 1 else { return }
        lastClock = nil
        current = id; feeding = id; pausedAt = seconds; wantsToPlay = playing
        phase = playing ? .waiting : .paused; waitingSince = playing ? .now : nil
        skipped.remove(id)
        publish()
        feed(from: seconds)
        var wanted = Set([items.first { $0.id == id }?.song.id ?? ""]), n = follower(id)
        for _ in 0..<tuning.prefetch { if let x = n { wanted.insert(x.song.id); n = follower(x.id) } }
        await store.stopPrefetching(except: wanted)
        if ticker == nil {
            ticker = Task { [weak self, tuning] in while !Task.isCancelled { try? await Task.sleep(for: .seconds(tuning.tick)); guard let self else { return }; await self.tick() } }
        }
    }

    /// The system dropped the sound, for instance because the output changed. Goes on from the same place.
    private func rebuild() async { if let current, phase != .stopped { await start(current, at: position, playing: wantsToPlay) } }

    private func feed(from seconds: Double = 0) {
        let mine = epoch
        feeder?.cancel()
        feeder = Task { [weak self] in await self?.run(mine, from: seconds) }
    }

    private func pick(_ item: QueueItem) async -> Rendition? {
        var n = policy.network(); n.bytesPerSecond = store.throughput.bytesPerSecond
        let here = await store.available(item.song.id), r = policy.quality().pick(item.song, network: n, here: here)
        if let r, r != here, let l = lowered[item.id] { return l }
        return r
    }

    private func run(_ mine: Int, from seconds: Double) async {
        var offset = seconds
        while mine == epoch, let id = feeding, let item = items.first(where: { $0.id == id }) {
            guard let rendition = await pick(item) else {
                guard mine == epoch else { return }
                // Offline and not here. Go to the next song that is; if there's none, wait for the network.
                if await passOver(item, mine) { offset = beginning(feeding); continue }
                try? await Task.sleep(for: .seconds(0.5)); continue
            }
            guard mine == epoch, let file = try? await store.open(item.song, as: rendition) else { try? await Task.sleep(for: .seconds(0.5)); continue }
            guard mine == epoch else { return await store.close(file) }
            let at = offset, s = DecodeSession(file: file) { Int(at * Double($0)) }
            session = s
            let result = await play(s, item, file, mine)
            s.cancel()
            guard mine == epoch else { return }
            session = nil
            switch result {
            case .ended:
                failures[id] = nil
                feeding = follower(id)?.id; offset = beginning(feeding)
                if feeding == nil { return }
            case .broken(let reached):
                offset = reached ?? offset
                failures[id, default: 0] += 1
                // A song that fails again and again has something wrong with it; the music goes on with the next.
                if failures[id]! >= 4 { if await passOver(item, mine) { offset = beginning(feeding) } else { return } } else { try? await Task.sleep(for: .seconds(Double(failures[id]!) * 0.3)) }
            case .stale: return
            }
        }
    }

    /// Moves on to the next song that can be played. False if there's none.
    private func passOver(_ item: QueueItem, _ mine: Int) async -> Bool {
        var next = follower(item.id), passed = [item.id]
        while let n = next, !passed.contains(n.id) {
            let r = await pick(n)
            guard mine == epoch else { return false }
            if r != nil {
                skipped.formUnion(passed); feeding = n.id
                // If the passed song was the one to be heard, the next one takes its place.
                if !segments.contains(where: { $0.item.id == item.id }), current == item.id { current = n.id; pausedAt = n.start }
                publish(); return true
            }
            passed.append(n.id); next = follower(n.id)
        }
        return false
    }

    private enum Outcome { case ended, broken(Double?), stale }

    private func play(_ s: DecodeSession, _ item: QueueItem, _ file: SongFile, _ mine: Int) async -> Outcome {
        var mySegment = false, reached: Double?
        let gain = Float(pow(10, item.gain / 20))
        func finish() { if mySegment, let i = segments.lastIndex(where: { $0.file === file }) { segments[i].to = head } }
        while true {
            while (head - output.now).seconds > tuning.ahead {
                try? await Task.sleep(for: .seconds(tuning.tick * 2))
                guard mine == epoch else { if !mySegment { await store.close(file) }; return .stale }
            }
            let n = await s.next()
            guard mine == epoch else { if !mySegment { await store.close(file) }; return .stale }
            switch n {
            case .chunk(var c):
                if !mySegment {
                    segments.append(Segment(item: item, from: head, frame: c.start, file: file, format: s.format!)); mySegment = true
                    tick(); publish()
                }
                if gain != 1 { for i in c.samples.indices { c.samples[i] *= gain } }
                // The clock ran on for a moment while nothing was there. Take it back, or this piece would be thrown away.
                if phase == .playing, output.now > head { output.setRunning(true, at: head) }
                output.enqueue(c, at: head)
                head = head + CMTime(value: Int64(c.frames), timescale: Int32(c.rate))
                reached = Double(c.start + c.frames) / Double(c.rate)
            case .end: finish(); return .ended
            case .failed, nil:
                finish()
                if !mySegment { await store.close(file) }
                return .broken(reached)
            }
        }
    }

    // MARK: The clock

    private func tick() {
        let now = output.now, buffered = (head - now).seconds
        listen(min(now, head))
        // The song that's heard.
        if phase == .playing || phase == .waiting, let g = segments.last(where: { $0.from <= now }), g.item.id != current || g.from != heardFrom {
            // The same song from its start is a new round.
            if g.item.id == current, g.frame == 0, heardFrom != nil { stopListening() }
            heardFrom = g.from
            // The same song again counts too: repeat one starts over, and a smaller copy changes the display.
            current = g.item.id; publish()
        }
        leaveBehind(now)
        switch phase {
        case .playing where buffered < tuning.tick * 1.5:
            if feeding == nil {
                guard buffered <= 0 else { return }
                output.setRunning(false, at: head); stopListening(); phase = .stopped; wantsToPlay = false; pausedAt = 0; publish()
            } else {
                // Stop where the sound ends, so nothing is lost when it goes on.
                output.setRunning(false, at: head); phase = .waiting; waitingSince = .now; publish()
            }
        case .waiting where wantsToPlay && !segments.isEmpty:
            let first = segments.count == 1 && now == segments[0].from
            if buffered >= (first ? tuning.toStart : tuning.toResume) || (feeding == nil && buffered > 0) {
                output.setRunning(true, at: now); phase = .playing; waitingSince = nil; publish()
            } else { lostPatience() }
        case .waiting where wantsToPlay: lostPatience()
        default: break
        }
        loadAhead()
    }

    /// Waited long enough: a smaller copy if the network is just slow, otherwise the next song that's here.
    private func lostPatience() {
        guard let since = waitingSince, ContinuousClock.now - since > .seconds(tuning.patience), let s = session, let item = items.first(where: { $0.id == feeding }) else { return }
        waitingSince = .now
        let place = segments.last.flatMap { g in g.item.id == item.id ? Double(g.frame) / Double(g.format.rate) + (head - g.from).seconds : nil } ?? pausedAt
        if policy.network().kind != .none, policy.quality().open != .original || policy.network().kind != .open, let l = policy.quality().lower(item.song, than: s.file.rendition), s.file.received > 0 {
            lowered[item.id] = l
            restartFeeding(at: place)
        } else {
            let mine = epoch
            Task { if await nextIsHere(after: item), mine == epoch, waitingSince != nil { skipped.insert(item.id); feeding = nil; epoch += 1; session?.cancel(); feeder?.cancel(); await moveOn(from: item) } }
        }
    }

    private func nextIsHere(after item: QueueItem) async -> Bool { await firstHere(after: item) != nil }
    private func firstHere(after item: QueueItem) async -> QueueItem? {
        var next = follower(item.id), seen: Set = [item.id]
        while let n = next, seen.insert(n.id).inserted { if await store.available(n.song.id) != nil { return n }; next = follower(n.id) }
        return nil
    }
    private func moveOn(from item: QueueItem) async {
        guard let n = await firstHere(after: item) else { return }
        // Everything between is passed over as well.
        var i = follower(item.id); while let x = i, x.id != n.id { skipped.insert(x.id); i = follower(x.id) }
        await start(n.id, at: n.start, playing: wantsToPlay)
    }

    private func restartFeeding(at seconds: Double) {
        epoch += 1; session?.cancel(); session = nil
        // What was heard of the first copy stays on the timeline; the other one goes on behind it.
        if let i = segments.indices.last, segments[i].to == nil { segments[i].to = head }
        feed(from: seconds)
    }

    private func leaveBehind(_ now: CMTime) {
        while segments.count > 1, let to = segments[0].to, to <= now, segments[0].item.id != current || segments[1].from <= now {
            let f = segments.removeFirst().file
            Task { await store.close(f) }
        }
    }

    private var lastLoad = ContinuousClock.now
    /// Brings the next songs here once the current one is complete, one after the other.
    private func loadAhead() {
        guard ContinuousClock.now - lastLoad > .seconds(0.5), let current, let session = segments.last?.file ?? session?.file, session.isComplete else { return }
        lastLoad = .now
        let kind = policy.network().kind
        guard kind != .none else { return }
        let count = kind == .open ? tuning.prefetch : tuning.prefetchMetered
        Task {
            var id = current, seen: Set = [current]
            for _ in 0..<count {
                guard let n = follower(id), seen.insert(n.id).inserted else { return }
                id = n.id
                guard let r = await pick(n) else { return }
                if await store.available(n.song.id) == r { continue }
                try? await store.prefetch(n.song, as: r); return
            }
        }
    }
}
