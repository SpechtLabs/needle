@testable import AppCore
import CoreMedia
import Foundation
import MockServer
import OpenSubsonic
import Playback
import Storage
import Testing

/// Swallows sound; its clock runs twenty times as fast, unless told otherwise.
final class SilentOutput: AudioOutput, @unchecked Sendable {
    private let lock = NSLock(); private var base = CMTime.zero, since: ContinuousClock.Instant?
    var volume: Float = 1
    private let speed: Double
    init(speed: Double = 20) { self.speed = speed }
    func route(to device: String?) {}
    private var time: CMTime {
        guard let since else { return base }
        let c = (ContinuousClock.now - since).components
        return base + CMTime(seconds: (Double(c.seconds) + Double(c.attoseconds) / 1e18) * speed, preferredTimescale: 1_000_000)
    }
    var now: CMTime { lock.withLock { time } }
    func setRunning(_ r: Bool, at t: CMTime?) { lock.withLock { base = t ?? time; since = r ? .now : nil } }
    func enqueue(_ c: Chunk, at t: CMTime) {}
    func flush() {}
    func flush(from t: CMTime) async -> Bool { true }
    func onLost(_ h: @escaping @Sendable () -> Void) {}
}

final class NoSecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock(); private var all: [Server: String] = [:]
    func secret(for s: Server) -> String? { lock.withLock { all[s] } }
    func set(_ x: String?, for s: Server) { lock.withLock { all[s] = x } }
}

@MainActor struct Bench {
    let mock = MockNavidrome(catalogue: .shortSongs, signIn: .password(user: "demo", password: "demo"))
    let folder = FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)")
    let secrets = NoSecrets(), network = NetworkWatch(monitored: false)
    let server: Server

    init() async throws { server = Server(address: try await mock.start(), signIn: .password, user: "demo") }

    /// Another folder is another device.
    func open(_ other: URL? = nil, speed: Double = 20) async throws -> AppModel {
        let m = try AppModel(folder: other ?? folder, output: SilentOutput(speed: speed), network: network, secrets: secrets, system: false, access: .personal)
        await m.start()
        return m
    }
    func signedIn(speed: Double = 20) async throws -> AppModel {
        let m = try await open(speed: speed)
        #expect(await m.use(server, secret: "demo") == nil)
        return m
    }
}

private extension AppModel {
    /// Picks, and waits for what the server says about the sound.
    func settlePicks(at now: Date) async { await pick(now: now); await listening?.value }
}

