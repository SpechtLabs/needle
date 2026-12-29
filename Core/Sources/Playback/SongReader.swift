import AudioToolbox
import AVFoundation
import Foundation
import Storage

/// Decoded sound: 32-bit float, channels interleaved. A float holds a 24-bit sample exactly.
public struct Chunk: Sendable {
    public var samples: [Float]
    public var channels: Int
    public var rate: Int
    /// Where the first frame lies in the song.
    public var start: Int
    public var frames: Int { samples.count / max(1, channels) }
}

/// What the file says about itself, for the display.
public struct SoundFormat: Sendable, Equatable {
    public var codec: String
    public var rate: Int
    public var bits: Int?
    public var channels: Int
    public init(codec: String, rate: Int, bits: Int?, channels: Int) { self.codec = codec; self.rate = rate; self.bits = bits; self.channels = channels }
}

public enum DecodeError: Error { case unknownFormat, core(OSStatus) }

/// Decodes one song from start to end. Used from one thread, on which it may wait for bytes.
protocol SongReader: AnyObject {
    var format: SoundFormat { get }
    /// Nil at the end.
    func read() throws -> Chunk?
    func seek(to frame: Int) throws
}

func openReader(_ file: SongFile, ticket: SongFile.Ticket) throws -> SongReader {
    switch file.song.suffix(of: file.rendition) {
    case "mp3": try StreamReader(file, ticket, kAudioFileMP3Type)
    case "opus": try StreamReader(file, ticket, 0x4F67_6766)
    case "aac": try StreamReader(file, ticket, kAudioFileAAC_ADTSType)
    default: try WaitingReader(file, ticket)
    }
}

private func check(_ s: OSStatus) throws { if s != noErr { throw DecodeError.core(s) } }

func soundFormat(_ d: AudioStreamBasicDescription, bits: Int?) -> SoundFormat {
    let name = switch d.mFormatID {
    case kAudioFormatFLAC: "FLAC"
    case kAudioFormatAppleLossless: "Apple Lossless"
    case kAudioFormatMPEGLayer3: "MP3"
    case kAudioFormatOpus: "Opus"
    case kAudioFormatLinearPCM: "PCM"
    case 0x766F_7262: "Vorbis"
    default: "AAC"
    }
    return SoundFormat(codec: name, rate: Int(d.mSampleRate), bits: bits, channels: Int(d.mChannelsPerFrame))
}

/// FLAC and other files with a table of contents: Core Audio reads the file itself, and each read waits until its bytes
/// have arrived.
final class WaitingReader: SongReader {
    private let file: SongFile, ticket: SongFile.Ticket
    private var id: AudioFileID?, ext: ExtAudioFileRef?
    private var error: Error?
    private var at = 0
    private(set) var format = SoundFormat(codec: "", rate: 0, bits: nil, channels: 0)

