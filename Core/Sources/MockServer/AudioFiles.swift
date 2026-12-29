import AVFoundation

/// Makes the files. Originals come out at exactly the size the catalogue declares.
enum AudioFiles {
    struct Failed: Error {}

    static func original(_ spec: AudioSpec) throws -> Data {
        switch spec.format {
        case .flac: FLAC.pad(try flac(spec), to: spec.declaredSize)
        case .opus: try OggOpus.file(spec, offset: 0, bitRate: 128_000, size: spec.declaredSize)
        case .aac: try ADTS.file(spec, offset: 0, bitRate: 128_000, size: spec.declaredSize)
        }
    }

    /// `offset` is in seconds from the start of the song; `bitRate` in bits per second.
    static func transcode(_ spec: AudioSpec, to format: AudioSpec.Format, offset: Double, bitRate: Int) throws -> Data {
        switch format {
        case .opus: try OggOpus.file(spec, offset: offset, bitRate: bitRate, size: nil)
        case .aac: try ADTS.file(spec, offset: offset, bitRate: bitRate, size: nil)
        case .flac: try flac(spec)
        }
    }

    private static func flac(_ spec: AudioSpec) throws -> Data {
        let url = FileManager.default.temporaryDirectory.appending(path: "needle-mock-\(UUID().uuidString).flac")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatFLAC, AVSampleRateKey: Double(spec.rate),
                                       AVNumberOfChannelsKey: 2, AVEncoderBitDepthHintKey: spec.bits]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatInt32, interleaved: true)
        let music = Music(spec, rate: spec.rate), block = 65_536
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(block)) else { throw Failed() }
        let target = buffer.int32ChannelData![0]
        // Songs on their own start and end softly. Those of a gapless album are left as cut.
        let fadeIn = spec.gapless ? 0 : spec.rate / 20, fadeOut = spec.gapless ? 0 : spec.rate
        var at = 0
        while at < spec.frames {
            let n = min(block, spec.frames - at)
            buffer.frameLength = AVAudioFrameCount(n)
            music.copy(from: spec.start + at, frames: n, into: target)
            if !spec.gapless, at < fadeIn || at + n > spec.frames - fadeOut {
                let mask = Int32(-1) << Int32(32 - spec.bits)
                for i in 0..<n {
                    let p = at + i
                    let gain = min(1, Double(p) / Double(fadeIn), Double(spec.frames - p) / Double(fadeOut))
                    if gain < 1 {
                        target[2 * i] = Int32(Double(target[2 * i]) * gain) & mask
                        target[2 * i + 1] = Int32(Double(target[2 * i + 1]) * gain) & mask
                    }
                }
            }
            try file.write(from: buffer)
            at += n
        }
        file.close()
        return try Data(contentsOf: url)
    }

    struct Packets {
        var packets: [Data]
        /// Frames the decoder puts out before the first real one.
        var priming: Int
    }

    /// Encodes a few periods and then repeats the second one for as long as the song goes on.
    static func packets(_ spec: AudioSpec, offset: Double, id: AudioFormatID, framesPerPacket: Int, bitRate: Int) throws -> (Packets, frames: Int) {
        var spec = spec
        spec.bits = 16
        let rate = 48_000, music = Music(spec, rate: rate)
        let start = Int((Double(spec.start) / Double(spec.rate) + offset) * Double(rate))
        let frames = max(0, Int(((spec.duration - offset) * Double(rate)).rounded()))
        var description = AudioStreamBasicDescription(
            mSampleRate: Double(rate), mFormatID: id, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: UInt32(framesPerPacket), mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)
        guard let input = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(rate), channels: 2, interleaved: false),
              let output = AVAudioFormat(streamDescription: &description),
              let converter = AVAudioConverter(from: input, to: output),
              let buffer = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(min(frames, music.period * 3)))
        else { throw Failed() }
        converter.bitRate = bitRate
        buffer.frameLength = buffer.frameCapacity
        var whole = [Int32](repeating: 0, count: Int(buffer.frameLength) * 2)
        whole.withUnsafeMutableBufferPointer { music.copy(from: start, frames: Int(buffer.frameLength), into: $0.baseAddress!) }
        let channels = buffer.floatChannelData!
        for i in 0..<Int(buffer.frameLength) {
            channels[0][i] = Float(whole[2 * i]) / Float(1 << 31)
            channels[1][i] = Float(whole[2 * i + 1]) / Float(1 << 31)
        }

        var made: [Data] = []
        nonisolated(unsafe) var given = false
        nonisolated(unsafe) let source = buffer
        while true {
            let out = AVAudioCompressedBuffer(format: output, packetCapacity: 64, maximumPacketSize: converter.maximumOutputPacketSize)
            var error: NSError?
            let status = converter.convert(to: out, error: &error) { _, status in
                if given { status.pointee = .endOfStream; return nil }
                given = true
                status.pointee = .haveData
                return source
            }
            if status == .error { throw error ?? Failed() }
            if let descriptions = out.packetDescriptions {
                for i in 0..<Int(out.packetCount) {
                    let d = descriptions[i]
                    made.append(Data(bytes: out.data + Int(d.mStartOffset), count: Int(d.mDataByteSize)))
                }
            }
            if status != .haveData { break }
        }

        let priming = Int(converter.primeInfo.leadingFrames)
        let wanted = (priming + frames + framesPerPacket - 1) / framesPerPacket
        let loop = music.period / framesPerPacket
        var all = Array(made.prefix(wanted))
        while all.count < wanted, made.count >= loop * 2 { all.append(made[loop + (all.count - loop) % loop]) }
        return (Packets(packets: all, priming: priming), frames)
    }
}
