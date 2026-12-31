#if os(tvOS)
import Foundation

/// What the Home Screen shows above the apps while needle is chosen there. The app writes it, the extension only reads.
/// It holds no address and no key.
struct Shelf: Codable, Equatable {
    struct Item: Codable, Equatable { var id: String, above: String?, title: String, below: String, picture: String, play: URL, show: URL }
    var items: [Item] = []

    /// An Apple TV lets apps write nowhere else in a shared folder, and may empty it. Then there's the drawn picture.
    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.de.specht-labs.needle")?.appending(path: "Library/Caches/Shelf") }
    static func load() -> Shelf? { folder.flatMap { try? Data(contentsOf: $0.appending(path: "shelf.json")) }.flatMap { try? JSONDecoder().decode(Shelf.self, from: $0) } }

    static func link(_ host: String, _ list: String? = nil) -> URL {
        var c = URLComponents(); c.scheme = "needle"; c.host = host
        if let list { c.queryItems = [URLQueryItem(name: "id", value: list)] }
        return c.url!
    }
}
#endif
