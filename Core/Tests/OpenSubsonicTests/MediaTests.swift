import AVFoundation
import Foundation
import Testing
@testable import MockServer
@testable import OpenSubsonic

private func temporary(_ data: Data, _ suffix: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString).\(suffix)")
    try data.write(to: url)
    return url
}

/// Decodes a whole file into interleaved-free left samples.
private func decode(_ data: Data, _ suffix: String) throws -> (left: [Float], rate: Double) {
    let url = try temporary(data, suffix)
    defer { try? FileManager.default.removeItem(at: url) }
    let file = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65_536)!
    var left: [Float] = []
    while file.framePosition < file.length {
        try file.read(into: buffer)
        if buffer.frameLength == 0 { break }
        left += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
    }
    return (left, file.fileFormat.sampleRate)
}

/// The left channel of the signal itself, for comparing with what was decoded.
private func signal(_ spec: AudioSpec, rate: Int, from: Int, count: Int) -> [Float] {
    var out = [Int32](repeating: 0, count: count * 2)
    var spec = spec
    if rate != spec.rate { spec.bits = 16 }
    out.withUnsafeMutableBufferPointer { Music(spec, rate: rate).copy(from: from, frames: count, into: $0.baseAddress!) }
    return (0..<count).map { Float(out[$0 * 2]) / Float(1 << 31) }
}

@Suite struct MediaTests {
    @Test(arguments: ["Low Sun Motel", "Small Hours Almanac", "Night Ferry Timetable", "Snölykta"])
    func originals(_ album: String) async throws {
        let (mock, client) = try await setUp()
        let song = try await client.song(on: album)
        let spec = try #require(mock.library.song(song.id)).audio
        let (data, response) = try await load(client.streamURL(songID: song.id))
        #expect(response.statusCode == 200 && response.value(forHTTPHeaderField: "Content-Type") == song.contentType)
        #expect(response.value(forHTTPHeaderField: "Accept-Ranges") == "bytes")
        #expect(data.count == song.size && response.expectedContentLength == Int64(data.count))
        let audio = try decode(data, song.suffix!)
        #expect(audio.rate == Double(spec.rate))
        // ADTS says nothing about the encoder's padding, so it comes out a little longer.
        let extra = audio.left.count - spec.frames
        if spec.format == .aac { #expect((0..<4096).contains(extra)) } else { #expect(extra == 0) }
        #expect(audio.left.contains { abs($0) > 0.02 } && audio.left.allSatisfy { abs($0) < 0.5 })

        let (part, partial) = try await load(client.downloadURL(songID: song.id), range: "bytes=100-299")
        #expect(partial.statusCode == 206 && part == data[100..<300])
        #expect(partial.value(forHTTPHeaderField: "Content-Disposition")?.hasPrefix("attachment") == true)
    }

    @Test func gaplessSongsAreOneSignal() async throws {
        let (mock, client) = try await setUp()
        let first = try await client.song(on: "Live at the Corn Exchange", track: 1)
        let second = try await client.song(on: "Live at the Corn Exchange", track: 2)
        let a = try #require(mock.library.song(first.id)).audio, b = try #require(mock.library.song(second.id)).audio
        #expect(b.start == a.frames && a.key == b.key && a.melody == b.melody)
        let joined = try decode(await load(client.streamURL(songID: first.id)).0, "flac").left
            + decode(await load(client.streamURL(songID: second.id)).0, "flac").left
        #expect(joined == signal(a, rate: a.rate, from: 0, count: joined.count))
    }

    @Test(arguments: [(StreamFormat.opus, "opus", "audio/ogg"), (.mp3, "aac", "audio/aac"), (.aac, "aac", "audio/aac")])
    func transcodes(_ format: StreamFormat, _ suffix: String, _ type: String) async throws {
        let (mock, client) = try await setUp()
        let song = try await client.song(on: "Glasshouse Weather")
        let spec = try #require(mock.library.song(song.id)).audio
        let url = client.streamURL(songID: song.id, quality: .transcoded(format: format, maxBitRate: 96))
        let (data, response) = try await load(url, range: "bytes=10-")
        #expect(response.statusCode == 200 && response.value(forHTTPHeaderField: "Content-Type") == type)
        #expect(response.value(forHTTPHeaderField: "Content-Length") == nil && response.value(forHTTPHeaderField: "Accept-Ranges") == "none")
        #expect(abs(Double(response.value(forHTTPHeaderField: "X-Content-Duration") ?? "")! - spec.duration) < 0.01)
        let audio = try decode(data, suffix)
        let frames = Int((spec.duration * 48_000).rounded())
        #expect(audio.rate == 48_000)
        if format == .opus {
            #expect(audio.left.count == frames)
            // The same notes in the same places, across the point where packets start repeating.
            let original = signal(spec, rate: 48_000, from: 0, count: frames)
            let difference = zip(audio.left, original).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }
            let power = original.reduce(0) { $0 + $1 * $1 }
            // Apple's encoder filters out rumble, which turns low notes a little in phase.
            #expect(difference / power < 0.15)
        } else {
            #expect((frames..<frames + 4096).contains(audio.left.count))
        }

        let later = try await load(client.streamURL(songID: song.id, quality: .transcoded(format: format, maxBitRate: 96), timeOffset: 3)).0
        #expect(abs(try decode(later, suffix).left.count - (audio.left.count - 3 * 48_000)) < 4096)
    }