    init(_ file: SongFile, _ ticket: SongFile.Ticket) throws {
        self.file = file; self.ticket = ticket
        let hint: AudioFileTypeID = file.song.suffix == "flac" ? kAudioFileFLACType : 0
        let opened = AudioFileOpenWithCallbacks(Unmanaged.passUnretained(self).toOpaque(), { me, offset, count, p, actual in
            let me = Unmanaged<WaitingReader>.fromOpaque(me).takeUnretainedValue()
            do { actual.pointee = UInt32(try me.file.read(at: Int(offset), count: Int(count), into: p, ticket: me.ticket)); return noErr } catch {
                me.error = error; actual.pointee = 0; return kAudioFileUnspecifiedError
            }
        }, nil, { me in
            let f = Unmanaged<WaitingReader>.fromOpaque(me).takeUnretainedValue().file
            return Int64(f.expected ?? f.song.size)
        }, nil, hint, &id)
        try pass(opened)
        try pass(ExtAudioFileWrapAudioFileID(id!, false, &ext))
        var d = AudioStreamBasicDescription(), size = UInt32(MemoryLayout.size(ofValue: d))
        try pass(ExtAudioFileGetProperty(ext!, kExtAudioFileProperty_FileDataFormat, &size, &d))
        var bits: Int32 = 0; size = 4
        let hasBits = AudioFileGetProperty(id!, kAudioFilePropertySourceBitDepth, &size, &bits) == noErr && bits != 0
        format = soundFormat(d, bits: hasBits ? Int(abs(bits)) : (d.mBitsPerChannel > 0 ? Int(d.mBitsPerChannel) : nil))
        let width = 4 * d.mChannelsPerFrame
        var out = AudioStreamBasicDescription(mSampleRate: d.mSampleRate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagsNativeFloatPacked, mBytesPerPacket: width,
                                              mFramesPerPacket: 1, mBytesPerFrame: width, mChannelsPerFrame: d.mChannelsPerFrame, mBitsPerChannel: 32, mReserved: 0)
        try pass(ExtAudioFileSetProperty(ext!, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout.size(ofValue: out)), &out))
    }

    deinit { if let ext { ExtAudioFileDispose(ext) }; if let id { AudioFileClose(id) } }

    /// A failed read says more than Core Audio's number for it.
    private func pass(_ s: OSStatus) throws { if let e = error { error = nil; throw e }; try check(s) }

    func read() throws -> Chunk? {
        let n = format.rate / 10
        var frames = UInt32(n)
        let samples = try [Float](unsafeUninitializedCapacity: n * format.channels) { p, count in
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: UInt32(format.channels), mDataByteSize: UInt32(n * format.channels * 4), mData: p.baseAddress))
            let s = ExtAudioFileRead(ext!, &frames, &list)
            try pass(s)
            count = Int(frames) * format.channels
        }
        if samples.isEmpty { return nil }
        defer { at += Int(frames) }
        return Chunk(samples: samples, channels: format.channels, rate: format.rate, start: at)
    }

    func seek(to frame: Int) throws { try pass(ExtAudioFileSeek(ext!, Int64(frame))); at = frame }
}

/// MP3, Opus and AAC: packets in a row, decoded as they arrive. Encoders put silence before and after the music; MP3
/// says how much in the LAME header and Opus in its own, and it's cut off here so albums run through.
final class StreamReader: SongReader {
    private struct Packet { var data: Data; var frames: UInt32 }

    private let file: SongFile, ticket: SongFile.Ticket, type: AudioFileTypeID
    private var stream: AudioFileStreamID?
    private var description = AudioStreamBasicDescription(), cookie: Data?
    private var fileAt = 0, atEnd = false
    private var packets: [Packet] = [], firstPacket = 0
    /// Packets before this one aren't stored; a seek runs past them.
    private var skipBelow = 0, parsed = 0
    private var converter: AVAudioConverter!, input: AVAudioFormat!, output: AVAudioFormat!
    private(set) var format = SoundFormat(codec: "", rate: 0, bits: nil, channels: 0)
    private var framesPerPacket = 0
    private var head = 0, tail = 0
    /// Core Audio's Opus decoder leaves out its first 2.5 ms by itself. The positions have to know.
    private var swallowed: Int { type == 0x4F67_6766 ? format.rate / 400 : 0 }
    /// Position of `pending` in decoded frames, before cutting.
    private var decoded = 0, pending: [Float] = [], wanted = 0
    private var dry = false
    private static let hold = 4_608