/// Long enough for a busy machine. It only takes that long when something is wrong.
@MainActor func soon(_ seconds: Double = 30, _ what: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < end { if what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}

@MainActor @Suite struct AppCoreTests {
    @Test func signingInAndTheReasonsItFails() async throws {
        let b = try await Bench(), m = try await b.open()
        #expect(m.connection == .noServer)
        #expect(await m.use(b.server, secret: "wrong") == ClientError.signedOut.sentence)
        #expect(m.settings.server == nil)
        #expect(await m.use(b.server, secret: "demo") == nil)
        #expect(m.connection == .connected && m.catalogue.albums.count >= 28)
        // Settings must never hold the password.
        await m.flush()
        let saved = try String(contentsOf: b.folder.appending(path: "settings.json"), encoding: .utf8)
        #expect(!saved.contains("demo\"") || saved.contains("\"user\":\"demo\"")); #expect(!saved.contains("password\":"))
    }

    @Test func aPasswordThatChangedElsewhereAsksForTheNewOne() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        #expect(!m.isLockedOut)
        await m.connect(secret: "old one")
        #expect(m.isLockedOut && m.settings.server != nil)
        // It takes the same way in as the first time, and everything is still there.
        #expect(await m.use(b.server, secret: "demo") == nil)
        #expect(!m.isLockedOut && m.connection == .connected && m.catalogue.albums.count >= 28)
    }

    @Test func theQueueComesBackAfterARestartWithoutAServer() async throws {
        // As slow as real music, or a busy machine pauses when the next song is on already.
        let b = try await Bench(), m = try await b.signedIn(speed: 1)
        let a = try #require(m.catalogue.albums.first { $0.name == "Low Sun Motel" })
        await m.play(a, from: a.songs[2])
        #expect(await soon { m.now.phase == .playing && m.here[a.songs[2].id] == .original })
        await m.pause(); await m.flush(); m.stop()
        b.mock.setReachable(false)
        let again = try await b.open()
        #expect(await soon { again.currentSong?.id == a.songs[2].id })
        #expect(again.now.phase == .paused)
        if case .unreachable = again.connection {} else { Issue.record("should say that the server is gone") }
        #expect(again.isOffline && again.canPlay(a.songs[2]))
        // Playlists are here without the server too.
        #expect(again.playlists.count == 4 && again.playlists.allSatisfy { !again.songs($0).isEmpty })
        await again.resume()
        #expect(await soon { again.now.phase == .playing }, "\(again.now.phase) at \(again.now.position), skipped \(again.now.skipped.count), here \(again.here.count), song \(again.currentSong?.id == a.songs[2].id)")
    }

    @Test func keptAlbumsAreFetchedAndPlayOffline() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let a = try #require(m.catalogue.albums.first { $0.name == "Slack Water" })
        #expect(m.presence(a.songs[0]) == .away)
        let album = QueueSource(.album, id: a.id, title: a.name)
        await m.keep(album)
        #expect(await soon { m.presence(album) == .kept })
        b.mock.setReachable(false); b.network.set(reachable: false)
        #expect(await soon { m.isOffline })
        let other = try #require(m.catalogue.albums.first { $0.name == "Low Sun Motel" })
        #expect(!m.canPlay(other.songs[0]) && a.songs.allSatisfy(m.canPlay))
        await m.play(a)
        #expect(await soon { m.now.phase == .playing })
        await m.release(album)
        #expect(m.presence(album) == .here)
    }

    @Test func downloadsFollowWhatTheyBelongTo() async throws {
        let b = try await Bench(), m = try await b.signedIn(), s = m.catalogue.albums[0].songs, favorites = QueueSource(.songs, id: "favorites", title: "Favorites")
        func isStored(_ s: Song) async -> Bool { await m.store.all.contains { $0.song.id == s.id && $0.isKept && $0.isComplete } }
        // One song by itself.
        await m.keep([s[0]])
        #expect(await soon { m.presence(s[0]) == .kept }); #expect(m.isKeptByItself(s[0]) && m.keeper(of: s[0]) == nil && m.presence(s[1]) == .away)
        // A playlist: a song that's added comes along, one that's taken out is let go.
        let p = m.makePlaylist("Plane", [s[0], s[1]]), list = QueueSource(.playlist, id: p.id, title: "")
        await m.keep(list)
        #expect(await soon { m.presence(list) == .kept }); #expect(m.arrived(list) == (2, 2) && m.keeper(of: s[1])?.title == "Plane")
        m.add([s[2]], to: p.id); #expect(m.presence(s[2]) == .waiting)
        #expect(await soon { m.presence(s[2]) == .kept })
        m.removeSongs(at: [0, 1], from: p.id); #expect(m.presence(s[1]) == .here && m.presence(s[0]) == .kept)
        await m.loadByItself(); #expect(await !isStored(s[1])); #expect(await isStored(s[0]))
        await m.undo(); #expect(await soon { m.presence(list) == .kept && m.arrived(list) == (3, 3) })
        for _ in 0..<100 where await !isStored(s[1]) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(await isStored(s[1]))
        // Favorites, with every heart.
        m.love([s[3]], true); await m.keep(favorites); m.love([s[4]], true)
        #expect(await soon { m.presence(s[3]) == .kept && m.presence(s[4]) == .kept })
        m.love([s[3]], false); #expect(m.presence(s[3]) == .here)
        // Where the network costs money they wait and say so.
        b.network.set(kind: .metered); await m.keep([s[5]])
        #expect(m.presence(s[5]) == .waiting && !m.isFree)
        await m.release([s[0], s[5]]); #expect(m.presence(s[5]) == .away && m.presence(s[0]) == .kept, "the playlist still has it")
        await m.flush(); m.stop()
        let again = try await b.open(); #expect(again.keptSongs == Set(again.lovedSongs.map(\.id) + s[0...2].map(\.id)) && again.keptSongs.contains(s[4].id)); again.stop()
    }

    /// Three at once, while music plays, each asking for the whole line again.
    @Test func severalDownloadsAllArrive() async throws {
        let b = try await Bench(), m = try await b.signedIn(), albums = Array(m.catalogue.albums.sorted { $0.songs.count < $1.songs.count }.prefix(3))
        await m.play(m.catalogue.albums.max { $0.songs.count < $1.songs.count }!)
        #expect(await soon { m.now.phase == .playing }); await m.pause()
        for a in albums { await m.keep(QueueSource(.album, id: a.id, title: a.name)) }
        let all = albums.flatMap(\.songs)
        #expect(await soon(30) { all.allSatisfy { m.presence($0) == .kept } }, "\(all.count { m.presence($0) == .kept }) of \(all.count), on the way: \(m.arriving)")
        m.stop()
    }

    /// The page with everything that's downloaded lists each song once, with what it came with or by itself.
    @Test func downloadsAreListedOnce() async throws {
        let b = try await Bench(), m = try await b.signedIn(), a = m.catalogue.albums[0], other = m.catalogue.albums[1].songs[0]
        #expect(m.keptWholes.isEmpty && m.keptSingles.isEmpty)
        let p = m.makePlaylist("Flight", [a.songs[0], m.catalogue.albums[2].songs[0]])
        await m.keep(QueueSource(.album, id: a.id, title: a.name)); await m.keep(QueueSource(.playlist, id: p.id, title: p.name)); await m.keep([other, a.songs[0]])
        #expect(m.keptWholes.map(\.title) == ["Flight", a.name]); #expect(m.keptSingles.map(\.id) == [other.id])
        let all = m.songs(QueueSource(.songs, id: "downloaded", title: ""))
        #expect(all.count == a.songs.count + 2 && Set(all.map(\.id)) == m.keptSongs)
        await m.release([other, a.songs[0]]); #expect(m.keptSingles.isEmpty)
        m.stop()
    }

    @Test func whatWasHeardIsRemembered() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let a = try #require(m.catalogue.albums.first { $0.name == "Salt Year" })
        await m.play(QueueSource(.songs, title: "Two songs"), [a.songs[0], a.songs[1]])
        // On a slow machine the second one may be over as well before anybody looks.
        #expect(await soon { !m.history.plays.isEmpty })
        #expect(m.recentSongs().map(\.id).last == a.songs[0].id)
        // The server counts it once, with the time it began.
        #expect(await soon { m.outbox.plays.isEmpty && b.mock.scrobbles.first?.songID == a.songs[0].id })
        let sent = try #require(b.mock.scrobbles.first?.time), heard = try #require(m.history.plays.first { $0.songID == a.songs[0].id }?.at)
        #expect(Double(sent) / 1000 < heard.timeIntervalSince1970 && Double(sent) / 1000 > heard.timeIntervalSince1970 - 60)
        #expect(b.mock.scrobbles.filter { $0.songID == a.songs[0].id }.count == 1 && b.mock.playbackReports.isEmpty)
        m.stop()
    }

    @Test func playsWaitForTheServerAndCountOnce() async throws {
        let b = try await Bench(), m = try await b.signedIn(), s = m.catalogue.albums[0].songs, then = Date(timeIntervalSince1970: 1_900_000_000)
        b.mock.setReachable(false)
        m.count(s[0].id, at: then); m.count(s[1].id, at: then + 200); await m.syncMarks()
        #expect(m.outbox.plays.map(\.songID) == [s[0].id, s[1].id])
        await m.flush(); m.stop()
        // The first one had arrived after all, only its answer was lost.
        b.mock.setReachable(true)
        try await Client(server: b.server.address, credentials: b.server.credentials("demo"), access: .personal).scrobble([.init(songID: s[0].id, date: then)])
        let again = try await b.open()
        #expect(await soon { again.outbox.plays.isEmpty })
        #expect(b.mock.scrobbles.map { [$0.songID, "\($0.time ?? 0)"] } == [[s[0].id, "1900000000000"], [s[1].id, "1900000200000"]])
        // A song that's gone doesn't hold up the next one.
        again.count("gone", at: then + 400); again.count(s[2].id, at: then + 600); await again.syncMarks()
        #expect(again.outbox.plays.isEmpty && b.mock.scrobbles.last?.songID == s[2].id)
        again.stop()
    }

    @Test func ratingsGoToTheServer() async throws {
        let b = try await Bench(), m = try await b.signedIn(), s = m.catalogue.albums[0].songs[0]
        m.rate([s], 4); #expect(m.rating(s) == 4)
        #expect(await soon { b.mock.ratings[s.id] == 4 })
        await m.syncMarks(); #expect(m.outbox.ratings.isEmpty && m.rating(s) == 4)
        // Another app changes it. That shows once the library is read again.
        try await Client(server: b.server.address, credentials: b.server.credentials("demo"), access: .personal).setRating(id: s.id, rating: 2)
        await m.refresh(force: true); #expect(m.rating(try #require(m.catalogue.song(s.id))) == 2 && m.outbox.rated.isEmpty)
        b.mock.setReachable(false)
        m.rate([s], 0); await m.syncMarks(); #expect(m.rating(s) == 0 && b.mock.ratings[s.id] == 2)
        await m.flush(); m.stop(); b.mock.setReachable(true)
        let again = try await b.open()
        #expect(await soon { b.mock.ratings[s.id] == nil }); #expect(again.rating(s) == 0)
        again.stop()
    }

    @Test func theSoundPathSaysWhatHappens() {
        let flac = SongRef(id: "a", duration: 1, suffix: "flac", size: 1, kbps: 900, sampleRate: 44_100, bitDepth: 16)
        let built = OutputInfo(name: "Speakers", kind: .builtIn, rate: 48_000), wired = OutputInfo(name: "Converter", kind: .wired, rate: 44_100)
        let f = SoundFormat(codec: "FLAC", rate: 44_100, bits: 16, channels: 2)
        let exact = SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: wired)
        #expect(exact.isExact && exact.line == "FLAC, 44.1 kHz, 16 bit")
        let converted = SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: built)
        #expect(!converted.isExact && converted.steps.last?.note == "The system converts 44.1 kHz to 48 kHz")
        #expect(!SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: wired, volume: 0.5).isExact)
        // The same ending for two formats.
        let bought = SongRef(id: "b", duration: 1, suffix: "m4a", size: 1, kbps: 256, sampleRate: 44_100, bitDepth: 16), ripped = SongRef(id: "c", duration: 1, suffix: "m4a", size: 1, kbps: 870, sampleRate: 44_100, bitDepth: 16)
        #expect(SoundPath(song: bought, rendition: .original, format: f, isLevelled: false, isHere: true, output: wired).line == "AAC, 44.1 kHz, 256 kbit/s")
        #expect(SoundPath(song: ripped, rendition: .original, format: f, isLevelled: false, isHere: true, output: wired).line == "Apple Lossless, 44.1 kHz, 16 bit")
        let small = SoundPath(song: flac, rendition: .transcoded(.opus, kbps: 128), format: .init(codec: "Opus", rate: 48_000, bits: nil, channels: 2), isLevelled: false, isHere: false, output: built)
        #expect(small.line == "Opus, 128 kbit/s" && small.story == "because the connection is slow or you chose it. Your file is FLAC." && small.steps[0].text == "FLAC, 44.1 kHz, 16 bit" && !small.isExact)
        let ears = SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: .init(name: "Headphones", kind: .bluetooth, rate: nil))
        #expect(!ears.isExact)
    }

    /// Songs named by letters, to read the order at a glance.
    private func refs(_ names: String) -> [SongRef] { names.map { SongRef(id: String($0), duration: 100, suffix: "flac", size: 1, kbps: 1, sampleRate: 44_100, bitDepth: 16) } }
    private func order(_ q: AppCore.PlayQueue) -> String { "\(q.current?.songID ?? "-") | \(q.added.map(\.songID).joined()) | \(q.rest.map(\.songID).joined())" }

    @Test func theOrderOfTheQueue() {
        let list = QueueSource(.playlist, id: "p", title: "P")
        var q = AppCore.PlayQueue()
        q.play(list, refs("abcde"), at: 1)
        #expect(order(q) == "b |  | cde" && q.index == 1)
        // Play Next goes to the top of the added songs, Add to Queue to their bottom, the playlist follows.
        q.addToQueue(refs("1")); q.addToQueue(refs("2")); q.playNext(refs("3")); q.playNext(refs("45"))
        #expect(order(q) == "b | 45312 | cde")
        #expect(q.items.map(\.song.id).joined() == "ab45312cde")
        // One of the added songs: the others stay.
        q.go(to: q.added[2].id); #expect(order(q) == "3 | 4512 | cde")
        // One further down the playlist: what lies between is skipped, the added songs aren't.
        q.go(to: q.rest[1].id); #expect(order(q) == "d | 4512 | e")
        // Going back.
        q.go(to: q.played.last!.id); #expect(order(q) == "c | 4512 | de")
        q.go(to: q.played.last!.id); #expect(order(q) == "3 | 4512 | cde")
        // Another playlist takes the place of the rest only.
        q.play(QueueSource(.album, id: "x", title: "X"), refs("xyz")); #expect(order(q) == "x | 4512 | yz" && q.source?.id == "x")
        q.remove([q.added[0].id, q.rest[0].id]); #expect(order(q) == "x | 512 | z")
        q.move([q.rest[0].id], toAdded: true, before: q.added[1].id); #expect(order(q) == "x | 5z12 | " && q.added[1].isAdded)
        q.clearAdded(); #expect(order(q) == "x |  | ")
        // Into an empty queue the first one plays.
        var e = AppCore.PlayQueue(); e.addToQueue(refs("ab")); #expect(order(e) == "a | b | ")
    }

    @Test func shufflingAndRepeating() {
        var q = AppCore.PlayQueue(); let many = (0..<50).map { SongRef(id: "\($0)", duration: 1, suffix: "flac", size: 1, kbps: 1, sampleRate: 1, bitDepth: 16) }
        q.play(QueueSource(.playlist, id: "p", title: ""), many, at: 9); q.playNext(refs("a"))
        let before = q.rest.map(\.songID)
        q.setShuffled(true); #expect(q.rest.map(\.songID) != before && Set(q.rest.map(\.songID)) == Set(before) && q.added.map(\.songID) == ["a"])
        q.setShuffled(false); #expect(q.rest.map(\.songID) == before)
        q.shuffle(QueueSource(.playlist, id: "p", title: ""), many); #expect(q.rest.count == 49 && q.isShuffled && q.added.map(\.songID) == ["a"])
        // At the end with repeat on it begins again, without the song that was added once.
        var r = AppCore.PlayQueue(); r.play(QueueSource(.album, id: "", title: ""), refs("ab")); r.addToQueue(refs("1"))
        r.go(to: r.added[0].id); r.go(to: r.rest[0].id); r.startOver(at: r.played[0].id)
        #expect(order(r) == "a |  | b")
    }

    @Test func thePlayerFollowsTheQueue() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        m.change { $0.loadsRecent = false }
        let p = try #require(m.playlists.first), songs = m.songs(p), extra = try #require(m.catalogue.albums.first { $0.name == "Slack Water" }).songs
        await m.play(QueueSource(.playlist, id: p.id, title: p.name), songs)
        await m.pause()
        await m.addToQueue([extra[0]]); await m.playNext([extra[1]])
        let expected = [songs[0], extra[1], extra[0], songs[1]].map(\.id)
        #expect(([m.queue.current!] + m.queue.upcoming).prefix(4).map(\.songID) == expected)
        // What's heard, in this order, without anybody pressing anything.
        var heard: [String] = []
        await m.resume()
        #expect(await soon(40) { if let id = m.currentSong?.id, heard.last != id { heard.append(id) }; return heard.count >= 4 })
        #expect(heard.prefix(4) == expected[...])
        #expect(m.queue.current?.songID == heard.last && m.queue.added.isEmpty)
        await m.pause()
        await m.play(extra[2].album.flatMap { n in m.catalogue.albums.first { $0.name == n } }!, from: extra[2])
        #expect(m.currentSong != nil && m.queue.current?.songID == extra[2].id)
        // The songs are two seconds long, so it would go on by itself.
        await m.pause()
        await m.jump(to: m.queue.rest[1].id); #expect(m.queue.current?.songID == extra[4].id)
        #expect(await soon { m.currentSong?.id == extra[4].id })
        await m.pause(); await m.addToQueue([songs[0]]); await m.flush(); m.stop()
        let again = try await b.open()
        #expect(await soon { again.currentSong?.id == m.queue.current?.songID })
        #expect(again.queue.added.map(\.songID) == [songs[0].id] && again.queue.source?.kind == .album && again.recent.map(\.kind) == [.album, .playlist])
    }

    @Test func aSongFromASearchPlaysInBetween() {
        var q = AppCore.PlayQueue()
        q.play(QueueSource(.playlist, id: "p", title: "P"), refs("abcd")); q.addToQueue(refs("1"))
        q.playNow(refs("x")[0]); #expect(order(q) == "x | 1 | bcd" && q.source?.id == "p" && q.items.map(\.song.id).joined() == "ax1bcd")
        // Taking back what comes next leaves the song that plays by now.
        let old = q; q.playNext(refs("2")); q.remove([q.rest[0].id]); q.go(to: q.added[0].id); q.go(to: q.added[0].id)
        #expect(order(q) == "1 |  | cd")
        q.bringBack(old); #expect(order(q) == "1 |  | bcd")
    }

    @Test func changesCanBeTakenBack() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        m.change { $0.loadsRecent = false }
        let one = m.catalogue.albums[0], two = m.catalogue.albums[1]
        // Adding to nothing makes no sound.
        await m.addToQueue([two.songs[0]]); #expect(await soon { m.currentSong?.id == two.songs[0].id } && !m.isPlaying)
        await m.undo(); #expect(m.queue.isEmpty)
        await m.play(one); await m.pause(); await m.seek(to: 1)
        #expect(await soon { m.currentSong?.id == one.songs[0].id && m.now.position == 1 })
        await m.addToQueue([two.songs[0]]); await m.playNext(Array(two.songs[1...2])); await m.clearAdded()
        await m.undo(); #expect(m.queue.added.map(\.songID) == [1, 2, 0].map { two.songs[$0].id })
        await m.undo(); #expect(m.queue.added.map(\.songID) == [two.songs[0].id])
        // Another record by mistake: back to the song, at the second it was cut off.
        await m.play(two); #expect(await soon { m.currentSong?.id == two.songs[0].id })
        await m.undo(); #expect(await soon { m.currentSong?.id == one.songs[0].id && m.now.position == 1 && m.now.phase == .paused })
        #expect(m.queue.added.count == 1 && m.queue.source?.id == one.id)

        let p = m.makePlaylist("Kitchen", Array(one.songs.prefix(3))), ids = one.songs.prefix(3).map(\.id)
        func now() -> [String] { m.playlists.first { $0.id == p.id }!.songIDs }
        m.moveSongs(at: [2], to: 0, in: p.id); #expect(now() == [ids[2], ids[0], ids[1]])
        m.add([two.songs[0]], to: p.id, at: 1); #expect(now()[1] == two.songs[0].id)
        m.removeSongs(at: [0, 2], from: p.id); #expect(now() == [two.songs[0].id, ids[1]])
        await m.undo(); await m.undo(); await m.undo(); #expect(now() == ids)
        #expect(m.saveQueue(as: "Tonight").songIDs == [one.songs[0].id, two.songs[0].id])
        m.stop()
    }

    @Test func aLateSnapshotDoesntMoveTheQueueBack() async throws {
        let b = try await Bench(), m = try await b.signedIn(), songs = m.catalogue.albums[0].songs
        m.change { $0.loadsRecent = false }
        await m.play(m.catalogue.albums[0]); await m.pause()
        #expect(await soon { m.now.current?.song.id == songs[0].id && m.now.phase == .paused })
        // It was on its way when somebody tapped another song. The songs are in the same order before and after.
        let late = m.now
        await m.jump(to: m.queue.rest[1].id); await m.pause()
        m.received(late)
        #expect(m.queue.current?.songID == songs[2].id)
        #expect(await soon { m.now.current?.song.id == songs[2].id })
        #expect(m.queue.current?.songID == songs[2].id)
        // The same after taking it back.
        let later = m.now
        await m.undo(); await m.pause(); m.received(later)
        #expect(m.queue.current?.songID == songs[0].id)
        m.stop()
    }

    /// A car only knows what it's told, so what it's told is what counts here.
    @Test func aJumpIsToldOnceAndWithoutAPause() async throws {
        var place = 60.0, motion = SystemReport.Motion.playing, told: [SystemReport.Info?] = []
        let r = SystemReport(timing: .init(check: 0.3)) {
            (.init(title: "a", artist: "b", album: "c", duration: 200, position: place, isPlaying: false, index: 0, count: 1), motion)
        } write: { told.append($0) }
        r.changed(); #expect(told.map(\.?.position) == [60] && told[0]?.isPlaying == true)
        // Back to the start: the player waits for sound, says so twice, then plays.
        place = 0; motion = .waiting; r.changed(); r.changed(); motion = .playing; r.changed()
        #expect(told.map(\.?.position) == [60, 0] && told[1]?.isPlaying == true)
        // The sound came back later than the system counts: that's put right, once.
        #expect(await soon { told.count == 3 }); try await Task.sleep(for: .seconds(0.6)); #expect(told.count == 3 && told.last??.position == 0)
        // A wait that lasts is a pause after all.
        place = 50; motion = .waiting; r.changed(); #expect(told.last??.isPlaying == true && told.count == 4)
        #expect(await soon { told.last??.isPlaying == false }); #expect(told.count == 5)
        motion = .playing; r.changed(); #expect(told.last??.isPlaying == true)
        // The same without a jump, when the network runs dry in the middle.
        motion = .waiting; r.changed(); #expect(told.count == 6)
        #expect(await soon { told.last??.isPlaying == false }); #expect(told.count == 7)
        motion = .playing; r.changed(); motion = .paused; r.changed(); #expect(told.last??.isPlaying == false)
        let n = told.count; r.changed(); try await Task.sleep(for: .seconds(0.5)); #expect(told.count == n)
        // Paused, the smallest jump counts.
        place = 50.1; r.changed(); #expect(told.count == n + 1 && told.last??.position == 50.1)
    }

    @Test func theSystemHearsOfSeeksAndOfGoingBack() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        m.change { $0.loadsRecent = false }
        var told: [SystemReport.Info] = []
        m.report = SystemReport(read: { [weak m] in m?.forSystem }) { if let i = $0 { told.append(i) } }
        let one = m.catalogue.albums[0]
        await m.play(one); #expect(await soon { m.now.phase == .playing })
        await m.pause(); #expect(await soon { told.last?.isPlaying == false })
        await m.seek(to: 1); #expect(await soon { told.last?.position == 1 })
        #expect(told.last?.title == one.songs[0].title)
        await m.previous(); #expect(await soon { told.last?.position == 0 && told.last?.index == 0 })
        m.stop()
    }

    @Test func listeningIntoASongLeavesTheMusicWhereItWas() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        m.change { $0.loadsRecent = false }
        let one = m.catalogue.albums[0], two = m.catalogue.albums[1]
        await m.play(one); await m.pause(); await m.seek(to: 1); await m.setRepeat(.all)
        #expect(await soon { m.now.position == 1 && m.now.repeat == .all })
        let queue = m.queue
        await m.listen(to: two.songs[0]); #expect(await soon { m.preview?.now.phase == .playing })
        #expect(m.currentSong?.id == one.songs[0].id && m.queue == queue && !m.isPlaying)
        await m.addToQueue([two.songs[1]])
        // Another one, and then to its end: the music is back where it was.
        await m.listen(to: two.songs[2])
        #expect(await soon { m.preview == nil && m.now.position == 1 && m.now.phase == .paused && m.now.items.map(\.id) == m.queue.items.map(\.id) })
        #expect(m.queue.added.map(\.songID) == [two.songs[1].id] && m.now.repeat == .all)
        #expect(!m.history.plays.contains { $0.albumID == two.id })
        // Play goes back to the music as well.
        await m.listen(to: two.songs[0]); await m.toggle()
        #expect(await soon { m.preview == nil && m.isPlaying && m.currentSong?.id == one.songs[0].id })
        m.stop()
    }

    @Test func suggestionsAreOffUntilSomebodyChooses() async throws {
        let b = try await Bench(), m = try await b.signedIn(), p = m.makePlaylist("Late", [m.catalogue.albums[0].songs[0]])
        await m.suggest(for: p.id); #expect(m.suggesting == nil && !m.canSuggest)
        // Settings of a version that could ask an address of its own.
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"volume":0.5,"suggestions":{"kind":"address","address":"http://127.0.0.1","model":"m"}}"#.utf8))
        #expect(old.suggestions.kind == .off && old.volume == 0.5)
        m.stop()
    }

    @Test func playlistsLiveOnTheServer() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let songs = m.catalogue.albums[0].songs, before = b.mock.playlists.count
        func there(_ name: String) -> [String]? { b.mock.playlists.first { $0.name == name }?.songIDs }
        let p = m.makePlaylist("Kitchen", [songs[0]])
        m.add([songs[1], songs[2]], to: p.id)
        #expect(m.playlists.first?.isWaiting == true && m.songs(m.playlists[0]).count == 3)
        #expect(await soon { there("Kitchen") == songs.prefix(3).map(\.id) && m.playlists[0].isWaiting == false })
        #expect(m.playlists[0].id == p.id && b.mock.playlists.count == before + 1)
        m.changePlaylist(p.id) { $0.songIDs.swapAt(0, 2); $0.name = "Kitchen, late" }
        #expect(await soon { there("Kitchen, late") == [2, 1, 0].map { songs[$0].id } })
        // Hundreds of songs, some twice, and none at all.
        let many = (0..<600).map { songs[$0 % songs.count].id }
        m.changePlaylist(p.id) { $0.songIDs = many }
        #expect(await soon { there("Kitchen, late") == many })
        m.changePlaylist(p.id) { $0.songIDs = [] }
        #expect(await soon { there("Kitchen, late") == [] })
        m.changePlaylist(p.id) { $0.songIDs = [songs[0].id] }
        await m.keep(QueueSource(.playlist, id: p.id, title: ""))
        #expect(await soon { m.presence(QueueSource(.playlist, id: p.id, title: "")) == .kept })

        // Without a connection everything works, and arrives later.
        #expect(await soon { !m.playlists[0].isWaiting })
        b.mock.setReachable(false); await m.refresh()
        m.add([songs[4]], to: p.id); let q = m.makePlaylist("On the train", [songs[5]])
        #expect(m.playlists.count { $0.isWaiting } == 2)
        await m.flush(); m.stop()
        let again = try await b.open()
        #expect(again.playlists.count { $0.isWaiting } == 2 && again.playlists.first?.id == q.id)
        b.mock.setReachable(true); await again.refresh()
        #expect(there("Kitchen, late") == [songs[0].id, songs[4].id] && there("On the train") == [songs[5].id])
        #expect(!again.playlists.contains { $0.isWaiting })
        await again.deletePlaylist(p.id); await again.deletePlaylist(q.id)
        #expect(await soon { b.mock.playlists.count == before } && again.kept.isEmpty && again.playlists.count == before)
        again.stop()
    }

    @Test func playlistsOfOthersStayOut() async throws {
        let b = try await Bench(), m = try await b.signedIn(), songs = m.catalogue.albums[0].songs
        let p = m.makePlaylist("Theirs", [songs[0]]), q = m.makePlaylist("Mine", [songs[1]])
        let theirs = QueueSource(.playlist, id: p.id, title: "")
        #expect(await soon { m.playlists.allSatisfy { !$0.isWaiting } })
        m.note(theirs); await m.keep(theirs)
        // One that an earlier version took in, changed here and not sent yet.
        b.mock.setReachable(false); await m.refresh()
        m.add([songs[2]], to: p.id)
        b.mock.setOwner("other", ofPlaylist: "Theirs"); b.mock.setOwner("Demo", ofPlaylist: "Mine")
        b.mock.setReachable(true); await m.refresh()
        #expect(!m.playlists.contains { $0.name == "Theirs" } && m.playlists.contains { $0.id == q.id } && m.kept.isEmpty && !m.recent.contains(theirs))
        #expect(b.mock.playlists.filter { $0.name == "Theirs" }.map(\.songIDs) == [[songs[0].id]], "it stays on the server as it was")
        await m.refresh(); #expect(!m.playlists.contains { $0.name == "Theirs" })
        await m.flush(); m.stop()
        let again = try await b.open(); #expect(!again.playlists.contains { $0.name == "Theirs" }); again.stop()
    }

    @Test func playlistsOthersShareStayInStep() async throws {
        let b = try await Bench(); b.mock.setSharing(with: ["Ben", "Anna"])
        let songs = b.mock.songs(8), id = b.mock.share("Loud", from: "Ben", songs: Array(songs.prefix(3))), m = try await b.signedIn()
        func there() -> [String] { b.mock.playlists.first { $0.id == id }?.songIDs ?? [] }
        func here() -> SavedPlaylist { m.list(id) ?? SavedPlaylist(id: "gone", name: "", songIDs: []) }
        #expect(!m.playlists.contains { $0.id == id } && m.theirs.map(\.id) == [id] && m.addable.contains { $0.id == id })
        #expect(here().from?.owner.name == "Ben" && here().from?.fresh == [] && !here().isWaiting)
        #expect(m.adders(here())?.map(\.name) == ["Ben", "Ben", "Ben"])

        // What Ben adds comes by itself and is new until somebody looks.
        b.mock.add([songs[3]], to: id, as: "ben"); await m.refresh()
        #expect(here().songIDs == Array(songs.prefix(4)) && here().from?.fresh == [3])
        m.saw(here()); #expect(await soon { m.list(id)?.from?.fresh == [] })

        // What's added here shows at once, in order, and arrives.
        for s in songs[4...6] { m.add([m.catalogue.song(s)!], to: id) }
        #expect(here().songIDs == Array(songs.prefix(7)) && m.canRemove(at: 5, from: here()) && !m.canRemove(at: 0, from: here()))
        #expect(await soon { there() == Array(songs.prefix(7)) })
        #expect(m.adders(here())?.map(\.name) == ["Ben", "Ben", "Ben", "Ben", "", "", ""])
        // Only one's own go.
        m.removeSongs(at: [0, 5], from: id)
        #expect(await soon { there() == Array(songs[0...4]) + [songs[6]] }); #expect(here().songIDs == there())
        await m.undo(); #expect(await soon { there() == Array(songs[0...4]) + [songs[6], songs[5]] })
        await m.undo(); #expect(await soon { there() == Array(songs[0...5]).filter { $0 != songs[6] } })
        #expect(await soon { here().songIDs == there() })

        // A plugin that's away takes nothing away, and what couldn't be added goes again.
        b.mock.setSharingAway(true); await m.refresh(); #expect(m.theirs.count == 1)
        let before = there(); m.add([m.catalogue.song(songs[7])!], to: id)
        #expect(here().songIDs.last == songs[7]); #expect(await soon { m.notice != nil && m.list(id)?.songIDs == before })
        b.mock.setSharingAway(false); await m.refresh(); #expect(there() == before)

        // It's there without a connection as well, and a download ends with the sharing.
        let source = QueueSource(.playlist, id: id, title: ""); m.note(source); await m.keep(source)
        #expect(m.keptWholes.map(\.id) == [id] && m.recentSources.contains(source))
        await m.flush(); m.stop()
        b.mock.setReachable(false); let again = try await b.open()
        #expect(again.theirs.map(\.id) == [id] && !again.songs(source).isEmpty)
        b.mock.setReachable(true); await again.refresh()
        b.mock.stopSharing(id); await again.refresh()
        #expect(again.theirs.isEmpty && again.kept.isEmpty && !again.recentSources.contains(source) && there() == before)
        again.stop()
    }

    @Test func theButtonOfAPageAlsoPauses() async throws {
        let b = try await Bench(), m = try await b.signedIn(speed: 1), a = m.catalogue.albums[0], other = m.catalogue.albums[1]
        let one = QueueSource(.album, id: a.id, title: a.name), two = QueueSource(.album, id: other.id, title: other.name)
        await m.playOrPause(one, a.songs); #expect(await soon { m.plays(one) }); #expect(!m.isOn(two))
        await m.playOrPause(QueueSource(.album, id: a.id, title: "Renamed since"), a.songs)
        #expect(await soon { m.now.phase == .paused }); #expect(m.isOn(one) && !m.plays(one))
        let song = m.queue.current?.id
        await m.playOrPause(one, a.songs); #expect(await soon { m.plays(one) }); #expect(m.queue.current?.id == song, "it goes on and doesn't begin again")
        await m.playOrPause(two, other.songs); #expect(await soon { m.plays(two) }); #expect(!m.isOn(one))
        m.stop()
    }

    @Test func sharingOnesOwnPlaylist() async throws {
        let b = try await Bench(); b.mock.setSharing(with: ["Ben", "Anna"])
        let m = try await b.signedIn(), songs = b.mock.songs(4), p = m.makePlaylist("Mine", songs.prefix(2).compactMap(m.catalogue.song))
        #expect(!m.canShare(p), "it isn't on the server yet")
        #expect(await soon { m.playlists.first { $0.id == p.id }.map(m.canShare) == true })
        func here() -> SavedPlaylist { m.list(p.id) ?? SavedPlaylist(id: "gone", name: "", songIDs: []) }
        let id = try #require(here().server?.id), ben = try #require(m.people.first { $0.name == "Ben" })
        #expect(m.adders(here()) == nil)
        #expect(await m.share(here(), with: ben, role: .listen)); #expect(b.mock.sharing(id) == ["ben listen"])
        #expect(await m.share(here(), with: ben, role: .add)); #expect(b.mock.sharing(id) == ["ben add"])
        b.mock.add([songs[2]], to: id, as: "ben"); await m.refresh()
        #expect(here().songIDs == Array(songs.prefix(3)) && m.adders(here())?.map(\.name) == ["", "", "Ben"] && m.sharedWith(here()).map(\.added) == [1])
        // The owner takes out anything.
        #expect(m.canRemove(at: 2, from: here()))
        #expect(await m.stopSharing(here(), with: ben)); #expect(b.mock.sharing(id) == [] && m.sharedWith(here()).isEmpty)
        #expect(here().songIDs.count == 3, "what Ben added stays")

        // Leaving changes nothing for the owner.
        let other = b.mock.share("Quiet", from: "Anna", role: "listen", songs: songs); await m.refresh()
        let q = try #require(m.list(other)); #expect(!q.takesSongs && !m.addable.contains(q))
        m.add([m.catalogue.song(songs[0])!], to: other); #expect(m.list(other)?.songIDs == songs)
        #expect(await m.leave(q)); #expect(m.list(other) == nil && b.mock.playlists.contains { $0.id == other })
        // A server without it shows nothing of it.
        b.mock.setSharing(with: nil); await m.refresh(); #expect(!m.canShare(here()) && m.people.isEmpty)
        m.stop()
    }

    @Test func playlistsOfOthersStayOutBehindAProxy() async throws {
        let mock = MockNavidrome(catalogue: .shortSongs, signIn: .proxy), address = try await mock.start(), all = mock.playlists
        mock.setOwner("other", ofPlaylist: all[0].name)
        let m = try AppModel(folder: FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)"), output: SilentOutput(speed: 20), network: NetworkWatch(monitored: false), secrets: NoSecrets(), system: false, access: .personal)
        await m.start(); #expect(await m.use(Server(address: address), secret: nil) == nil)
        #expect(all.count > 1 && Set(m.playlists.map(\.name)) == Set(all.dropFirst().map(\.name)))
        m.stop()
    }

    @Test func twoDevicesChangeOnePlaylist() async throws {
        let b = try await Bench(), phone = try await b.signedIn(), songs = phone.catalogue.albums[0].songs.map(\.id)
        let id = phone.makePlaylist("Both").id; phone.changePlaylist(id) { $0.songIDs = Array(songs[0..<3]) }
        await phone.syncPlaylists()
        let mac = try await b.open(b.folder.appending(path: "mac")); #expect(await mac.use(b.server, secret: "demo") == nil)
        let other = try #require(mac.playlists.first { $0.name == "Both" }).id
        #expect(mac.playlists.first { $0.id == other }?.songIDs == Array(songs[0..<3]))
        phone.changePlaylist(id) { $0.songIDs = [songs[1], songs[0], songs[2], songs[3]] }
        mac.changePlaylist(other) { $0.songIDs = [songs[0], songs[4], songs[1]] }
        await phone.syncPlaylists(); await mac.syncPlaylists(); await phone.syncPlaylists()
        let end = phone.playlists.first { $0.id == id }?.songIDs
        #expect(end == mac.playlists.first { $0.id == other }?.songIDs && Set(end ?? []) == Set([0, 1, 3, 4].map { songs[$0] }) && end?.count == 4)
        // Deleted there while it's changed here: the change isn't lost. Deleted there and untouched here: gone.
        await mac.deletePlaylist(other); phone.changePlaylist(id) { $0.songIDs.removeLast() }
        await mac.syncPlaylists(); #expect(!b.mock.playlists.contains { $0.name == "Both" })
        await phone.syncPlaylists(); await mac.syncPlaylists()
        #expect(b.mock.playlists.count { $0.name == "Both" } == 1 && phone.playlists.contains { $0.id == id })
        await phone.deletePlaylist(id); await phone.syncPlaylists(); await mac.syncPlaylists()
        #expect(!mac.playlists.contains { $0.name == "Both" })
        phone.stop(); mac.stop()
    }

    @Test func changesFromElsewhereShowUpByThemselves() async throws {
        let b = try await Bench(), mac = try await b.signedIn(), songs = mac.catalogue.albums[0].songs.map(\.id)
        let id = mac.makePlaylist("Shared").id; mac.changePlaylist(id) { $0.songIDs = Array(songs[0..<2]) }
        await mac.syncPlaylists()
        let phone = try await b.open(b.folder.appending(path: "phone")); #expect(await phone.use(b.server, secret: "demo") == nil)
        func there() -> SavedPlaylist? { phone.playlists.first { $0.name.hasPrefix("Shared") } }
        #expect(there()?.songIDs == Array(songs[0..<2]))
        phone.watch(every: .milliseconds(50))
        // Added to, renamed, loved and deleted on the Mac. Nobody touches the phone.
        mac.changePlaylist(id) { $0.name = "Shared list"; $0.songIDs.append(songs[2]) }
        await mac.syncPlaylists()
        #expect(await soon { there()?.name == "Shared list" && there()?.songIDs == Array(songs[0..<3]) })
        let writer = Client(server: b.server.address, credentials: b.server.credentials("demo"), access: .personal)
        try await writer.star(songs: [songs[3]])
        #expect(await soon { phone.hearts.ids.contains(songs[3]) })
        await mac.deletePlaylist(id); await mac.syncPlaylists()
        #expect(await soon { there() == nil })
        // The server goes away and comes back.
        b.mock.setReachable(false); #expect(await soon { phone.connection.isUnreachable })
        b.mock.setReachable(true); phone.watch(every: .milliseconds(50)); #expect(await soon { phone.connection == .connected })
        // Nobody looks, so nobody asks.
        mac.stop(); phone.watch(every: nil)
        // What was asked before may still finish, and then it's quiet.
        var isQuiet = false
        for _ in 0..<40 where !isQuiet { b.mock.clearRequests(); try await Task.sleep(for: .milliseconds(400)); isQuiet = b.mock.requests.isEmpty }
        #expect(isQuiet)
        phone.stop()
    }

    @Test func aQuietLookReadsTheAlbumsOnlyWhenItHasTo() async throws {
        let b = try await Bench(), m = try await b.signedIn(), n = m.catalogue.songCount
        func scan(_ day: Int, _ count: Int, scanning: Bool = false) {
            let s = "{\"subsonic-response\":{\"status\":\"ok\",\"version\":\"1.16.1\",\"type\":\"navidrome\",\"openSubsonic\":true,\"scanStatus\":{\"scanning\":\(scanning),\"count\":\(count),\"lastScan\":\"2026-12-\(day)T03:00:00Z\"}}}"
            b.mock.setResponse(HTTPResponse(type: "application/json", body: Data(s.utf8)), for: "getScanStatus")
        }
        func look() async -> Int { b.mock.clearRequests(); await m.refresh(isQuiet: true); return b.mock.requests.count { $0.endpoint == "getAlbum" } }
        #expect(await look() == 0)
        // A scan that found as many songs as before can wait; one that's still running too.
        scan(29, n); #expect(await look() == 0)
        scan(29, n + 1, scanning: true); #expect(await look() == 0)
        scan(29, n + 1); #expect(await look() > 0)
        #expect(await look() == 0)
        // Whoever asks by hand gets the changed tags at once.
        scan(30, n + 1); b.mock.clearRequests(); await m.refresh(); #expect(b.mock.requests.contains { $0.endpoint == "getAlbum" })
        m.stop()
    }

    @Test func anAnswerThatNeverCameIsntSomebodyElsesChange() async throws {
        let b = try await Bench(), m = try await b.signedIn(), songs = m.catalogue.albums[0].songs.map(\.id)
        let id = m.makePlaylist("Tunnel").id; m.changePlaylist(id) { $0.songIDs = Array(songs[0..<3]) }
        // Every change syncs by itself half a second later. On a slow machine that lands in the middle of the next step.
        m.sending?.cancel()
        await m.syncPlaylists()
        // The server took a change, and the answer got lost.
        let there = try #require(m.allPlaylists.first { $0.id == id }?.server?.id), writer = Client(server: b.server.address, credentials: b.server.credentials("demo"), access: .personal)
        try await writer.replacePlaylist(id: there, songIDs: [songs[2], songs[4]])
        let i = try #require(m.allPlaylists.firstIndex { $0.id == id }); m.allPlaylists[i].sent = .init(id: there, name: "Tunnel", songIDs: [songs[2], songs[4]], comment: nil, changed: nil)
        m.changePlaylist(id) { $0.songIDs = [] }; m.sending?.cancel()
        await m.syncPlaylists()
        #expect(b.mock.playlists.first { $0.id == there }?.songIDs == [])
        // The same for a new one: it isn't made twice.
        let new = m.makePlaylist("Tunnel two").id; m.sending?.cancel(); _ = try await writer.createPlaylist(name: "Tunnel two", songIDs: [songs[0]])
        m.changePlaylist(new) { $0.songIDs = [songs[0], songs[1]]; $0.wasSent = true }; m.sending?.cancel()
        await m.syncPlaylists()
        #expect(b.mock.playlists.filter { $0.name == "Tunnel two" }.map(\.songIDs) == [[songs[0], songs[1]]])
        m.stop()
    }

    @Test func mergingPlaylists() {
        func m(_ b: String, _ mine: String, _ theirs: String) -> String { SavedPlaylist.merge(base: b.map(String.init), mine: mine.map(String.init), theirs: theirs.map(String.init)).joined() }
        #expect(m("abc", "abc", "cx") == "cx" && m("abc", "ba", "abc") == "ba" && m("abc", "abd", "abd") == "abd")
        #expect(m("abc", "cba", "axbc") == "cbax")
        #expect(m("abc", "abcy", "ab") == "aby")
        #expect(m("abc", "abcy", "xabc") == "xabcy")
        #expect(m("abc", "abcn", "abcn") == "abcn" && m("abc", "nabc", "abcnz") == "nzabc")
        #expect(m("aba", "abac", "ab") == "abc" && m("", "ab", "cd") == "cdab")
    }

    @Test func withoutAccessNothingIsWritten() async throws {
        let b = try await Bench(), before = b.mock.playlists
        let m = try AppModel(folder: b.folder, output: SilentOutput(), network: b.network, secrets: b.secrets, system: false)
        await m.start(); #expect(await m.use(b.server, secret: "demo") == nil)
        let stars = b.mock.stars, ratings = b.mock.ratings, song = m.lovedSongs[0]; m.love([song], false); m.rate([song], 5); m.count(song.id, at: .now); await m.syncMarks()
        #expect(b.mock.stars == stars && b.mock.ratings == ratings && b.mock.scrobbles.isEmpty && m.outbox.plays.isEmpty)
        m.makePlaylist("Here only"); await m.deletePlaylist(m.playlists[1].id); await m.syncPlaylists()
        #expect(b.mock.playlists == before && m.playlists.first?.isWaiting == true)
        m.stop()
    }

    @Test func volumeIsRememberedAndMutingBringsItBack() async throws {
        let b = try await Bench(), out = SilentOutput()
        let m = try AppModel(folder: b.folder, output: out, network: b.network, secrets: b.secrets, system: false)
        m.setVolume(0.5); #expect(m.volume == 0.5)
        #if os(macOS)
        #expect(out.volume == 0.125)
        #endif
        m.toggleMute(); #expect(m.volume == 0 && out.volume == 0)
        m.toggleMute(); #expect(m.volume == 0.5)
        m.setVolume(7); #expect(m.volume == 1 && out.volume == 1)
        m.setVolume(0.5); await m.flush()
        let again = try AppModel(folder: b.folder, output: SilentOutput(), network: b.network, secrets: b.secrets, system: false)
        #expect(again.volume == 0.5)
    }

    @Test func addressesAsPeopleTypeThem() {
        #expect(Server.address(from: " music.example.org/ ")?.absoluteString == "https://music.example.org")
        #expect(Server.address(from: "http://nas.local:4533/rest")?.absoluteString == "http://nas.local:4533")
        #expect(Server.address(from: "ftp://x") == nil && Server.address(from: "") == nil)
    }
}

