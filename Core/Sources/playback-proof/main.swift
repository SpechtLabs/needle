import AVFoundation
import Foundation
import MockServer
import Tones

setvbuf(stdout, nil, _IOLBF, 0)
let dir = FileManager.default.temporaryDirectory.appending(path: "needle-proof")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

func files() throws {
    print("## Files: does Core Audio write and read FLAC without changing a sample?")
    for (rate, bits) in [(44_100.0, 16), (48_000, 24), (96_000, 24), (192_000, 24)] {
        let tone = Tone(rate: rate, bits: bits), url = dir.appending(path: "t-\(Int(rate))-\(bits).flac")
        let n = Int(rate) * 20 + 137
        try tone.write(0..<n, to: url)
        let f = try AVAudioFile(forReading: url)
        let d = f.fileFormat.streamDescription.pointee
        let buffer = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 65_536)!
        var at = 0, wrong = 0
        while f.framePosition < f.length {
            try f.read(into: buffer)
            for i in 0..<Int(buffer.frameLength) { for c in 0..<2 where buffer.floatChannelData![c][i] != tone.float(at + i, channel: c) { wrong += 1 } }
            at += Int(buffer.frameLength)
        }
        // Seeking has to land on the frame, not near it.
        var off = 0
        for target in [1, 4_095, 4_096, 100_001, n - 50] {
            f.framePosition = AVAudioFramePosition(target)
            try f.read(into: buffer, frameCount: 64)
            for i in 0..<Int(buffer.frameLength) where buffer.floatChannelData![0][i] != tone.float(target + i, channel: 0) { off += 1 }
        }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize!
        print("\(Int(rate)) Hz, \(bits) bit: flags \(d.mFormatFlags), \(at) of \(n) frames, \(wrong) wrong, \(off) wrong after seeking, \(size) bytes")
    }
}

@MainActor func wait(_ seconds: Double, until done: () -> Bool) async -> Double? {
    let clock = ContinuousClock(), begin = clock.now
    while clock.now - begin < .seconds(seconds) {
        if done() { return Double((clock.now - begin).components.attoseconds) / 1e18 + Double((clock.now - begin).components.seconds) }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return nil
}

func ms(_ s: Double?) -> String { s.map { String(format: "%.0f ms", $0 * 1000) } ?? "never" }

@MainActor func item(_ url: URL, _ precise: Bool) -> AVPlayerItem {
    AVPlayerItem(asset: AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: precise]))
}

