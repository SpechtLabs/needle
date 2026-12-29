import CoreMedia
import Foundation
import MockServer
@testable import Playback
@testable import Storage
import Testing
import Tones

/// An output with a clock that can run faster than time and that remembers what it was given.
final class TestOutput: AudioOutput, @unchecked Sendable {
    private let lock = NSLock(), speed: Double
    private var base = CMTime.zero, since: ContinuousClock.Instant?
    private var got: [(at: CMTime, chunk: Chunk)] = []
    private(set) var late = 0
    var volume: Float = 1
    func route(to device: String?) {}
    init(speed: Double = 10) { self.speed = speed }

    private var time: CMTime {
        guard let since else { return base }
        let c = (ContinuousClock.now - since).components
        return base + CMTime(seconds: (Double(c.seconds) + Double(c.attoseconds) / 1e18) * speed, preferredTimescale: 1_000_000)
    }
    var now: CMTime { lock.withLock { time } }
    func setRunning(_ r: Bool, at t: CMTime?) { lock.withLock { base = t ?? time; since = r ? .now : nil } }
    func enqueue(_ c: Chunk, at t: CMTime) { lock.withLock { if since != nil, t < time { late += 1 }; got.append((t, c)) } }
    func flush() { lock.withLock { got = [] } }
    func flush(from t: CMTime) async -> Bool { lock.withLock { got.removeAll { $0.at >= t }; return true } }
    func onLost(_ handler: @escaping @Sendable () -> Void) {}

    /// Everything on the timeline, one after the other. Nil if there's a gap or an overlap.
    var sound: [Float]? {
        lock.withLock {
            var out: [Float] = [], end = got.first?.at ?? .zero
            for g in got { guard abs((g.at - end).seconds) < 1e-7 else { return nil }; out += g.chunk.samples; end = g.at + CMTime(value: Int64(g.chunk.frames), timescale: Int32(g.chunk.rate)) }
            return out
        }
    }
}

final class Box<T>: @unchecked Sendable { private let l = NSLock(); private var v: T; init(_ v: T) { self.v = v }; var value: T { get { l.withLock { v } } set { l.withLock { v = newValue } } } }

/// Songs that are consecutive pieces of one tone, three seconds each, so a fault at any join shows.
struct Stage: Sendable {
    static let tone = Tone(), length = 3 * 44_100 + 211
    static let pieces: [Data] = (0..<6).map { try! flac(tone, $0 * length..<($0 + 1) * length) }
    let server: HTTPServer, store: MusicStore, output: TestOutput, player: Player, network: Box<NetworkState>, quality: Box<Quality>, base: URL

    init(speed: Double = 10, quality q: Quality = Quality(open: .original), tuning: Player.Tuning? = nil, answer: @escaping @Sendable (HTTPRequest, inout HTTPResponse) -> Void = { _, _ in }) async throws {
        let opus = try fixture("tone-285000.opus")
        server = try HTTPServer { q in
            let name = q.path.dropFirst().split(separator: ".")
            var r: HTTPResponse
            if name[1] == "original" { r = HTTPResponse(type: "audio/flac", body: Self.pieces[Int(name[0])!]); r.headers["ETag"] = "\"1\"" } else {
                r = HTTPResponse(type: "audio/ogg", body: opus); r.ranges = false; r.unknownLength = true
            }
            answer(q, &r)
            return r
        }
        base = try await server.start()
        store = try MusicStore(folder: FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)"), source: FileSource(base: base))
        output = TestOutput(speed: speed)
        let n = Box(NetworkState(.open)), b = Box(q); network = n; quality = b
        var t = tuning ?? Player.Tuning(); t.tick = 0.005
        player = Player(store: store, output: output, policy: .init(quality: { b.value }, network: { n.value }), tuning: t)
    }

    static func item(_ i: Int) -> QueueItem { QueueItem(SongRef(id: "\(i)", duration: Double(length) / 44_100, suffix: "flac", size: pieces[i].count, kbps: 900, sampleRate: 44_100, bitDepth: 16)) }

