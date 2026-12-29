import Foundation
import Playback
import Storage

/// Where the sound leaves the device.
public struct OutputInfo: Sendable, Equatable {
    public enum Kind: Sendable { case builtIn, wired, bluetooth, airPlay, other }
    public var name: String
    public var kind: Kind
    /// Hz, where the system says so.
    public var rate: Int?
    public init(name: String, kind: Kind, rate: Int?) { self.name = name; self.kind = kind; self.rate = rate }
}

/// The three places where sound can change, each in plain words: the file in the library, the copy that's playing, and
/// the way out. It never judges and never rounds up.
public struct SoundPath: Sendable, Equatable {
    public struct Step: Sendable, Equatable { public var title: String; public var text: String; public var note: String?; public var isChanged: Bool }
    public var steps: [Step]
    /// The one line that's always visible.
    public var line: String
    /// Everything up to the output is exactly the file.
    public var isExact: Bool

    public init(song: SongRef, rendition: Rendition, format: SoundFormat, isLevelled: Bool, isHere: Bool, output: OutputInfo?) {
        let file = Self.describe(codec: Self.codec(song.suffix), rate: song.sampleRate, bits: song.bitDepth, kbps: song.isLossless ? nil : song.kbps)
        var changed = false
        var s = [Step(title: "In your library", text: file, note: nil, isChanged: false)]
        switch rendition {
        case .original:
            line = file
            s.append(Step(title: isHere ? "On this device" : "From the server", text: "The same file", note: nil, isChanged: false))
        case .transcoded(_, let kbps):
            changed = true
            line = "\(format.codec), \(kbps) kbit/s"
            s.append(Step(title: isHere ? "On this device" : "From the server", text: "\(format.codec), \(kbps) kbit/s", note: "A smaller copy, made by the server", isChanged: true))
        }
        if isLevelled { changed = true; s.append(Step(title: "Volume", text: "Levelled", note: "The samples are scaled by the album's gain", isChanged: true)) }
        if let o = output {
            var note: String?, touched = false
            switch o.kind {
            case .bluetooth: note = "Bluetooth compresses the sound once more"; touched = true
            case .airPlay: note = "AirPlay decides the format from here on"; touched = true
            default: if let r = o.rate, r != format.rate { note = "The system converts \(Self.khz(format.rate)) to \(Self.khz(r))"; touched = true }
            }
            s.append(Step(title: "Out through", text: o.rate.map { "\(o.name), \(Self.khz($0))" } ?? o.name, note: note, isChanged: touched))
            changed = changed || touched
        }
        steps = s; isExact = !changed
    }

    public static func codec(_ suffix: String) -> String {
        switch suffix { case "flac": "FLAC"; case "mp3": "MP3"; case "opus": "Opus"; case "m4a", "alac": "Apple Lossless"; case "aac": "AAC"; case "ogg": "Vorbis"; case "wav": "WAV"; default: suffix.uppercased() }
    }
    public static func khz(_ hz: Int) -> String { (hz % 1000 == 0 ? "\(hz / 1000)" : (Double(hz) / 1000).formatted(.number.precision(.fractionLength(1...2)).locale(Locale(identifier: "en")))) + " kHz" }
    public static func describe(codec: String, rate: Int, bits: Int?, kbps: Int?) -> String {
        [codec, rate > 0 ? khz(rate) : nil, bits.map { "\($0) bit" }, kbps.flatMap { $0 > 0 ? "\($0) kbit/s" : nil }].compactMap(\.self).joined(separator: ", ")
    }
}
