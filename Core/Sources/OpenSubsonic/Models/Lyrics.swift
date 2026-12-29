import Foundation

public struct LyricLine: Sendable, Codable, Hashable {
    /// Seconds from the start of the song; nil when the lyrics aren't synced.
    public var start: TimeInterval?
    public var text: String
}

/// One set of lyrics for a song. A song can have several, in different languages.
public struct Lyrics: Sendable, Codable, Hashable {
    public var language: String?
    public var isSynced: Bool
    /// Already applied to `lines`; kept so it can be shown or adjusted.
    public var offset: TimeInterval
    public var displayArtist: String?
    public var displayTitle: String?
    public var lines: [LyricLine]

    private enum CodingKeys: String, CodingKey {
        case language = "lang", isSynced = "synced", offset, displayArtist, displayTitle, lines = "line"
    }

    private struct Wire: Decodable {
        var start: Double?
        var value: String
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = c.words(.language).flatMap { ["und", "xxx"].contains($0) ? nil : $0 }
        isSynced = c.lax(.isSynced) ?? false
        // The wire counts in milliseconds, and a positive offset shows lines sooner.
        let shift = (c.lax(.offset, as: Double.self) ?? 0) / 1000
        offset = shift
        displayArtist = c.words(.displayArtist)
        displayTitle = c.words(.displayTitle)
        lines = c.list(.lines, of: Wire.self).map { LyricLine(start: $0.start.map { max(0, $0 / 1000 - shift) }, text: $0.value) }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(language, forKey: .language)
        try c.encode(isSynced, forKey: .isSynced)
        try c.encodeIfPresent(displayArtist, forKey: .displayArtist)
        try c.encodeIfPresent(displayTitle, forKey: .displayTitle)
        // Back to the wire's shape, with the offset taken out again so decoding applies it once.
        try c.encode(offset * 1000, forKey: .offset)
        struct Line: Encodable { var start: Double?; var value: String }
        try c.encode(lines.map { Line(start: $0.start.map { ($0 + offset) * 1000 }, value: $0.text) }, forKey: .lines)
    }
}