    @Test func whenTheServerConverts() async throws {
        let (mock, client) = try await setUp()
        let song = try await client.song(on: "Slack Water")
        func type(_ quality: StreamQuality) async throws -> String? {
            try await load(client.streamURL(songID: song.id, quality: quality)).1.value(forHTTPHeaderField: "Content-Type")
        }
        #expect(try await type(.transcoded(format: nil, maxBitRate: 64)) == "audio/ogg")
        #expect(try await type(.transcoded(format: nil, maxBitRate: 9_999)) == "audio/flac")
        #expect(try await type(.transcoded(format: nil, maxBitRate: nil)) == "audio/flac")
        mock.setTranscoding(false)
        #expect(try await type(.transcoded(format: .opus, maxBitRate: 64)) == "audio/flac")
        #expect(try await client.extensions().contains { $0.name == "transcoding" } == false)
    }

    @Test func rangesOffAndCutOff() async throws {
        let (mock, client) = try await setUp()
        let song = try await client.song(on: "Slack Water")
        mock.setRanges(false)
        let (data, response) = try await load(client.streamURL(songID: song.id), range: "bytes=10-")
        #expect(response.statusCode == 200 && data.count == song.size && response.value(forHTTPHeaderField: "Accept-Ranges") == "none")
        mock.setRanges(true)
        mock.setCutAfter(1_000)
        await #expect(throws: (any Error).self) { try await load(client.streamURL(songID: song.id)) }
    }

    @Test func coverArt() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let albums = try await client.albumList(.alphabeticalByName, size: 500)
        func width(_ data: Data) throws -> Int {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width
        }
        let cover = try #require(albums.compactMap(\.coverArt).first)
        let (data, response) = try await load(client.coverArtURL(id: cover, size: 120))
        #expect(response.value(forHTTPHeaderField: "Content-Type") == "image/jpeg")
        #expect(try width(data) == 120)
        let bare = try #require(albums.first { $0.coverArt == nil })
        let (placeholder, plain) = try await load(client.coverArtURL(id: "al-\(bare.id)"))
        #expect(try width(placeholder) == 600 && plain.value(forHTTPHeaderField: "Content-Type") == "image/png")
        let unknown = try await load(client.coverArtURL(id: "al-nope")).0
        #expect(String(decoding: unknown, as: UTF8.self).contains("Artwork not found"))
    }

    /// The first use of a full-length song has to make its file.
    @Test(.serialized, arguments: ["Low Sun Motel", "Small Hours Almanac", "Night Ferry Timetable", "Snölykta"])
    func fullLengthFiles(_ album: String) throws {
        let library = MockLibrary(.invented)
        let longest = try #require(library.albums.first { $0.source.title == album }.map { library.songs(of: $0) })
            .max { $0.duration < $1.duration }!
        let clock = ContinuousClock(), begin = clock.now
        let data = try AudioFiles.original(longest.audio)
        print("\(album): \(Int(longest.duration)) s of \(longest.audio.format) in \(clock.now - begin), \(data.count) bytes")
        #expect(data.count == longest.audio.declaredSize)
    }

    @Test func everyShortSongFitsItsDeclaredSize() throws {
        let library = MockLibrary(.shortSongs)
        // Every seventh, which takes in each format, rate and depth; all of them would take most of a minute.
        for (i, song) in library.songs.enumerated() where i % 7 == 0 {
            #expect(try AudioFiles.original(song.audio).count == song.audio.declaredSize, "\(song.title)")
        }
    }

    @Test func oggPassesAfinfo() throws {
        #if os(macOS)
        let library = MockLibrary(.shortSongs)
        let song = try #require(library.songs.first { $0.audio.format == .opus })
        let url = try temporary(try AudioFiles.original(song.audio), "opus")
        defer { try? FileManager.default.removeItem(at: url) }
        let afinfo = Process(), pipe = Pipe()
        afinfo.executableURL = URL(filePath: "/usr/bin/afinfo")
        afinfo.arguments = [url.path]
        afinfo.standardOutput = pipe
        try afinfo.run()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        afinfo.waitUntilExit()
        #expect(afinfo.terminationStatus == 0 && text.contains("opus"))
        #endif
    }
}