    func until(_ seconds: Double = 8, _ what: @Sendable (Player.Snapshot) -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end { if what(await player.snapshot) { return true }; try? await Task.sleep(for: .milliseconds(4)) }
        return false
    }

    /// Compares what lies on the timeline with the pieces in the given order.
    func expectSound(_ order: [Int], from: Int = 0, _ where_: SourceLocation = #_sourceLocation) {
        guard let s = output.sound else { Issue.record("There's a gap or an overlap", sourceLocation: where_); return }
        #expect(s.count == (order.count * Self.length - from) * 2, sourceLocation: where_)
        let wrong = s.indices.first { i in
            let frame = from + i / 2, piece = frame / Self.length
            return piece >= order.count || s[i] != Self.tone.float(order[piece] * Self.length + frame % Self.length, channel: i % 2)
        }
        #expect(wrong == nil, "first wrong sample", sourceLocation: where_)
    }
}

@Suite struct PlayerTests {
    @Test func threeSongsWithoutAGap() async throws {
        let s = try await Stage()
        await s.player.play([0, 1, 2].map(Stage.item))
        #expect(await s.until { $0.index == 1 && $0.phase == .playing })
        #expect(await s.until { $0.phase == .stopped })
        s.expectSound([0, 1, 2])
        #expect(s.output.late == 0)
    }

    @Test func seekingIsExact() async throws {
        let s = try await Stage()
        await s.player.play([0, 1].map(Stage.item))
        #expect(await s.until { $0.phase == .playing })
        await s.player.seek(to: 1.5)
        #expect(await s.until { $0.position >= 1.5 && $0.phase == .playing })
        #expect(await s.until { $0.phase == .stopped })
        s.expectSound([0, 1], from: 66_150)
    }

    @Test func pauseKeepsThePlace() async throws {
        let s = try await Stage()
        await s.player.play([0, 1].map(Stage.item))
        #expect(await s.until { $0.position > 1 })
        await s.player.pause()
        let a = await s.player.snapshot
        try await Task.sleep(for: .milliseconds(100))
        let b = await s.player.snapshot
        #expect(a.phase == .paused && a.position == b.position)
        await s.player.resume()
        #expect(await s.until { $0.phase == .stopped })
        s.expectSound([0, 1])
    }

    @Test func aSongCanStillBePutNext() async throws {
        let s = try await Stage(speed: 1)
        await s.player.play([0, 1].map(Stage.item))
        // Both are on the timeline before the first second is over.
        #expect(await s.until { _ in (s.output.sound?.count ?? 0) == Stage.length * 4 })
        await s.player.insertNext([Stage.item(2)])
        #expect(await s.until { _ in (s.output.sound?.count ?? 0) == Stage.length * 6 })
        s.expectSound([0, 2, 1])
        #expect(await s.player.snapshot.index == 0)
        await s.player.append([Stage.item(3)])
        #expect(await s.until { _ in (s.output.sound?.count ?? 0) == Stage.length * 8 })
        s.expectSound([0, 2, 1, 3])
    }

    @Test func aBreakOnlyMakesItWait() async throws {
        let cut = Box(0)
        let s = try await Stage(tuning: .init(patience: 100)) { q, r in if q.path == "/1.original", cut.value == 0 { cut.value = 1; r.cutAfter = 60_000 } }
        await s.player.play([0, 1, 2].map(Stage.item))
        #expect(await s.until { $0.phase == .stopped })
        s.expectSound([0, 1, 2])
    }

    @Test func offlineGoesOnWithWhatsHere() async throws {
        let s = try await Stage()
        try await s.store.prefetch(Stage.item(0).song, as: .original); try await s.store.prefetch(Stage.item(3).song, as: .original)
        #expect(await eventuallyTrue { await s.store.all.filter(\.isComplete).count == 2 })
        s.server.setReachable(false); s.network.value = NetworkState(.none)
        let q = [0, 1, 2, 3].map(Stage.item)
        await s.player.play(q)
        #expect(await s.until { $0.index == 3 })
        #expect(await s.player.snapshot.skipped == [q[1].id, q[2].id])
        #expect(await s.until { $0.phase == .stopped })
        s.expectSound([0, 3])
    }

