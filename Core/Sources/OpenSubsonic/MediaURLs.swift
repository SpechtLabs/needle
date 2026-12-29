import Foundation

public enum StreamFormat: String, Sendable, Codable, Hashable {
    case opus, mp3, aac
}

public enum StreamQuality: Sendable, Hashable {
    /// The file as it is.
    case original
    /// Converted by the server, to a format and at most so many kilobits per second. Nil leaves the choice to the server.
    case transcoded(format: StreamFormat?, maxBitRate: Int?)
}

/// Addresses for the player and the downloader to load.
///
/// They carry the sign-in, so they are as secret as the password: don't log or store them.
/// With a password each call makes a new salt, so two addresses for the same thing differ. Cache by id, not by address.
extension Client {
    /// `timeOffset` starts a transcoded stream that many seconds into the song.
    public nonisolated func streamURL(songID: String, quality: StreamQuality = .original, timeOffset: Int = 0) -> URL {
        var items = [URLQueryItem(name: "id", value: songID)]
        switch quality {
        case .original: items.append(.init(name: "format", value: "raw"))
        case .transcoded(let format, let maxBitRate):
            if let format { items.append(.init(name: "format", value: format.rawValue)) }
            if let maxBitRate { items.append(.init("maxBitRate", maxBitRate)) }
        }
        if timeOffset > 0 { items.append(.init("timeOffset", timeOffset)) }
        return url("stream", items)
    }

    public nonisolated func downloadURL(songID: String) -> URL {
        url("download", [.init(name: "id", value: songID)])
    }

    /// `size` is the longest side in pixels; nil asks for the picture as stored.
    public nonisolated func coverArtURL(id: String, size: Int? = nil) -> URL {
        var items = [URLQueryItem(name: "id", value: id)]
        if let size { items.append(.init("size", size)) }
        return url("getCoverArt", items)
    }
}