@MainActor @Suite struct HeartTests {
    @Test func favoritesAreStarsOnTheServer() async throws {
        let b = try await Bench(), m = try await b.signedIn(), stars = m.lovedSongs
        #expect(!stars.isEmpty, "the server's stars are read")
        let plain = m.catalogue.albums.flatMap(\.songs).filter { !m.isLoved($0) }, a = plain[0], c = plain[1]
        // By itself, a moment after the tap. Nothing but songs are touched.
        let others = b.mock.stars.subtracting(stars.map(\.id))
        m.love([a], true); m.love([stars[0]], false)
        #expect(m.lovedSongs.first == a && !m.isLoved(stars[0]))
        #expect(await soon { b.mock.stars.contains(a.id) && !b.mock.stars.contains(stars[0].id) })
        #expect(others.isSubset(of: b.mock.stars))
        await m.syncMarks()
        #expect(m.hearts.given.isEmpty && m.hearts.taken.isEmpty && m.isLoved(a) && !m.isLoved(stars[0]))

        // Another device sees them, and what it changes arrives here.
        let two = try await b.open(FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)"))
        #expect(await two.use(b.server, secret: "demo") == nil)
        #expect(Set(two.lovedSongs.map(\.id)) == Set(m.lovedSongs.map(\.id)))
        two.love([a], false); two.love([c], true); await two.syncMarks(); await m.syncMarks()
        #expect(!m.isLoved(a) && m.isLoved(c))

        // Without the server they wait, also through a restart.
        b.mock.setReachable(false)
        m.love([a], true); m.love([c], false); await m.syncMarks()
        #expect(m.isLoved(a) && !m.isLoved(c) && !b.mock.stars.contains(a.id))
        await m.flush(); m.stop()
        b.mock.setReachable(true)
        let again = try await b.open()
        #expect(again.isLoved(a) && !again.isLoved(c))
        #expect(await soon { b.mock.stars.contains(a.id) && !b.mock.stars.contains(c.id) })
        again.stop(); two.stop()
    }

