import AVFoundation
import Foundation
import MockServer
@testable import Playback
@testable import Storage
import Testing
import Tones

struct FileSource: SongSource {
    let base: URL
    func request(for song: SongRef, as r: Rendition) -> URLRequest { URLRequest(url: base.appending(path: "\(song.id).\(r)")) }
}

func fixture(_ name: String) throws -> Data {
    try Data(contentsOf: Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appending(path: name))
}

func flac(_ tone: Tone, _ frames: Range<Int>) throws -> Data {
    let u = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).flac"); defer { try? FileManager.default.removeItem(at: u) }
    try tone.write(frames, to: u)
    return try Data(contentsOf: u)
}

func onThread<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { k in Thread.detachNewThread { k.resume(with: Result { try body() }) } }
}

func opened(_ data: Data, suffix: String, rate: Int = 44_100, bytesPerSecond: Int? = nil) async throws -> (SongFile, Any) {
    let server = try HTTPServer { _ in var r = HTTPResponse(type: "audio/x", body: data); r.bytesPerSecond = bytesPerSecond; return r }
    let folder = FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)")
    let store = try MusicStore(folder: folder, source: FileSource(base: try await server.start()))
    let song = SongRef(id: "x", duration: 6, suffix: suffix, size: data.count, kbps: 0, sampleRate: rate, bitDepth: nil)
    // Without somebody holding them, the server and the store are gone before the first byte.
    return (try await store.open(song, as: .original), (server, store))
}

@Suite struct ReaderTests {
    static func all(_ r: SongReader) throws -> (samples: [Float], start: Int) {
        var out: [Float] = [], start: Int?
        while let c = try r.read() { if start == nil { start = c.start }; #expect(c.start == start! + out.count / c.channels); out += c.samples }
        return (out, start ?? -1)
    }

    @Test(arguments: [(44_100.0, 16), (48_000, 24), (96_000, 24)]) func flacIsExactWhileArriving(rate: Double, bits: Int) async throws {
        let tone = Tone(rate: rate, bits: bits), n = Int(rate) * 3 + 77, data = try flac(tone, 0..<n)
        let (f, holder) = try await opened(data, suffix: "flac", rate: Int(rate), bytesPerSecond: data.count * 3)
        let result = try await onThread {
            let r = try openReader(f, ticket: .init())
            #expect(!f.isComplete)
            #expect(r.format == SoundFormat(codec: "FLAC", rate: Int(rate), bits: bits, channels: 2))
            let whole = try Self.all(r).samples
            try r.seek(to: 100_003)
            return (whole, try r.read()!)
        }
        withExtendedLifetime(holder) {}
        #expect(result.0.count == n * 2)
        #expect(result.0.indices.allSatisfy { result.0[$0] == tone.float($0 / 2, channel: $0 % 2) })
        #expect(result.1.start == 100_003)
        #expect(result.1.samples.indices.allSatisfy { result.1.samples[$0] == tone.float(100_003 + $0 / 2, channel: $0 % 2) })
    }

    #if os(macOS)
    /// The length is right, but Apple's decoder leaves out the first 128 samples. `docs/understanding/playback.md` has the measurement.
    @Test func vorbisIsDecodedAndCalledByItsName() async throws {
        let data = try fixture("tone-264600.ogg"), (f, holder) = try await opened(data, suffix: "ogg", rate: 44_100, bytesPerSecond: data.count * 3)
        let (n, name) = try await onThread { let r = try openReader(f, ticket: .init()); return (try Self.all(r).samples.count, r.format.codec) }
        withExtendedLifetime(holder) {}
        #expect(n == 264_600 * 2 && name == "Vorbis")
    }
    #endif

    @Test(arguments: [("tone-265000.mp3", "mp3", 44_100, 265_000), ("tone-285000.opus", "opus", 48_000, 285_000)])
    func paddingIsCutOff(name: String, suffix: String, rate: Int, frames: Int) async throws {
        let data = try fixture(name), (f, holder) = try await opened(data, suffix: suffix, rate: rate, bytesPerSecond: data.count * 3)
        let (whole, part) = try await onThread {
            let r = try openReader(f, ticket: .init()); let w = try Self.all(r).samples
            try r.seek(to: 100_003); let p = try #require(try r.read())
            try r.seek(to: 0); #expect(try r.read()?.start == 0)
            return (w, p)
        }
        withExtendedLifetime(holder) {}
        #expect(whole.count == frames * 2)
        // Lossy, so the samples differ, but the wave has to lie where it was: its phase gives the delay in samples.
        func late(_ s: [Float], from: Int, channel: Int, hz: Double) -> Double {
            var a = 0.0, b = 0.0
            for i in 0..<s.count / 2 { let t = 2 * .pi * hz * Double(from + i) / Double(rate), v = Double(s[i * 2 + channel]); a += v * sin(t); b += v * cos(t) }
            return -atan2(b, a) / (2 * .pi * hz) * Double(rate)
        }
        for (channel, hz) in [(0, 220.0), (1, 330)] {
            #expect(abs(late(Array(whole[8_000..<whole.count - 8_000]), from: 4_000, channel: channel, hz: hz)) < 0.6)
            #expect(abs(late(part.samples, from: 100_003, channel: channel, hz: hz)) < 0.8)
        }
        #expect(part.start == 100_003)
    }
}
