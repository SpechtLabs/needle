@testable import AppCore
import CoreMedia
import Foundation
import MockServer
import OpenSubsonic
import Playback
import Storage
import Testing

/// Swallows sound; its clock runs twenty times as fast.
final class SilentOutput: AudioOutput, @unchecked Sendable {
    private let lock = NSLock(); private var base = CMTime.zero, since: ContinuousClock.Instant?
    var volume: Float = 1
    private var time: CMTime {
        guard let since else { return base }
        let c = (ContinuousClock.now - since).components
        return base + CMTime(seconds: (Double(c.seconds) + Double(c.attoseconds) / 1e18) * 20, preferredTimescale: 1_000_000)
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

    func open() async throws -> AppModel {
        let m = try AppModel(folder: folder, output: SilentOutput(), network: network, secrets: secrets, system: false)
        await m.start()
        return m
    }
    func signedIn() async throws -> AppModel {
        let m = try await open()
        #expect(await m.use(server, secret: "demo") == nil)
        return m
    }
}

@MainActor func soon(_ seconds: Double = 8, _ what: () -> Bool) async -> Bool {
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

    @Test func theQueueComesBackAfterARestartWithoutAServer() async throws {
        let b = try await Bench(), m = try await b.signedIn()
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
        #expect(await soon { again.now.phase == .playing })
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

    @Test func whatWasHeardIsRemembered() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let a = try #require(m.catalogue.albums.first { $0.name == "Salt Year" })
        await m.play(QueueSource(.songs, title: "Two songs"), [a.songs[0], a.songs[1]])
        #expect(await soon(12) { m.history.plays.count == 1 })
        #expect(m.recentSongs().map(\.id) == [a.songs[0].id])
        // Nothing of this reaches the server.
        #expect(b.mock.scrobbles.isEmpty && b.mock.playbackReports.isEmpty)
    }

    @Test func theSoundPathSaysWhatHappens() {
        let flac = SongRef(id: "a", duration: 1, suffix: "flac", size: 1, kbps: 900, sampleRate: 44_100, bitDepth: 16)
        let built = OutputInfo(name: "Speakers", kind: .builtIn, rate: 48_000), wired = OutputInfo(name: "Converter", kind: .wired, rate: 44_100)
        let f = SoundFormat(codec: "FLAC", rate: 44_100, bits: 16, channels: 2)
        let exact = SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: wired)
        #expect(exact.isExact && exact.line == "FLAC, 44.1 kHz, 16 bit")
        let converted = SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: built)
        #expect(!converted.isExact && converted.steps.last?.note == "The system converts 44.1 kHz to 48 kHz")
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
        #expect(await soon(20) { if let id = m.currentSong?.id, heard.last != id { heard.append(id) }; return heard.count >= 4 })
        #expect(heard.prefix(4) == expected[...])
        #expect(m.queue.current?.songID == heard.last && m.queue.added.isEmpty)
        await m.pause()
        await m.play(extra[2].album.flatMap { n in m.catalogue.albums.first { $0.name == n } }!, from: extra[2])
        #expect(m.currentSong != nil && m.queue.current?.songID == extra[2].id)
        await m.jump(to: m.queue.rest[1].id); #expect(m.queue.current?.songID == extra[4].id)
        #expect(await soon { m.currentSong?.id == extra[4].id })
        await m.pause(); await m.addToQueue([songs[0]]); await m.flush(); m.stop()
        let again = try await b.open()
        #expect(await soon { again.currentSong?.id == m.queue.current?.songID })
        #expect(again.queue.added.map(\.songID) == [songs[0].id] && again.queue.source?.kind == .album && again.recent.map(\.kind) == [.album, .playlist])
    }

    @Test func ownPlaylistsStayHere() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let songs = m.catalogue.albums[0].songs, theirs = m.playlists.count
        let p = m.makePlaylist("Kitchen", [songs[0]])
        m.add([songs[1], songs[2]], to: p.id)
        m.changePlaylist(p.id) { $0.songIDs.swapAt(0, 2) }
        #expect(m.playlists.count == theirs + 1 && m.songs(m.playlists[0]).map(\.id) == [songs[2], songs[1], songs[0]].map(\.id))
        // The server's playlists can't be changed, and the server hears nothing of ours.
        let other = try #require(m.playlists.last); m.add([songs[0]], to: other.id)
        #expect(m.playlists.last == other && b.mock.playlists.count == theirs)
        await m.keep(QueueSource(.playlist, id: p.id, title: p.name))
        #expect(await soon { m.presence(QueueSource(.playlist, id: p.id, title: "")) == .kept })
        await m.flush(); m.stop()
        let again = try await b.open()
        #expect(again.playlists.first?.name == "Kitchen" && again.playlists.first?.songIDs.count == 3)
        await again.deletePlaylist(p.id); #expect(again.playlists.count == theirs && again.kept.isEmpty)
    }

    @Test func addressesAsPeopleTypeThem() {
        #expect(Server.address(from: " music.example.org/ ")?.absoluteString == "https://music.example.org")
        #expect(Server.address(from: "http://nas.local:4533/rest")?.absoluteString == "http://nas.local:4533")
        #expect(Server.address(from: "ftp://x") == nil && Server.address(from: "") == nil)
    }
}