    @Test func heartsSurviveLostAnswersAndMissingSongs() async throws {
        let b = try await Bench(), m = try await b.signedIn(), plain = m.catalogue.albums.flatMap(\.songs).filter { !m.isLoved($0) }
        let writer = Client(server: b.server.address, credentials: b.server.credentials("demo"), access: .personal)
        // The server took the star, the answer got lost, and then somebody took the heart back.
        m.love([plain[0]], true); m.sendingMarks?.cancel(); try await writer.star(songs: [plain[0].id])
        m.love([plain[0]], false); await m.syncMarks()
        #expect(!b.mock.stars.contains(plain[0].id) && !m.isLoved(plain[0]))
        // The same the other way round.
        let loved = m.lovedSongs[0]
        m.love([loved], false); m.sendingMarks?.cancel(); try await writer.unstar(songs: [loved.id])
        m.love([loved], true); await m.syncMarks()
        #expect(b.mock.stars.contains(loved.id) && m.isLoved(loved))
        // A song the server no longer has doesn't hold up the others.
        m.hearts.set(true, "gone", .distantPast); m.love([plain[1], plain[2]], true); await m.syncMarks()
        #expect(b.mock.stars.isSuperset(of: [plain[1].id, plain[2].id]) && m.hearts.given.isEmpty && !m.hearts.contains("gone"))
        m.stop()
    }

