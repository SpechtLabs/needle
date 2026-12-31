import TVServices

/// Full pictures above the apps: the song to carry on with, then the playlists.
final class ShelfProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent(completionHandler: @escaping ((any TVTopShelfContent)?) -> Void) { completionHandler(content()) }

    private func content() -> (any TVTopShelfContent)? {
        guard let folder = Shelf.folder, let s = Shelf.load() else { return nil }
        let items = s.items.compactMap { i -> TVTopShelfCarouselItem? in
            let u = folder.appending(path: i.picture)
            guard FileManager.default.fileExists(atPath: u.path) else { return nil }
            let t = TVTopShelfCarouselItem(identifier: i.id)
            t.contextTitle = i.above; t.title = i.title; t.summary = i.below
            t.setImageURL(u, for: .screenScale1x); t.setImageURL(u, for: .screenScale2x)
            t.playAction = TVTopShelfAction(url: i.play); t.displayAction = TVTopShelfAction(url: i.show)
            return t
        }
        return items.isEmpty ? nil : TVTopShelfCarouselContent(style: .actions, items: items)
    }
}
