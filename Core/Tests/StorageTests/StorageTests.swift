import Foundation
import MockServer
@testable import Storage
import Testing

private struct Source: SongSource {
    let base: URL
    func request(for song: SongRef, as r: Rendition) -> URLRequest { URLRequest(url: base.appending(path: "\(song.id)-\(r)")) }
}

/// A store in its own folder with a server that answers every song with bytes that follow from its name.
struct Bench: Sendable {
    let server: HTTPServer, store: MusicStore, folder: URL, base: URL
    static func bytes(_ path: String, _ n: Int) -> Data { var x = UInt64(path.utf8.reduce(7) { $0 &* 31 &+ UInt64($1) }); return Data((0..<n).map { _ in x = x &* 6364136223846793005 &+ 1442695040888963407; return UInt8(x >> 56) }) }
    static func song(_ id: String, _ size: Int = 300_000) -> SongRef { SongRef(id: id, duration: 10, suffix: "flac", size: size, kbps: 900, sampleRate: 44_100, bitDepth: 16) }

    init(limit: Int = 1 << 30, size: Int = 300_000, answer: @escaping @Sendable (HTTPRequest, inout HTTPResponse) -> Void = { _, _ in }) async throws {
        server = try HTTPServer { q in
            var r = HTTPResponse(type: "audio/flac", body: Self.bytes(q.path, size))
            r.headers["Last-Modified"] = "Mon, 28 Dec 2026 17:37:31 GMT"
            if !q.path.hasSuffix("original") { r.ranges = false; r.unknownLength = true }
            answer(q, &r)
            return r
        }
        base = try await server.start()
        folder = FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)")
        store = try MusicStore(folder: folder, source: Source(base: base), limit: limit)
    }
    func again(limit: Int = 1 << 30) async throws -> MusicStore { await store.flush(); return try MusicStore(folder: folder, source: Source(base: base), limit: limit) }
}

func whole(_ f: SongFile) async throws -> Data {
    try await withCheckedThrowingContinuation { k in
        Thread.detachNewThread {
            var out = Data(), at = 0
            let p = UnsafeMutableRawPointer.allocate(byteCount: 10_000, alignment: 16); defer { p.deallocate() }
            do {
                while case let n = try f.read(at: at, count: 10_000, into: p, ticket: .init()), n > 0 { out.append(p.assumingMemoryBound(to: UInt8.self), count: n); at += n }
                k.resume(returning: out)
            } catch { k.resume(throwing: error) }
        }
    }
}

/// Returns as soon as it's true. The limit is long because GitHub's machines are slow when all tests start at once.
func eventually(_ seconds: Double = 30, _ what: () async -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < end { if await what() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return false
}

@Suite struct StorageTests {
    @Test func readsWhileArriving() async throws {
        let b = try await Bench { _, r in r.bytesPerSecond = 1_000_000 }
        let f = try await b.store.open(Bench.song("a"), as: .original)
        #expect(!f.isComplete)
        #expect(try await whole(f) == Bench.bytes("/a-original", 300_000))
        #expect(await eventually { await b.store.available("a") == .original })
    }

    @Test func resumesAfterABreak() async throws {
        let first = Counter()
        let b = try await Bench { _, r in if first.next() < 3 { r.cutAfter = 70_000 } }
        let f = try await b.store.open(Bench.song("a"), as: .original)
        #expect(try await whole(f) == Bench.bytes("/a-original", 300_000))
        #expect(b.server.log.map(\.range).filter { $0 != nil }.count == 3)
    }

    @Test func aTranscodeCantBeResumed() async throws {
        let b = try await Bench { _, r in r.cutAfter = 70_000 }
        let f = try await b.store.open(Bench.song("a"), as: .transcoded(.opus, kbps: 128))
        await #expect(throws: SongFile.ReadError.self) { try await whole(f) }
        #expect(await b.store.entry("a") == nil)
    }

    @Test func waitsForAnUnreachableServer() async throws {
        let b = try await Bench()
        b.server.setReachable(false)
        let f = try await b.store.open(Bench.song("a"), as: .original)
        try await Task.sleep(for: .milliseconds(300))
        #expect(f.received == 0)
        b.server.setReachable(true)
        #expect(try await whole(f) == Bench.bytes("/a-original", 300_000))
    }

    @Test func halfASongContinuesAfterARestart() async throws {
        let b = try await Bench(size: 600_000) { q, r in if q.headers["range"] == nil { r.bytesPerSecond = 400_000 } }
        let f = try await b.store.open(Bench.song("a", 600_000), as: .original)
        #expect(await eventually { f.received > 100_000 })
        b.server.setReachable(false)
        let next = try await b.again()
        b.server.setReachable(true)
        b.server.clearLog()
        let g = try await next.open(Bench.song("a", 600_000), as: .original)
        #expect(g.received > 100_000)
        #expect(try await whole(g) == Bench.bytes("/a-original", 600_000))
        #expect(b.server.log.allSatisfy { $0.range != nil || $0.sent < 600_000 })
    }

    @Test func aChangedSongStartsOver() async throws {
        let b = try await Bench { q, r in if q.headers["range"] != nil { r.ranges = false } else { r.cutAfter = 50_000 } }
        let f = try await b.store.open(Bench.song("a"), as: .original)
        await #expect(throws: SongFile.ReadError.self) { try await whole(f) }
        #expect(await b.store.entry("a") == nil)
    }

    @Test func anErrorDocumentIsntMusic() async throws {
        let b = try await Bench { _, r in r.type = "application/json" }
        let f = try await b.store.open(Bench.song("a"), as: .original)
        #expect(await eventually { if case .failed = f.state { true } else { false } })
    }

    @Test func theLimitRemovesTheLongestUnused() async throws {
        let b = try await Bench(limit: 700_000)
        for id in ["a", "b", "c"] {
            let f = try await b.store.open(Bench.song(id), as: .original)
            _ = try await whole(f)
            #expect(await eventually { await b.store.available(id) != nil })
            await b.store.close(f)
        }
        #expect(await b.store.available("a") == nil)
        #expect(await b.store.available("b") != nil)
        #expect(await b.store.available("c") != nil)
    }

    @Test func theLimitLeavesKeptAndPlayingSongsAlone() async throws {
        let b = try await Bench(limit: 100_000)
        try await b.store.keep(Bench.song("kept"), as: .original)
        let playing = try await b.store.open(Bench.song("playing"), as: .original)
        #expect(await eventually { await b.store.all.filter(\.isComplete).count == 2 })
        #expect(await b.store.sizes() == (300_000, 300_000))
        await b.store.close(playing)
        #expect(await b.store.available("playing") == nil)
        #expect(await b.store.available("kept") != nil)
        await b.store.release("kept")
        #expect(await b.store.available("kept") == nil)
    }

    @Test func keptSongsAreThereAfterARestart() async throws {
        let b = try await Bench()
        try await b.store.keep(Bench.song("a"), as: .original)
        #expect(await eventually { await b.store.available("a") != nil })
        b.server.setReachable(false)
        let next = try await b.again()
        let e = try #require(await next.entry("a"))
        #expect(e.isKept && e.isComplete)
        #expect(try await whole(await next.open(Bench.song("a"), as: .original)) == Bench.bytes("/a-original", 300_000))
    }

    @Test func aReaderCanGiveUp() async throws {
        let b = try await Bench { _, r in r.delay = .seconds(20) }
        let f = try await b.store.open(Bench.song("a"), as: .original), ticket = SongFile.Ticket()
        let read = Task { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Int, Error>) in
            Thread.detachNewThread { let p = UnsafeMutableRawPointer.allocate(byteCount: 10, alignment: 1); defer { p.deallocate() }
                k.resume(with: Result { try f.read(at: 0, count: 10, into: p, ticket: ticket) }) } } }
        try await Task.sleep(for: .milliseconds(50))
        f.cancel(ticket)
        await #expect(throws: SongFile.ReadError.self) { try await read.value }
    }
}