    @Test func aChangeOfMindWhileAHeartIsOnItsWay() {
        var h = Hearts(); let t = Date(timeIntervalSince1970: 1000)
        h.set(true, "a", t); let sent = h
        h.set(false, "a", t + 1); h.sent(true, ["a"], sent)
        #expect(!h.contains("a") && h.taken == ["a"], "the star that just arrived still has to go")
        let second = h; h.set(true, "a", t + 2); h.sent(false, ["a"], second)
        #expect(h.contains("a") && h.given["a"] != nil)
        h.settle(on: ["a": t + 3]); #expect(h.contains("a") && h.given.isEmpty && h.taken.isEmpty)
    }

    @Test func picksAreMadeOnceADay() async throws {
        let b = try await Bench(), m = try await b.signedIn(), day = Calendar.current.startOfDay(for: .now) + 43_200
        await m.settlePicks(at: day)
        let first = m.picks
        #expect(!m.pickedSongs.isEmpty && !first.albums.isEmpty)
        await m.settlePicks(at: day + 60); #expect(m.picks == first)
        // They're the same after a restart, also if a few songs were heard in between.
        await m.flush(); m.stop()
        let again = try await b.open(); #expect(again.picks == first)
        await again.settlePicks(at: day + 120); #expect(again.picks == first)
        await again.settlePicks(at: day + 86400); #expect(again.picks.songs != first.songs)
        again.stop()
    }

