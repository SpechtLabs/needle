import AppCore
import Library
import OpenSubsonic
import SwiftUI
import WidgetKit

/// Keeps the widgets up to date, and does what somebody asks for in one.
final class WidgetFeed {
    private let model: AppModel
    private var last: Board?, next: Task<Void, Never>?

    init(_ model: AppModel) { self.model = model; watch() }

    private func watch() {
        withObservationTracking { _ = board() } onChange: { [weak self] in Task { @MainActor in self?.changed() } }
    }
    /// Several things change at once when a song starts, and the system counts how often widgets reload.
    private func changed() {
        next?.cancel()
        next = Task { try? await Task.sleep(for: .milliseconds(300)); if !Task.isCancelled { await write() } }
        watch()
    }

    private func board() -> Board {
        var b = Board()
        // A widget is about the device it's on.
        if let s = model.ownSong, model.preview == nil {
            b.now = .init(title: s.title, artist: s.artist ?? "", from: model.ownFrom?.title, isPlaying: model.ownIsPlaying, cover: model.ownAlbum?.coverArt)
        } else if model.preview != nil { b.now = last?.now }
        let ids = model.recent.filter { $0.kind == .playlist }.map(\.id), all = model.playlists
        let lists = ids.compactMap { i in all.first { $0.id == i } } + all.filter { !ids.contains($0.id) }
        b.lists = lists.prefix(6).map { p in
            let songs = model.songs(p), isOn = model.ownIsPlaying && model.ownSource?.kind == .playlist && model.ownSource?.id == p.id
            return .init(id: p.id, name: p.name, songs: p.songIDs.count, cover: songs.first.flatMap { model.catalogue.album(ofSong: $0.id)?.coverArt }, isPlaying: isOn)
        }
        return b
    }

    func write() async {
        guard let folder = Board.folder else { return }
        var b = board()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let covers = Set([b.now?.cover].compactMap(\.self) + b.lists.compactMap(\.cover))
        for c in covers {
            let i = await model.picture(c, .small), u = folder.appending(path: Board.file(c))
            if c == b.now?.cover { b.now?.ground = i.flatMap(Ground.init) }
            if let i, !FileManager.default.fileExists(atPath: u.path) { Self.save(i, u) }
        }
        guard b != last, let d = try? JSONEncoder().encode(b) else { return }
        last = b
        try? d.write(to: folder.appending(path: "board.json"), options: .atomic)
        let names = Set(covers.map(Board.file) + ["board.json"])
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !names.contains(f) { try? FileManager.default.removeItem(at: folder.appending(path: f)) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Small: a widget gets little memory.
    private static func save(_ i: CGImage, _ u: URL) {
        let n = 300, w = i.width >= i.height ? n : n * i.width / i.height, h = i.height >= i.width ? n : n * i.height / i.width
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let small = c.makeImage(), let out = CGImageDestinationCreateWithURL(u as CFURL, "public.jpeg" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(out, small, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary); CGImageDestinationFinalize(out)
    }

    func act(_ w: Remote.Wish) async {
        model.controlHere()
        switch w {
        case .toggle: await model.toggle()
        case .next: await model.next()
        case .play(let id): if let p = model.playlists.first(where: { $0.id == id }) { await model.play(QueueSource(.playlist, id: p.id, title: p.name), model.songs(p)) }
        }
        await write()
    }
}