@MainActor func avplayer(precise: Bool) async throws {
    print("\n## AVPlayer over HTTP, precise timing \(precise ? "on" : "off")")
    let bodies = try ["t-44100-16", "t-96000-24"].reduce(into: [String: Data]()) { $0["/\($1).flac"] = try Data(contentsOf: dir.appending(path: "\($1).flac")) }
    let server = try HTTPServer { q in
        guard let d = bodies[q.path] else { return HTTPResponse(status: 404) }
        var r = HTTPResponse(type: "audio/flac", body: d)
        if q.query["mode"] == "stream" { r.ranges = false; r.unknownLength = true }
        if q.query["mode"] == "noranges" { r.ranges = false }
        if let k = q.query["rate"].flatMap(Int.init) { r.bytesPerSecond = k }
        return r
    }
    let base = try await server.start()
    for path in ["t-44100-16.flac", "t-96000-24.flac"] {
        for mode in ["ranges", "noranges", "stream"] {
            server.clearLog()
            let item = item(URL(string: "\(base)/\(path)?mode=\(mode)")!, precise)
            let player = AVPlayer(playerItem: item)
            player.volume = 0
            player.play()
            let start = await wait(6) { item.currentTime().seconds > 0.02 }
            let known = item.duration.seconds
            var seek = "-", drift = "-"
            if start != nil {
                let t = CMTime(seconds: 12.5, preferredTimescale: 96_000)
                nonisolated(unsafe) var done = false
                player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { _ in Task { @MainActor in done = true } }
                seek = ms(await wait(6) { done })
                drift = String(format: "%.3f s", item.currentTime().seconds)
            }
            print("\(path) \(mode): starts \(ms(start)), duration \(known), seek to 12.5 took \(seek) and is at \(drift), error \(item.error.map { ($0 as NSError).code.description } ?? "none"), requests \(server.log.map { $0.range ?? "all" })")
            player.pause(); player.replaceCurrentItem(with: nil)
        }
    }

    print("\n## AVQueuePlayer: the gap between two halves of one tone")
    for (rate, bits) in [(44_100.0, 16), (96_000, 24)] {
        let tone = Tone(rate: rate, bits: bits), cut = Int(rate) * 4 + 311
        try tone.write(0..<cut, to: dir.appending(path: "a\(precise).flac")); try tone.write(cut..<cut * 2, to: dir.appending(path: "b\(precise).flac"))
        let a = try Data(contentsOf: dir.appending(path: "a\(precise).flac")), b = try Data(contentsOf: dir.appending(path: "b\(precise).flac"))
        let s = try HTTPServer { q in HTTPResponse(type: "audio/flac", body: q.path == "/a.flac" ? a : b) }
        let u = try await s.start()
        for round in 1...3 {
            let ia = item(u.appending(path: "a.flac"), precise), ib = item(u.appending(path: "b.flac"), precise)
            let q = AVQueuePlayer(items: [ia, ib]); q.volume = 0
            let host = CMClockGetHostTimeClock()
            q.play()
            // Each item has its own timebase; the host time at which one ends and the next begins is the gap.
            var endA: Double?, startB: Double?
            _ = await wait(12) {
                if q.currentItem === ia, let tb = ia.timebase, ia.currentTime().seconds > 1 {
                    let at = CMSyncConvertTime(CMTime(value: Int64(cut), timescale: Int32(rate)), from: tb, to: host).seconds
                    if at.isFinite { endA = at }
                }
                if q.currentItem === ib, let tb = ib.timebase, ib.currentTime().seconds > 0.5 {
                    startB = CMSyncConvertTime(.zero, from: tb, to: host).seconds
                    return true
                }
                return false
            }
            let gap = endA.flatMap { a in startB.map { ($0 - a) * 1000 } }
            print("\(Int(rate))/\(bits) round \(round): gap by the items' clocks \(gap.map { String(format: "%.3f ms", $0) } ?? "not measured")")
            q.pause(); q.removeAllItems()
        }
        s.stop()
    }
    server.stop()
}

/// Reads of a file that is still arriving, as the audio file parser asks for them.
final class Arriving: @unchecked Sendable {
    let data: Data; var have: Int; let size: Int; var reads: [(Int, Int)] = []
    init(_ data: Data, have: Int, size: Int? = nil) { self.data = data; self.have = have; self.size = size ?? data.count }
}