    @Test func whatSoundsAlikeIsAskedOnceADay() async throws {
        let b = try await Bench(), m = try await b.signedIn(), day = Calendar.current.startOfDay(for: .now) + 43_200
        func asked() -> Int { b.mock.requests.filter { $0.endpoint == "getSonicSimilarTracks" }.count }
        await m.settlePicks(at: day)
        let n = asked(); #expect(n > 0 && n <= 24 && m.sounds?.like.isEmpty == false)
        m.steer([m.pickedSongs[0]], .more); await m.settlePicks(at: day + 60)
        #expect(asked() <= n + 1, "a rating changes at most one of the songs asked about")
        // A server in trouble is asked once, and there are still picks.
        b.mock.setResponse(.init(status: 500), for: "getSonicSimilarTracks")
        let before = asked(); await m.settlePicks(at: day + 86400)
        #expect(asked() == before + 1 && m.pickedSongs.count == 25 && m.unheardAt != nil)
        await m.settlePicks(at: day + 86460); #expect(asked() == before + 1)
        m.stop()
    }

    @Test func connectingDoesntWaitForWhatSoundsAlike() async throws {
        let b = try await Bench()
        var late = HTTPResponse(status: 500); late.delay = .seconds(120); b.mock.setResponse(late, for: "getSonicSimilarTracks")
        let began = ContinuousClock.now, m = try await b.signedIn()
        #expect(m.connection == .connected && !m.pickedSongs.isEmpty && m.listening != nil && !m.listening!.isCancelled && .now - began < .seconds(100), "took \(.now - began)")
        m.stop()
    }

