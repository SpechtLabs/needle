import Foundation
import OpenSubsonic
import Playback
import Storage

// needle on several devices. One of them makes the sound, and any other one of the same account can control it. While it
// does, `now` and `queue` show what's on there; what this device had on waits, paused, as it was.

/// The device that's controlled from here, and what is known about it. Changes show at once and are sent after.
struct Far: Sendable {
    var device: Device
    /// It has said what it plays.
    var isKnown = false
    var queue = PlayQueue()
    var phase = Player.Phase.stopped, position = 0.0, at = ContinuousClock.now
    var mode = Player.Repeat.off
    var volume: Double?

    var now: Player.Snapshot {
        var s = Player.Snapshot()
        if let c = queue.current { s.items = [c.item]; s.index = 0 }
        s.phase = phase; s.position = position; s.at = at; s.repeat = mode
        return s
    }
    mutating func run(from p: Double) { position = p; at = .now }
}

/// What belongs to talking, apart from what shows.
struct Talk {
    var wasActive = false
    /// Somebody else looks at everything that's on here.
    var isWanted = false
    /// The last wish of each device that was carried out here.
    var done: [String: Int] = [:]
    /// The last wish from here. It begins with the time, so that it's larger than any from before a restart.
    var number = Int(Date.now.timeIntervalSince1970 * 1000)
    var asked = 0, askedAt = ContinuousClock.now
    var saying: Task<Void, Never>?, louder: Task<Void, Never>?, missing: Task<Void, Never>?, doing: Task<Void, Never>?
}

public extension AppModel {
    struct Notice: Equatable, Sendable { public var text: String; var id = UUID() }

    /// The device that's controlled from here. Nil means this one.
    var controlled: Device? { far.map { f in devices.first { $0.id == f.device.id } ?? f.device } }
    /// False until the other device has said what it plays.
    var isFarKnown: Bool { far?.isKnown ?? true }
    /// Another device that plays while this one is silent.
    var elsewhere: Device? { far != nil || ownIsPlaying ? nil : devices.first { $0.now?.playing == true } }
    /// An Apple TV or a phone leaves the volume to its buttons.
    var hasVolume: Bool {
        if let far { return far.volume != nil }
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    /// From now on everything here is about that device. If music plays here and not there, it moves along.
    func control(_ d: Device) async {
        guard far?.device.id != d.id else { return }
        await stopListening(); await settle()
        let takes = far == nil && ownIsPlaying && d.now?.playing != true && !ownQueue.isEmpty, at = ownPosition()
        await player.pause(); await settle()
        steps.removeAll { $0.isQueue }
        var f = Far(device: d)
        if takes { f.isKnown = true; f.queue = ownQueue; f.phase = .playing; f.run(from: at) }
        far = f; talk.asked = 0
        talk.missing?.cancel(); talk.missing = nil
        link.say { .init(follow: d.id) }
        if takes { putOnThere() }
        notice = Notice(text: takes ? "Plays \(d.place) now" : "Controlling \(d.name)")
    }

    /// Back to this device. The other one goes on as it is.
    func controlHere() {
        guard far != nil else { return }
        steps.removeAll { $0.isQueue }; far = nil
        talk.missing?.cancel(); talk.missing = nil
        link.say { .init(follow: "") }
    }

    /// What plays there goes on here, at the same second.
    func bringHere() async {
        guard let f = far else { return }
        let at = position(), plays = isPlaying
        ask(.init(do: "pause")); controlHere()
        let q = PlayQueue(f.queue.wire) { catalogue.song($0)?.ref }
        guard !q.isEmpty else { return }
        ownQueue = q; await beginHere(at: at, playing: plays); await player.setRepeat(f.mode)
        notice = Notice(text: "Plays on this \(link.noun) now")
    }
}

extension Link {
    var noun: String {
        #if os(macOS)
        "Mac"
        #elseif os(tvOS)
        "Apple TV"
        #else
        kind == .pad ? "iPad" : "iPhone"
        #endif
    }
}

extension AppModel {
    // MARK: Asking

    func ask(_ w: Wire.Wish) {
        guard let id = far?.device.id else { return }
        talk.number += 1; talk.asked = talk.number; talk.askedAt = .now
        var w = w; w.n = talk.number
        let wish = w, sent = link.say { .init(to: id, wish: wish) }
        Task {
            guard await !sent.value, let far, far.device.id == id else { return }
            // What was shown ahead didn't happen. The device says how it is.
            talk.asked = 0; notice = Notice(text: "\(far.device.name) didn't answer"); link.say { .init(follow: "") }; link.say { .init(follow: id) }
        }
    }
    func putOnThere() { if let f = far { ask(.init(do: "play", queue: f.queue.wire, position: position(), playing: isPlaying)) } }
    func arrangeThere() { if let f = far { ask(.init(do: "arrange", queue: f.queue.wire)) } }
    /// Shows a change of what plays there, and says where in the song it is.
    func changeThere(_ body: (inout Far) -> Void) {
        guard var f = far else { return }
        f.run(from: position()); body(&f); far = f
    }

    // MARK: Telling