func partial(_ name: String) throws {
    let url = dir.appending(path: name), data = try Data(contentsOf: url)
    // With 64 KB of the file, can it be opened, and what does the parser look at beyond that?
    let a = Arriving(data, have: 65_536)
    var id: AudioFileID?
    let status = AudioFileOpenWithCallbacks(Unmanaged.passUnretained(a).toOpaque(), { ctx, pos, count, buffer, actual in
        let a = Unmanaged<Arriving>.fromOpaque(ctx).takeUnretainedValue()
        a.reads.append((Int(pos), Int(count)))
        let n = max(0, min(Int(count), a.have - Int(pos)))
        a.data.withUnsafeBytes { if n > 0 { buffer.copyMemory(from: $0.baseAddress! + Int(pos), byteCount: n) } }
        actual.pointee = UInt32(n)
        return noErr
    }, nil, { Int64(Unmanaged<Arriving>.fromOpaque($0).takeUnretainedValue().size) }, nil, 0, &id)
    guard let id else { print("\(name): not opened with 64 KB, status \(status), reads \(a.reads)"); return }
    var ext: ExtAudioFileRef?
    ExtAudioFileWrapAudioFileID(id, false, &ext)
    var frames: Int64 = 0, size = UInt32(8)
    ExtAudioFileGetProperty(ext!, kExtAudioFileProperty_FileLengthFrames, &size, &frames)
    let beyond = a.reads.filter { $0.0 + $0.1 > a.have }
    print("\(name): opened with 64 of \(data.count / 1024) KB, says \(frames) frames, \(a.reads.count) reads, beyond what's there: \(beyond.prefix(4))")
    // Seek to the middle with everything there: how much has to be read for it?
    a.have = data.count; a.reads = []
    ExtAudioFileSeek(ext!, frames * 5 / 8)
    let f = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    var asbd = f.streamDescription.pointee
    var fileFormat = AudioStreamBasicDescription(); size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    ExtAudioFileGetProperty(ext!, kExtAudioFileProperty_FileDataFormat, &size, &fileFormat)
    asbd.mSampleRate = fileFormat.mSampleRate
    ExtAudioFileSetProperty(ext!, kExtAudioFileProperty_ClientDataFormat, size, &asbd)
    let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 512)!; b.frameLength = 512
    var n: UInt32 = 512
    let read = ExtAudioFileRead(ext!, &n, b.mutableAudioBufferList)
    print("   seek to 5/8 (byte \(data.count * 5 / 8)): status \(read), \(n) frames, reads at \(a.reads.prefix(12).map { "\($0.0)+\($0.1)" })")
}

func engine() throws {
    print("\n## Own decoding into AVAudioEngine, rendered without a device")
    for (rate, bits) in [(44_100.0, 16), (96_000, 24)] {
        let tone = Tone(rate: rate, bits: bits), cut = Int(rate) * 4 + 311
        let ua = dir.appending(path: "ea-\(bits).flac"), ub = dir.appending(path: "eb-\(bits).flac")
        try tone.write(0..<cut, to: ua); try tone.write(cut..<cut * 2, to: ub)
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        let e = AVAudioEngine(), node = AVAudioPlayerNode()
        try e.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        e.attach(node); e.connect(node, to: e.mainMixerNode, format: format)
        for u in [ua, ub] {
            let f = try AVAudioFile(forReading: u)
            while f.framePosition < f.length {
                let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 5_000)!
                try f.read(into: b); node.scheduleBuffer(b)
            }
        }
        try e.start(); node.play()
        let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        var at = 0, wrong = 0
        while at < cut * 2 {
            guard try e.renderOffline(min(4096, AVAudioFrameCount(cut * 2 - at)), to: out) == .success else { break }
            for i in 0..<Int(out.frameLength) { for c in 0..<2 where out.floatChannelData![c][i] != tone.float(at + i, channel: c) { wrong += 1 } }
            at += Int(out.frameLength)
        }
        print("\(Int(rate))/\(bits): \(at) frames across the join, \(wrong) samples differ from the original")
    }
}

