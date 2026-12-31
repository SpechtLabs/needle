import AppCore
import CryptoKit
import OpenSubsonic
import SwiftUI
import TVServices

/// Keeps the pictures on the Home Screen up to date: the sleeve in full height on the right, its colour on the left,
/// with the title written on it. The system shows titles nowhere, only two buttons in the lower middle.
final class ShelfFeed {
    private struct Plan: Equatable { var item: Shelf.Item, covers: [String] }
    private let model: AppModel
    private var last: Shelf?, next: Task<Void, Never>?
    private static let most = 9

    init(_ model: AppModel) { self.model = model; watch(); changed() }
    func stop() { next?.cancel(); next = nil }

    private func watch() {
        withObservationTracking { _ = plans() } onChange: { [weak self] in Task { @MainActor in self?.changed(); self?.watch() } }
    }
    private func changed() {
        next?.cancel()
        next = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { await write() } }
    }

    private func plans() -> [Plan] {
        var out: [Plan] = []
        func add(_ id: String, _ above: String?, _ title: String, _ below: String, _ albums: [Album], _ play: URL, _ show: URL) {
            let c = albums.compactMap(\.coverArt), covers = c.count >= 4 ? Array(c.prefix(4)) : Array(c.prefix(1))
            guard !covers.isEmpty, out.count < Self.most else { return }
            let name = SHA256.hash(data: Data((covers + [above ?? "", title, below]).joined(separator: "\n").utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + ".jpg"
            out.append(Plan(item: .init(id: id, above: above, title: title, below: below, picture: name, play: play, show: show), covers: covers))
        }
        if let s = model.currentSong, let a = model.currentAlbum {
            add("now", model.queue.source.map { "Carry on in \($0.title)" } ?? "Carry on", s.title, s.artist ?? "", [a], Shelf.link("play"), Shelf.link("player"))
        }
        let loved = model.lovedSongs, recent = model.recent.filter { $0.kind == .playlist }.map(\.id), all = model.playlists
        if !loved.isEmpty { add("favorites", nil, "Favorites", Self.size(loved), model.sleeves(loved), Shelf.link("play", "favorites"), Shelf.link("list", "favorites")) }
        for p in recent.compactMap({ i in all.first { $0.id == i } }) + all.filter({ !recent.contains($0.id) }) {
            let songs = model.songs(p)
            if !songs.isEmpty { add("list " + p.id, "Playlist", p.name, Self.size(songs), model.sleeves(songs), Shelf.link("play", p.id), Shelf.link("list", p.id)) }
        }
        return out
    }
    private static func size(_ s: [Song]) -> String { "\(Say.count(s.count, "song")) · \(Say.length(s.reduce(0) { $0 + ($1.duration ?? 0) }))" }

    private func write() async {
        guard let folder = Shelf.folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let all = plans()
        var shelf = Shelf()
        for p in all {
            let u = folder.appending(path: p.item.picture)
            if !FileManager.default.fileExists(atPath: u.path) {
                var pictures: [CGImage] = []
                for c in p.covers { if let i = await model.picture(c, p.covers.count == 1 ? .full : .small) { pictures.append(i) } }
                guard !Task.isCancelled else { return }
                // Without the server there's no new picture; a later look tries again.
                guard pictures.count == p.covers.count, let first = pictures.first else { continue }
                let g = (Ground(first) ?? .plain).fitting(isDark: true)
                let r = ImageRenderer(content: Words(item: p.item, ink: g.ink)); r.scale = 2
                guard await Self.draw(pictures, g, words: r.cgImage, to: u) else { continue }
            }
            shelf.items.append(p.item)
        }
        guard !Task.isCancelled, shelf != last, let d = try? JSONEncoder().encode(shelf) else { return }
        last = shelf
        try? d.write(to: folder.appending(path: "shelf.json"), options: .atomic)
        let names = Set(shelf.items.map(\.picture) + ["shelf.json"])
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !names.contains(f) { try? FileManager.default.removeItem(at: folder.appending(path: f)) }
        TVTopShelfContentProvider.topShelfContentDidChange()
    }

    /// For a 4K screen.
    @concurrent nonisolated private static func draw(_ pictures: [CGImage], _ g: Ground, words: CGImage?, to u: URL) async -> Bool {
        let w = 3840, h = 2160
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
        c.setFillColor(CGColor(srgbRed: g.r, green: g.g, blue: g.b, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.interpolationQuality = .high
        let n = pictures.count == 1 ? 1 : 2, side = h / n
        for (i, p) in pictures.prefix(n * n).enumerated() {
            // Never cropped: a sleeve that isn't square keeps its shape on the colour.
            let f = Double(side) / Double(max(p.width, p.height)), pw = Double(p.width) * f, ph = Double(p.height) * f
            c.draw(p, in: CGRect(x: Double(w - h + (i % n) * side) + (Double(side) - pw) / 2, y: Double(h - (i / n + 1) * side) + (Double(side) - ph) / 2, width: pw, height: ph))
        }
        if let words { c.draw(words, in: CGRect(x: 0, y: h - words.height, width: words.width, height: words.height)) }
        guard let image = c.makeImage(), let out = CGImageDestinationCreateWithURL(u as CFURL, "public.jpeg" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(out)
    }
}

/// Above the row of apps, the arrow at the side and the buttons.
private struct Words: View {
    var item: Shelf.Item, ink: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let a = item.above { Text(a).font(.system(size: 31, weight: .medium)).lineLimit(1).opacity(0.7) }
            Text(item.title).headline(item.title.count > 24 ? 84 : 108).lineLimit(3).minimumScaleFactor(0.5).lineSpacing(-8)
            Text(item.below).font(.system(size: 36, weight: .medium)).lineLimit(1).opacity(0.7)
        }
        .foregroundStyle(ink).padding(.leading, 90).padding(.trailing, 50).padding(.top, 96).frame(width: 840, height: 500, alignment: .topLeading)
    }
}