final class Counter: @unchecked Sendable { private let lock = NSLock(); private var n = 0; func next() -> Int { lock.withLock { n += 1; return n - 1 } }; var count: Int { lock.withLock { n } } 
    @Test func theCourierBringsKeptSongsAndOnlyThose() async throws {
        let slow = Counter()
        let b = try await Bench { q, r in if q.path.contains("bad") { r.type = "application/json"; r.body = Data("{}".utf8) }; if q.path.contains("slow") { _ = slow.next(); r.bytesPerSecond = 20_000 } }
        try await b.store.useCourier(.ephemeral)
        await b.store.bring(["a", "b", "bad", "slow"].map { (Bench.song($0), .original) })
        #expect(await eventually { let a = await b.store.available("a"), c = await b.store.available("b"); return a == .original && c == .original })
        let e = try #require(await b.store.entry("a")); #expect(e.isKept && e.size == 300_000)
        #expect(try await whole(try b.store.open(Bench.song("a"), as: .original)) == Bench.bytes("/a-original", 300_000))
        #expect(await b.store.entry("bad") == nil)
        // Two at a time, so the last one may still be waiting for its turn.
        #expect(await eventually { slow.count == 1 })
        // No longer wanted: the slow one ends, the others stay, and nothing that's here is fetched twice.
        await b.store.bring([(Bench.song("a"), .original), (Bench.song("b"), .original)])
        // The server writes a request down once it's over.
        #expect(await eventually { b.server.log.count == 4 })
        try await Task.sleep(for: .milliseconds(300))
        #expect(await b.store.entry("slow") == nil && b.server.log.count == 4)
        #expect(b.server.log.allSatisfy { !$0.request.path.contains("slow") || $0.sent < 300_000 })
        let again = try await b.again(); #expect(await again.available("a") == .original); #expect(await again.sizes().kept == 600_000)
    }

    @Test func aSongPlayedWhileTheCourierBringsItIsThereOnce() async throws {
        let b = try await Bench { _, r in r.bytesPerSecond = 600_000 }
        try await b.store.useCourier(.ephemeral)
        await b.store.bring([(Bench.song("a"), .original)])
        let f = try await b.store.open(Bench.song("a"), as: .original)
        #expect(try await whole(f) == Bench.bytes("/a-original", 300_000)); await b.store.close(f)
        #expect(await eventually { let e = await b.store.entry("a"); return e?.isKept == true && e?.isComplete == true })
        try await Task.sleep(for: .milliseconds(500))
        #expect(await b.store.all.count == 1); #expect(await b.store.sizes().kept == 300_000)
        let left = try FileManager.default.contentsOfDirectory(atPath: b.folder.path).filter { $0.hasSuffix("flac") }; #expect(left.count == 1)
    }
}
