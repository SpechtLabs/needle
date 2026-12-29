import Foundation

/// Quiet tones: a low note that never stops and a few notes of a pentatonic scale over it.
///
/// The music repeats every 3.84 seconds. That is a whole number of frames at every rate used here and of packets for
/// Opus and AAC at 48 kHz, so any part of a song can be had by copying, and the lossy encoders only see a few periods.
struct Music: Sendable {
    static let seconds = 3.84

    let period: Int
    /// Stereo, interleaved, each sample in the upper bits of an `Int32`.
    let samples: [Int32]

    init(_ spec: AudioSpec, rate: Int) {
        let period = Int((Self.seconds * Double(rate)).rounded())
        var left = [Float](repeating: 0, count: period), right = left
        let root = 220 * pow(2, Double(spec.key % 12) / 12)
        let scale = [0, 3, 5, 7, 10, 12, 15, 17]
        let table = (0..<4096).map { Float(sin(2 * .pi * Double($0) / 4096)) }

        /// Adds a tone whose loudness follows `level`, given the position within the note.
        func add(_ hertz: Double, from: Int, count: Int, left l: Float, right r: Float, level: (Int) -> Float) {
            var phase = 0.0
            let step = hertz * 4096 / Double(rate)
            var i = 0
            while i < count {
                let v = table[Int(phase) & 4095] * level(i)
                left[from + i] += v * l
                right[from + i] += v * r
                phase += step
                i += 1
            }
        }

        // A whole number of cycles per period, so the low note runs on across the repeat.
        add((root * Self.seconds).rounded() / Self.seconds, from: 0, count: period, left: 0.05, right: 0.05) { _ in 1 }
        var seed = spec.melody
        let notes = 8, length = period / notes, attack = Float(rate) * 0.04, release = Float(rate) * 0.08
        for n in 0..<notes {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let hertz = root * pow(2, Double(scale[Int(seed >> 33) % scale.count]) / 12)
            let pan = Float(seed >> 50 & 7) / 16
            add(hertz, from: n * length, count: length, left: 0.11 - pan * 0.1, right: 0.06 + pan * 0.1) { i in
                min(1, Float(i) / attack, Float(length - i) / release) * (1 - 0.6 * Float(i) / Float(length))
            }
        }

        let shift = Int32(32 - spec.bits), full = Float(1 << (spec.bits - 1))
        var out = [Int32](repeating: 0, count: period * 2)
        for i in 0..<period {
            out[2 * i] = Int32((left[i] * full).rounded()) << shift
            out[2 * i + 1] = Int32((right[i] * full).rounded()) << shift
        }
        self.period = period
        samples = out
    }

    /// Copies frames of the endless signal, starting at `position`.
    func copy(from position: Int, frames: Int, into target: UnsafeMutablePointer<Int32>) {
        samples.withUnsafeBufferPointer { source in
            var done = 0
            while done < frames {
                let at = (position + done) % period
                let n = min(period - at, frames - done)
                (target + done * 2).update(from: source.baseAddress! + at * 2, count: n * 2)
                done += n
            }
        }
    }
}
