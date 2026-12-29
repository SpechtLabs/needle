import AVFoundation

/// A test signal whose every sample can be worked out from its position, so a missing, doubled or changed sample shows.
public struct Tone: Sendable {
    public var rate: Double
    public var bits: Int
    public var frequency: Double
    public init(rate: Double = 44_100, bits: Int = 16, frequency: Double = 220) { self.rate = rate; self.bits = bits; self.frequency = frequency }

    /// The sample at a position, as the whole number that belongs into the file. Left and right differ.
    public func sample(_ frame: Int, channel: Int) -> Int32 {
        let f = channel == 0 ? frequency : frequency * 1.5
        let full = Double(1 << (bits - 1))
        return Int32((sin(2 * .pi * f * Double(frame) / rate) * 0.25 * full).rounded())
    }

    /// The same as the player should hand it over: a 32-bit float holds 24 bits exactly.
    public func float(_ frame: Int, channel: Int) -> Float { Float(sample(frame, channel: channel)) / Float(1 << (bits - 1)) }

    /// Writes the frames as a file. FLAC and Apple Lossless keep them exactly.
    public func write(_ frames: Range<Int>, to url: URL, as format: AudioFormatID = kAudioFormatFLAC, bitRate: Int = 128_000) throws {
        var settings: [String: Any] = [AVFormatIDKey: format, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2]
        switch format {
        case kAudioFormatFLAC, kAudioFormatAppleLossless: settings[AVEncoderBitDepthHintKey] = bits
        case kAudioFormatLinearPCM: settings[AVLinearPCMBitDepthKey] = bits; settings[AVLinearPCMIsFloatKey] = false; settings[AVLinearPCMIsBigEndianKey] = false
        default: settings[AVEncoderBitRateKey] = bitRate
        }
        try? FileManager.default.removeItem(at: url)
        // The FLAC encoder takes its bit depth from the samples it gets and not from the hint.
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: bits == 16 ? .pcmFormatInt16 : .pcmFormatInt32, interleaved: true)
        var at = frames.lowerBound
        while at < frames.upperBound {
            let n = min(16_384, frames.upperBound - at)
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(n))!
            buffer.frameLength = AVAudioFrameCount(n)
            for i in 0..<n {
                for c in 0..<2 {
                    let s = sample(at + i, channel: c)
                    if bits == 16 { buffer.int16ChannelData![0][i * 2 + c] = Int16(s) } else { buffer.int32ChannelData![0][i * 2 + c] = s << (32 - Int32(bits)) }
                }
            }
            try file.write(from: buffer)
            at += n
        }
        file.close()
    }
}
