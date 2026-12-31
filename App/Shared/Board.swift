import AppIntents
import Foundation

/// What the widgets show. The app writes it into the folder both share; a widget only reads. It holds no address and no key.
struct Board: Codable, Equatable {
    struct Now: Codable, Equatable { var title: String, artist: String, from: String?, isPlaying: Bool, cover: String?, ground: Ground? = nil }
    struct List: Codable, Equatable, Identifiable { var id: String, name: String, songs: Int, cover: String?, isPlaying: Bool }
    var now: Now?
    var lists: [List] = []

    #if os(macOS)
    // Names that start with "group." need a provisioning profile on the Mac, and needle is signed for this Mac only.
    /// `scripts/package.sh` puts the team in front, which macOS wants from an app that comes in a disk image.
    static let group = Bundle.main.object(forInfoDictionaryKey: "SharedGroup") as? String ?? "de.specht-labs.needle.shared"
    #else
    static let group = "group.de.specht-labs.needle"
    #endif
    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "Widgets") }

    static func load() -> Board? {
        folder.flatMap { try? Data(contentsOf: $0.appending(path: "board.json")) }.flatMap { try? JSONDecoder().decode(Board.self, from: $0) }
    }
    /// Names of files are made from the server's ids, so they're kept to letters and digits.
    static func file(_ cover: String) -> String { cover.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? String($0) : "_" }.joined() + "-square.jpg" }
    static func picture(_ cover: String?) -> URL? { cover.flatMap { c in folder?.appending(path: file(c)) } }
}

/// What a widget can ask the app for. The system runs these inside the app, and starts it in the background if needed.
@MainActor enum Remote {
    enum Wish: Sendable { case toggle, next, play(playlist: String) }
    static var act: (@MainActor @Sendable (Wish) async -> Void)?
}

struct TogglePlaying: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play or Pause"
    static let isDiscoverable = false
    init() {}
    @MainActor func perform() async throws -> some IntentResult { await Remote.act?(.toggle); return .result() }
}

struct NextSong: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Next Song"
    static let isDiscoverable = false
    init() {}
    @MainActor func perform() async throws -> some IntentResult { await Remote.act?(.next); return .result() }
}

struct PlayList: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play a Playlist"
    static let isDiscoverable = false
    @Parameter(title: "Playlist") var id: String
    init() {}
    init(_ id: String) { self.id = id }
    @MainActor func perform() async throws -> some IntentResult { await Remote.act?(.play(playlist: id)); return .result() }
}