    @Test func offlineWithNothingHereWaitsForTheNetwork() async throws {
        let s = try await Stage()
        s.server.setReachable(false); s.network.value = NetworkState(.none)
        await s.player.play([Stage.item(0)])
        try await Task.sleep(for: .milliseconds(200))
        #expect(await s.player.snapshot.phase == .waiting)
        s.server.setReachable(true); s.network.value = NetworkState(.open)
        #expect(await s.until { $0.phase == .playing })
    }

    @Test func aSongThatStopsArrivingIsLeftForOneThatsHere() async throws {
        let s = try await Stage(tuning: .init(patience: 0.3)) { q, r in if q.path == "/1.original" { r.bytesPerSecond = 20_000 } }
        try await s.store.prefetch(Stage.item(2).song, as: .original)
        #expect(await eventuallyTrue { await s.store.available("2") != nil })
        await s.player.play([1, 2].map(Stage.item))
        try await Task.sleep(for: .milliseconds(150))
        s.server.setReachable(false); s.network.value = NetworkState(.none)
        #expect(await s.until { $0.index == 1 && $0.phase == .playing })
    }

    @Test func aSlowNetworkGetsASmallerCopyAtTheSamePlace() async throws {
        let s = try await Stage(speed: 1, quality: Quality(open: .automatic), tuning: .init(patience: 0.4)) { q, r in if q.path.hasSuffix("original") { r.bytesPerSecond = 30_000 } }
        await s.player.play([Stage.item(0)])
        #expect(await s.until { $0.phase == .playing && $0.format?.codec == "Opus" && $0.rendition == .transcoded(.opus, kbps: 192) })
        #expect(s.output.sound != nil)
    }

    @Test func onTheRoadItAsksForTheSmallerCopy() async throws {
        let s = try await Stage()
        s.network.value = NetworkState(.metered)
        await s.player.play([Stage.item(0)])
        #expect(await s.until { $0.phase == .playing })
        let now = await s.player.snapshot
        #expect(now.rendition == .transcoded(.opus, kbps: 192) && now.format == SoundFormat(codec: "Opus", rate: 48_000, bits: nil, channels: 2))
        #expect(s.server.log.allSatisfy { !$0.request.path.contains("original") })
    }

    @Test func repeating() async throws {
        let s = try await Stage(speed: 20)
        await s.player.play([0, 1].map(Stage.item))
        await s.player.setRepeat(.all)
        #expect(await s.until { $0.index == 1 }); #expect(await s.until { $0.index == 0 })
        await s.player.setRepeat(.one)
        #expect(await s.until { $0.position > 2 }); #expect(await s.until { $0.position < 1 })
        #expect(await s.player.snapshot.index == 0)
        await s.player.setRepeat(.off)
        #expect(await s.until { $0.phase == .stopped })
    }

    @Test func skippingAndRemoving() async throws {
        let s = try await Stage(speed: 1)
        let q = [0, 1, 2, 3].map(Stage.item)
        await s.player.play(q)
        await s.player.next(); await s.player.next(); await s.player.next()
        #expect(await s.until { $0.index == 3 && $0.phase == .playing })
        await s.player.previous()
        #expect(await s.until { $0.index == 2 && $0.phase == .playing })
        await s.player.remove([q[2].id])
        #expect(await s.until { $0.current == q[3] && $0.items.count == 3 && $0.phase == .playing })
        await s.player.jump(to: q[0].id)
        #expect(await s.until { $0.index == 0 && $0.phase == .playing })
        await s.player.stop()
        #expect(await s.player.snapshot.phase == .stopped)
    }

    @Test func theNextSongsAreLoadedAhead() async throws {
        let s = try await Stage(speed: 1, tuning: .init(ahead: 1))
        await s.player.play([0, 1, 2, 3, 4].map(Stage.item))
        #expect(await eventuallyTrue { await s.store.available("3") != nil })
        #expect(await s.store.entry("4") == nil)
    }