    init(_ file: SongFile, _ ticket: SongFile.Ticket, _ type: AudioFileTypeID) throws {
        self.file = file; self.ticket = ticket; self.type = type
        try openStream()
        while packets.isEmpty, !atEnd { try feed() }
        guard description.mSampleRate > 0, let first = packets.first else { throw DecodeError.unknownFormat }
        framesPerPacket = Int(description.mFramesPerPacket > 0 ? description.mFramesPerPacket : first.frames)
        guard framesPerPacket > 0, let i = AVAudioFormat(streamDescription: &description),
              let o = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: description.mSampleRate, channels: description.mChannelsPerFrame, interleaved: true) else { throw DecodeError.unknownFormat }
        input = i; output = o
        try freshConverter()
        format = soundFormat(description, bits: nil)
        try readPadding()
        decoded = swallowed
    }

    deinit { if let stream { AudioFileStreamClose(stream) } }

    /// After its end a converter gives nothing more, not even after `reset()`, so a seek makes a new one.
    private func freshConverter() throws {
        guard let c = AVAudioConverter(from: input, to: output) else { throw DecodeError.unknownFormat }
        if let cookie { c.magicCookie = cookie }
        converter = c
    }

    private func openStream() throws {
        if let stream { AudioFileStreamClose(stream) }
        stream = nil; fileAt = 0; atEnd = false; packets = []; firstPacket = 0; parsed = 0
        try check(AudioFileStreamOpen(Unmanaged.passUnretained(self).toOpaque(), { me, stream, id, _ in
            let me = Unmanaged<StreamReader>.fromOpaque(me).takeUnretainedValue()
            var size: UInt32 = 0
            if id == kAudioFileStreamProperty_DataFormat {
                size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
                AudioFileStreamGetProperty(stream, id, &size, &me.description)
            } else if id == kAudioFileStreamProperty_MagicCookieData, AudioFileStreamGetPropertyInfo(stream, id, &size, nil) == noErr {
                var d = Data(count: Int(size))
                _ = d.withUnsafeMutableBytes { AudioFileStreamGetProperty(stream, id, &size, $0.baseAddress!) }
                me.cookie = d
            }
        }, { me, _, n, data, descriptions in
            let me = Unmanaged<StreamReader>.fromOpaque(me).takeUnretainedValue()
            guard let descriptions else { return }
            for i in 0..<Int(n) {
                if me.parsed >= me.skipBelow {
                    if me.packets.isEmpty { me.firstPacket = me.parsed }
                    let d = descriptions[i]
                    me.packets.append(Packet(data: Data(bytes: data + Int(d.mStartOffset), count: Int(d.mDataByteSize)), frames: d.mVariableFramesInPacket))
                }
                me.parsed += 1
            }
        }, type, &stream))
    }

    private func feed() throws {
        let size = 8_192
        let d = try bytes(fileAt, size)
        // The parser only gives up its last packet when nothing can follow.
        if d.count < size { atEnd = true }
        fileAt += d.count
        try check(d.withUnsafeBytes { AudioFileStreamParseBytes(stream!, UInt32(d.count), $0.baseAddress, []) })
    }

    private func bytes(_ offset: Int, _ count: Int) throws -> [UInt8] {
        try [UInt8](unsafeUninitializedCapacity: count) { p, n in n = try file.read(at: offset, count: count, into: p.baseAddress!, ticket: ticket) }
    }

    private func readPadding() throws {
        let start = try bytes(0, 64)
        if type == 0x4F67_6766 {
            if let i = find("OpusHead", in: start) { head = Int(start[i + 10]) | Int(start[i + 11]) << 8 }
        } else if type == kAudioFileMP3Type {
            var at = 0
            if start.starts(with: Array("ID3".utf8)) { at = 10 + start[6..<10].reduce(0) { $0 << 7 | Int($1) } }
            let frame = try bytes(at, 512)
            // "Info" or "Xing", then flags and tables of known size, then the encoder's name and the two numbers.
            guard let i = find("Info", in: frame) ?? find("Xing", in: frame), i + 12 < frame.count else { return }
            let flags = frame[i + 7]
            let lame = i + 8 + (flags & 1 != 0 ? 4 : 0) + (flags & 2 != 0 ? 4 : 0) + (flags & 4 != 0 ? 100 : 0) + (flags & 8 != 0 ? 4 : 0)
            guard lame + 24 <= frame.count, frame[lame] != 0 else { return }
            head = Int(frame[lame + 21]) << 4 | Int(frame[lame + 22]) >> 4
            tail = Int(frame[lame + 22] & 15) << 8 | Int(frame[lame + 23])
        }
    }

    private func find(_ word: String, in b: [UInt8]) -> Int? {
        let w = Array(word.utf8)
        return b.count < w.count ? nil : (0...(b.count - w.count)).first { b[$0..<$0 + w.count].elementsEqual(w) }
    }

    /// Where the music ends, in decoded frames. Known once everything has arrived.
    private func end() throws -> Int {
        guard type == 0x4F67_6766 else { return parsed * framesPerPacket - tail }
        // The last Ogg page carries the position at which the music stops.
        let from = max(0, fileAt - 65_536), b = try bytes(from, fileAt - from), mark = Array("OggS".utf8)
        guard b.count > 14, let i = (0..<b.count - 14).last(where: { b[$0..<$0 + 4].elementsEqual(mark) }) else { return .max }
        return (0..<8).reduce(0) { $0 | Int(b[i + 6 + $1]) << (8 * $1) }
    }

    private func decode() throws {
        let b = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: AVAudioFrameCount(max(framesPerPacket * 4, 4_096)))!
        var error: NSError?
        nonisolated(unsafe) var failure: Error?
        // The converter calls this on the same thread, before it returns.
        nonisolated(unsafe) let me = self
        let s = converter.convert(to: b, error: &error) { _, status in
            do { while me.packets.isEmpty, !me.atEnd { try me.feed() } } catch let e { failure = e; status.pointee = .noDataNow; return nil }
            guard !me.packets.isEmpty else { status.pointee = .endOfStream; return nil }
            let p = me.packets.removeFirst(); me.firstPacket += 1
            let c = AVAudioCompressedBuffer(format: me.input, packetCapacity: 1, maximumPacketSize: max(1, p.data.count))
            p.data.copyBytes(to: c.data.assumingMemoryBound(to: UInt8.self), count: p.data.count)
            c.byteLength = UInt32(p.data.count); c.packetCount = 1
            c.packetDescriptions?[0] = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: p.frames, mDataByteSize: UInt32(p.data.count))
            status.pointee = .haveData
            return c
        }
        if let failure { throw failure }
        if s == .error { throw error ?? DecodeError.unknownFormat }
        pending += UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength) * format.channels)
        dry = s == .endOfStream || (atEnd && packets.isEmpty && b.frameLength == 0)
    }

    func read() throws -> Chunk? {
        let ch = format.channels
        while !dry, decoded + pending.count / ch < max(decoded, wanted + head) + Self.hold + format.rate / 10 { try decode() }
        // The end is only known when it's there, so some sound is held back until then.
        let stop = dry ? min(decoded + pending.count / ch, try end()) : decoded + pending.count / ch - Self.hold
        let from = max(decoded, wanted + head)
        guard stop > from else { return nil }
        let chunk = Chunk(samples: Array(pending[(from - decoded) * ch..<(stop - decoded) * ch]), channels: ch, rate: format.rate, start: from - head)
        pending.removeFirst((stop - decoded) * ch)
        decoded = stop; wanted = stop - head
        return chunk
    }

    func seek(to frame: Int) throws {
        // The decoder needs a few packets to settle before what it gives is right.
        let packet = max(0, (frame + head) / framesPerPacket - 12)
        // Packets already played are gone, so going back reads the file from its start. It's on disk, so that's quick.
        skipBelow = packet
        if packet < firstPacket { try openStream() } else if packets.isEmpty || packet > firstPacket {
            let drop = min(packets.count, packet - firstPacket)
            packets.removeFirst(drop); firstPacket += drop
        }
        while packets.isEmpty, !atEnd { try feed() }
        try freshConverter()
        dry = false; pending = []; decoded = firstPacket * framesPerPacket + swallowed; wanted = frame
    }
}