@MainActor func renderer() async throws {
    print("\n## AVSampleBufferAudioRenderer: does it take PCM of changing formats, and does its clock run through?")
    let sync = AVSampleBufferRenderSynchronizer(), r = AVSampleBufferAudioRenderer()
    r.volume = 0; r.allowedAudioSpatializationFormats = []
    sync.addRenderer(r)
    var pts = CMTime.zero
    for (rate, bits) in [(44_100.0, 16), (44_100.0, 16), (96_000, 24)] {
        let tone = Tone(rate: rate, bits: bits)
        for k in 0..<20 {
            let n = Int(rate) / 10, format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: true)!
            let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n))!; b.frameLength = b.frameCapacity
            for i in 0..<n { for c in 0..<2 { b.floatChannelData![0][i * 2 + c] = tone.float(k * n + i, channel: c) } }
            var sample: CMSampleBuffer?
            CMAudioSampleBufferCreateWithPacketDescriptions(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil, formatDescription: format.formatDescription, sampleCount: n, presentationTimeStamp: pts, packetDescriptions: nil, sampleBufferOut: &sample)
            CMSampleBufferSetDataBufferFromAudioBufferList(sample!, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: b.audioBufferList)
            r.enqueue(sample!)
            pts = pts + CMTime(value: Int64(n), timescale: Int32(rate))
        }
    }
    let host = CMClockGetHostTimeClock(), h0 = CMClockGetTime(host).seconds
    sync.setRate(1, time: .zero)
    let began = await wait(4) { sync.currentTime().seconds > 0.01 }
    print("clock starts after \(ms(began)), status \(r.status.rawValue), error \(String(describing: r.error))")
    var worst = 0.0, last: Double?
    while sync.currentTime() < pts, CMClockGetTime(host).seconds - h0 < 9 {
        let d = CMClockGetTime(host).seconds - sync.currentTime().seconds
        if let last { worst = max(worst, abs(d - last)) }
        last = d
        try? await Task.sleep(for: .milliseconds(10))
    }
    print("6 s with a change from 44.1 to 96 kHz: largest jump of the clock \(String(format: "%.2f", worst * 1000)) ms, status \(r.status.rawValue)")
}

/// Feeds a file to the stream parser in small pieces and decodes the packets, as if they came from the network.
final class StreamTest {
    var stream: AudioFileStreamID?, format: AVAudioFormat?, cookie: Data?, info = AudioFilePacketTableInfo(), hasInfo = false
    var packets: [(Data, UInt32)] = [], firstPacketAt: Int?, fed = 0, ready = false

    init(_ hint: AudioFileTypeID) {
        AudioFileStreamOpen(Unmanaged.passUnretained(self).toOpaque(), { me, stream, id, _ in
            let me = Unmanaged<StreamTest>.fromOpaque(me).takeUnretainedValue()
            var size: UInt32 = 0
            switch id {
            case kAudioFileStreamProperty_DataFormat:
                var d = AudioStreamBasicDescription(); size = UInt32(MemoryLayout.size(ofValue: d))
                AudioFileStreamGetProperty(stream, id, &size, &d); me.format = AVAudioFormat(streamDescription: &d)
            case kAudioFileStreamProperty_MagicCookieData:
                AudioFileStreamGetPropertyInfo(stream, id, &size, nil)
                var d = Data(count: Int(size)); _ = d.withUnsafeMutableBytes { AudioFileStreamGetProperty(stream, id, &size, $0.baseAddress!) }; me.cookie = d
            case kAudioFileStreamProperty_ReadyToProducePackets: me.ready = true
            default: break
            }
        }, { me, bytes, n, data, descriptions in
            let me = Unmanaged<StreamTest>.fromOpaque(me).takeUnretainedValue()
            if me.firstPacketAt == nil { me.firstPacketAt = me.fed }
            for i in 0..<Int(n) {
                if let d = descriptions?[i] { me.packets.append((Data(bytes: data + Int(d.mStartOffset), count: Int(d.mDataByteSize)), d.mVariableFramesInPacket)) }
            }
        }, hint, &stream)
    }

    func feed(_ d: Data) -> OSStatus { fed += d.count; return d.withUnsafeBytes { AudioFileStreamParseBytes(stream!, UInt32(d.count), $0.baseAddress, []) } }

    func decode() -> [Float] {
        guard let format, let out = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: format.channelCount), let c = AVAudioConverter(from: format, to: out) else { return [] }
        if let cookie { c.magicCookie = cookie }
        var left: [Float] = []
        nonisolated(unsafe) var next = 0
        nonisolated(unsafe) let me = self
        while true {
            let b = AVAudioPCMBuffer(pcmFormat: out, frameCapacity: 8192)!
            var error: NSError?
            let s = c.convert(to: b, error: &error) { _, status in
                guard next < me.packets.count else { status.pointee = .endOfStream; return nil }
                let (d, frames) = me.packets[next]; next += 1
                let p = AVAudioCompressedBuffer(format: format, packetCapacity: 1, maximumPacketSize: max(d.count, 1))
                d.copyBytes(to: p.data.assumingMemoryBound(to: UInt8.self), count: d.count)
                p.byteLength = UInt32(d.count); p.packetCount = 1
                p.packetDescriptions?[0] = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: frames, mDataByteSize: UInt32(d.count))
                status.pointee = .haveData; return p
            }
            left += UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength))
            if s != .haveData { if let error { print("   converter:", error) }; break }
        }
        return left
    }
}

