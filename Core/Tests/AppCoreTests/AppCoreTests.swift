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
        await again.resume()
        #expect(await soon { again.now.phase == .playing })
    }

    @Test func keptAlbumsAreFetchedAndPlayOffline() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let a = try #require(m.catalogue.albums.first { $0.name == "Slack Water" })
        #expect(m.presence(a) == .away)
        await m.keep(a)
        #expect(await soon { m.presence(a) == .kept })
        b.mock.setReachable(false); b.network.set(reachable: false)
        #expect(await soon { m.isOffline })
        let other = try #require(m.catalogue.albums.first { $0.name == "Low Sun Motel" })
        #expect(!m.canPlay(other.songs[0]) && a.songs.allSatisfy(m.canPlay))
        await m.play(a)
        #expect(await soon { m.now.phase == .playing })
        await m.release(a)
        #expect(m.presence(a) == .here)
    }

    @Test func whatWasHeardIsRemembered() async throws {
        let b = try await Bench(), m = try await b.signedIn()
        let a = try #require(m.catalogue.albums.first { $0.name == "Salt Year" })
        await m.play([a.songs[0], a.songs[1]])
        #expect(await soon(12) { m.history.plays.count == 1 })
        #expect(m.recentAlbums().map(\.id) == [a.id])
        #expect(m.neglectedAlbums().last?.id == a.id)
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
        #expect(small.line == "Opus, 128 kbit/s" && small.steps[0].text == "FLAC, 44.1 kHz, 16 bit" && !small.isExact)
        let ears = SoundPath(song: flac, rendition: .original, format: f, isLevelled: false, isHere: true, output: .init(name: "Headphones", kind: .bluetooth, rate: nil))
        #expect(!ears.isExact)
    }

    @Test func addressesAsPeopleTypeThem() {
        #expect(Server.address(from: " music.example.org/ ")?.absoluteString == "https://music.example.org")
        #expect(Server.address(from: "http://nas.local:4533/rest")?.absoluteString == "http://nas.local:4533")
        #expect(Server.address(from: "ftp://x") == nil && Server.address(from: "") == nil)
    }
}