    /// Two devices of one person, and a server that knows what both of them did.
    @Test func everyDevicePicksTheSame() async throws {
        let b = try await Bench(), mac = try await b.signedIn(), day = Calendar.current.startOfDay(for: .now), noon = day + 43_200
        let writer = Client(server: b.server.address, credentials: b.server.credentials("demo"), access: .personal)
        let liked = try #require(mac.catalogue.albums.first { $0.name == "Low Sun Motel" }), other = try #require(mac.catalogue.albums.first { $0.name == "Glasshouse Weather" })
        for (i, s) in liked.songs.enumerated() { try await writer.scrobble([.init(songID: s.id, date: day - Double(i + 2) * 7200)]) }
        // One plays something the other never hears of by itself, and skips a few.
        for s in other.songs { mac.remember(played: .init(songID: s.id, albumID: other.id, at: day - 90_000, isWhole: true)); mac.remember(skipped: .init(songID: s.id, albumID: other.id, at: day - 80_000, isWhole: false)) }
        mac.readAt = nil; await mac.refresh(); await mac.settlePicks(at: noon)
        #expect(mac.heard?.count == liked.songs.count)
        // The other one comes later, when more was heard and loved today.
        try await writer.scrobble([.init(songID: other.songs[0].id, date: day + 60)]); try await writer.star(songs: [other.songs[1].id])
        let phone = try await b.open(b.folder.appending(path: "phone")); #expect(await phone.use(b.server, secret: "demo") == nil)
        await phone.settlePicks(at: noon + 9000)
        #expect(!phone.picks.songs.isEmpty && phone.picks == mac.picks)
        // What one of them never wants to hear is gone on both.
        let no = try #require(phone.pickedSongs.first), artist = try #require(phone.pickedSongs.first { $0.artistID != no.artistID }?.artistID)
        phone.steer([no], .never); phone.steer(artist: artist, .never)
        #expect(await soon { b.mock.ratings[no.id] == 1 && b.mock.ratings[artist] == 1 })
        for m in [mac, phone] { m.readAt = nil; await m.refresh(isQuiet: true); await m.settlePicks(at: noon + 9100) }
        #expect(mac.isNeverSuggested(no) && mac.neverSuggested.songs.map(\.id) == [no.id] && mac.neverSuggested.artists.map(\.id) == [artist])
        #expect(!mac.pickedSongs.contains { mac.isNeverSuggested($0) } && mac.pickedSongs.count == 25)
        #expect(mac.picks == phone.picks)
        // And back again, from the other one.
        mac.steer([no], .neutral); #expect(await soon { b.mock.ratings[no.id] == nil })
        phone.readAt = nil; await phone.refresh(isQuiet: true); #expect(!phone.isNeverSuggested(no))
        mac.stop(); phone.stop()
    }