func stream(_ name: String) throws {
    let url = dir.appending(path: name), data = try Data(contentsOf: url)
    let hint: AudioFileTypeID = switch url.pathExtension { case "flac": kAudioFileFLACType; case "mp3": kAudioFileMP3Type; case "aac": kAudioFileAAC_ADTSType; case "opus": 0x4F676766; default: 0 }
    let t = StreamTest(hint)
    guard t.stream != nil else { print("\(name): the stream parser doesn't know it"); return }
    var status: OSStatus = 0
    for at in stride(from: 0, to: data.count, by: 4096) where status == 0 { status = t.feed(data[at..<min(at + 4096, data.count)]) }
    let got = t.decode()
    let f = try AVAudioFile(forReading: url), whole = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length))!
    // One read may stop short of the end.
    while f.framePosition < f.length, whole.frameLength == 0 { try f.read(into: whole) }
    let want = UnsafeBufferPointer(start: whole.floatChannelData![0], count: Int(whole.frameLength))
    var shift = -1, differ = 0
    let probe = want.count / 2
    for s in 0..<5000 where shift < 0 { if (0..<200).allSatisfy({ probe + $0 + s < got.count && abs(got[probe + $0 + s] - want[probe + $0]) < 1e-6 }) { shift = s } }
    if shift >= 0 { for i in 0..<min(want.count, got.count - shift) where abs(want[i] - got[i + shift]) > 1e-6 { differ += 1 } }
    var pt = AudioFilePacketTableInfo(), size = UInt32(MemoryLayout.size(ofValue: pt))
    let has = AudioFileStreamGetProperty(t.stream!, kAudioFileStreamProperty_PacketTableInfo, &size, &pt)
    print("\(name): status \(status), first packet after \(t.firstPacketAt ?? -1) bytes, \(t.packets.count) packets, \(got.count) frames; whole file \(f.length); shifted by \(shift), \(differ) differ; packet table \(has == 0 ? "\(pt.mPrimingFrames)+\(pt.mNumberValidFrames)+\(pt.mRemainderFrames)" : "none")")
}

switch CommandLine.arguments.dropFirst().first {
case "stream": print("\n## The stream parser, fed 4 KB at a time"); for n in CommandLine.arguments.dropFirst(2) { try stream(n) }
case "files": try files()
case "avplayer": try await avplayer(precise: false)
case "avplayer-precise": try await avplayer(precise: true)
case "serve":
    // The invented server on its own, so an app can be killed without it. The number is bytes per second for each song.
    let mock = MockNavidrome(signIn: .proxy), rate = CommandLine.arguments.dropFirst(2).first.flatMap { Int($0) }
    mock.setBytesPerSecond(rate); print("SERVER", try await mock.start().absoluteString); fflush(stdout)
    var seen = 0
    while true {
        try await Task.sleep(for: .milliseconds(500))
        let all = mock.requests; for r in all.dropFirst(seen) where "\(r)".contains("stream") { print(Date.now.formatted(.iso8601.time(includingFractionalSeconds: false)), "stream", r.value("id") ?? "") }
        seen = all.count; fflush(stdout)
    }
case "partial": print("\n## Opening a file that is still arriving"); for n in CommandLine.arguments.dropFirst(2) { try partial(n) }
case "engine": try engine()
case "renderer": try await renderer()
default: print("playback-proof files | avplayer | avplayer-precise | partial <file>… | engine | renderer")
}