    /// Tells the others what's on here. Everything about it only if somebody wants to know.
    func tell() {
        guard link.isOpen, talk.saying == nil else { return }
        talk.saying = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            self?.talk.saying = nil
            guard !Task.isCancelled, let link = self?.link, link.isOpen else { return }
            link.say { self.map { .init(now: .some($0.brief), state: $0.talk.isWanted ? $0.stateForOthers : nil) } ?? .init() }
        }
    }
    private var brief: Device.Brief? {
        ownQueue.current.flatMap { catalogue.song($0.songID) }.map { .init(song: $0.id, title: String($0.title.prefix(200)), artist: String(($0.artist ?? "").prefix(200)), playing: ownIsPlaying) }
    }
    private var stateForOthers: Wire.State {
        #if os(macOS)
        let volume: Double? = settings.volume
        #else
        let volume: Double? = nil
        #endif
        let s = ownQueue.isEmpty ? .stopped : ownNow.phase == .stopped ? .paused : ownNow.phase
        return .init(phase: Wire.phase(s), position: ownPosition(), repeat: Wire.mode(ownNow.repeat), volume: volume, done: talk.done, queue: ownQueue.wire)
    }

    // MARK: Hearing

    /// Opens the line once there's a server and somebody looks at needle. A phone that plays in a pocket keeps it.
    func linkUp(_ isActive: Bool) {
        talk.wasActive = isActive
        guard isActive || ownIsPlaying, let s = settings.server else { return link.hangUp() }
        link.use((settings.relay ?? s.address).appending(path: "live"), header: liveHeader)
    }

    func heard(_ n: Link.News) {
        switch n {
        case .open:
            isLinked = true; talk.isWanted = false
            if let id = far?.device.id { link.say { .init(follow: id) } }
            tell()
        case .lost(let isUnknown):
            isLinked = false
            // A short break doesn't empty the list on the screen.
            if isUnknown { devices = []; if far != nil { lose() } }
        case .devices(let all):
            devices = all.filter { $0.id != link.id }
            guard let id = far?.device.id else { return }
            if devices.contains(where: { $0.id == id }) { talk.missing?.cancel(); talk.missing = nil } else if talk.missing == nil {
                // It may only have lost its connection.
                talk.missing = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled, far?.device.id == id { lose() } }
            }
        case .wanted(let yes): talk.isWanted = yes; if yes { tell() }
        case .told(let t):
            // Until it knows the last wish, what it says is older than what shows here.
            guard var f = far, f.device.id == t.from, (t.state.done[link.id] ?? 0) >= talk.asked || .now - talk.askedAt > .seconds(5) else { return }
            let s = t.state
            f.isKnown = true; f.queue = PlayQueue(s.queue) { catalogue.song($0)?.ref ?? .unknown($0) }
            f.phase = Wire.phase(s.phase); f.mode = Wire.mode(s.repeat); f.volume = s.volume
            f.position = s.position; f.at = .now - .milliseconds(f.phase == .playing ? Int(t.age) : 0)
            far = f
        case .asked(let a):
            let before = talk.doing
            talk.doing = Task { await before?.value; await carryOut(a.do); talk.done[a.from] = a.do.n; await settle(); tell() }
        }
    }
    private func lose() {
        guard let d = far?.device else { return }
        controlHere(); notice = Notice(text: "\(d.name) is gone. Back to this \(link.noun)")
    }

    /// What another device asked for. It's about what's on here, also while this one controls a third.
    private func carryOut(_ w: Wire.Wish) async {
        switch w.do {
        case "play":
            guard let q = w.queue else { return }
            if far == nil { steps.removeAll { $0.isQueue } }
            ownQueue = PlayQueue(q) { catalogue.song($0)?.ref }
            if let s = ownQueue.source { note(s) }
            await beginHere(at: w.position ?? 0, playing: w.playing ?? true)
        case "arrange":
            guard let q = w.queue else { return }
            let wasEmpty = ownQueue.isEmpty
            ownQueue.bringBack(PlayQueue(q) { catalogue.song($0)?.ref })
            if wasEmpty { await beginHere(at: 0, playing: false) } else { await arrangeHere() }
        case "resume": await resumeHere()
        case "pause": await pauseHere()
        case "next": await stopListening(); await player.next()
        case "previous": await stopListening(); await player.previous()
        case "seek": if let p = w.position { await stopListening(); await player.seek(to: p) }
        case "repeat": if let r = w.repeat { await stopListening(); await player.setRepeat(Wire.mode(r)) }
        case "volume": if let v = w.volume { setVolumeHere(v) }
        default: break
        }
    }
}

extension SongRef {
    /// A song the other device has and this one hasn't read yet. It keeps its place in the queue.
    static func unknown(_ id: String) -> SongRef { SongRef(id: id, duration: 0, suffix: "", size: 0, kbps: 0, sampleRate: 0, bitDepth: nil) }
}

extension PlayQueue {
    /// A queue from another device. Its songs keep their names, so both mean the same one. Songs `find` doesn't know are left out.
    init(_ w: Wire.Queue, find: (String) -> SongRef?) {
        func e(_ i: Wire.Item) -> Entry? { find(i.song).map { Entry(item: QueueItem($0, id: UUID(uuidString: i.id) ?? UUID()), isAdded: i.isAdded, order: i.order) } }
        self.init(source: w.source, isShuffled: w.shuffled, played: w.played.compactMap(e), current: w.current.first.flatMap(e), added: w.added.compactMap(e), rest: w.rest.compactMap(e))
    }
}