    @Test func aServerWithoutAHistoryStillSteers() async throws {
        let b = try await Bench(); b.mock.setOwnInterface(false)
        let m = try await b.signedIn(), s = m.catalogue.albums[0].songs[0], artist = try #require(m.catalogue.albums[5].songs[0].artistID)
        #expect(m.heard == nil && !m.pickedSongs.isEmpty)
        m.steer([s], .less); m.steer(artist: artist, .never)
        #expect(await soon { b.mock.ratings[s.id] == 2 && b.mock.ratings[artist] == 1 })
        let phone = try await b.open(b.folder.appending(path: "phone")); #expect(await phone.use(b.server, secret: "demo") == nil)
        #expect(phone.rating(s) == 2 && phone.rating(artist: artist) == 1 && !phone.pickedSongs.contains { phone.isNeverSuggested($0) })
        // It asked once and then left it.
        #expect(b.mock.requests.filter { $0.endpoint == "login" }.count == 2)
        m.stop(); phone.stop()
    }

    @Test func steeringGoesByStars() {
        #expect([0, 3, 4, 5, 2, 1].map { Steer.more.stars(from: $0) } == [4, 4, 5, 5, 0, 2])
        #expect([0, 3, 4, 5, 2, 1].map { Steer.less.stars(from: $0) } == [2, 2, 0, 4, 2, 2])
        #expect(Steer.never.stars(from: 5) == 1 && Steer.neutral.stars(from: 1) == 0)
    }
}