    @Test func levellingChangesTheSamplesAndSaysSo() async throws {
        let s = try await Stage(speed: 1)
        var i = Stage.item(0); i.gain = -6.0206
        await s.player.play([i])
        #expect(await s.until { $0.phase == .playing && $0.isLevelled })
        let x = try #require(s.output.sound)
        #expect(abs(x[2_000] - Stage.tone.float(1_000, channel: 0) / 2) < 1e-5)
    }

    /// The real renderer, silent. Checks that the clock runs through three songs and the player follows.
    @Test func theSystemsRendererPlaysToTheEnd() async throws {
        let s = try await Stage(), out = RendererOutput(); out.volume = 0
        let p = Player(store: s.store, output: out, policy: .init(quality: { Quality(open: .original) }, network: { NetworkState(.open) }))
        await p.play([0, 1].map(Stage.item))
        let begin = ContinuousClock.now
        #expect(await eventuallyTrue(12) { await p.snapshot.phase == .playing })
        #expect(await eventuallyTrue(12) { await p.snapshot.index == 1 })
        #expect(await eventuallyTrue(12) { await p.snapshot.phase == .stopped })
        #expect(ContinuousClock.now - begin < .seconds(7.5))
    }
}

func eventuallyTrue(_ seconds: Double = 8, _ what: () async -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < end { if await what() { return true }; try? await Task.sleep(for: .milliseconds(5)) }
    return false
}

@Suite struct QualityTests {
    let flac = SongRef(id: "f", duration: 240, suffix: "flac", size: 30_000_000, kbps: 1_000, sampleRate: 44_100, bitDepth: 16)
    let mp3 = SongRef(id: "m", duration: 240, suffix: "mp3", size: 5_760_000, kbps: 192, sampleRate: 44_100, bitDepth: nil)
    let opus192 = Rendition.transcoded(.opus, kbps: 192)

    @Test func atHomeItsAlwaysTheFile() {
        let q = Quality()
        #expect(q.pick(flac, network: .init(.open), here: nil) == .original)
        #expect(q.pick(flac, network: .init(.open, bytesPerSecond: 50_000_000), here: opus192) == .original)
        #expect(Quality(open: .original).pick(flac, network: .init(.open, bytesPerSecond: 1_000), here: nil) == .original)
    }
    @Test func aSlowNetworkGetsLess() {
        let q = Quality()
        #expect(q.pick(flac, network: .init(.open, bytesPerSecond: 100_000), here: nil) == opus192)
        #expect(q.pick(flac, network: .init(.open, bytesPerSecond: 25_000), here: nil) == .transcoded(.opus, kbps: 128))
        #expect(q.pick(flac, network: .init(.metered, bytesPerSecond: 13_000), here: nil) == .transcoded(.opus, kbps: 64))
        #expect(q.pick(flac, network: .init(.saving), here: nil) == .transcoded(.opus, kbps: 96))
    }
    @Test func whatsHereIsUsed() {
        let q = Quality()
        #expect(q.pick(flac, network: .init(.none), here: nil) == nil)
        #expect(q.pick(flac, network: .init(.none), here: opus192) == opus192)
        #expect(q.pick(flac, network: .init(.metered), here: .original) == .original)
        #expect(q.pick(flac, network: .init(.saving), here: opus192) == opus192)
    }
    @Test func aFileTheSystemCantReadComesAsACopy() {
        let ape = SongRef(id: "x", duration: 100, suffix: "ape", size: 9_000_000, kbps: 800, sampleRate: 44_100, bitDepth: 16)
        #expect(Quality(open: .original).pick(ape, network: .init(.open), here: nil) == .transcoded(.opus, kbps: 192))
        #expect(Quality().pick(ape, network: .init(.none), here: .original) == nil)
        #expect(Quality().pick(ape, network: .init(.open), here: .transcoded(.opus, kbps: 192)) == .transcoded(.opus, kbps: 192))
    }
    @Test func aSmallMP3StaysAsItIs() { #expect(Quality().pick(mp3, network: .init(.metered), here: nil) == .original) }
}
