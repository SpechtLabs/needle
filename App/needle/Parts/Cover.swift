import AppCore
import ImageIO
import Library
import OpenSubsonic
import SwiftUI

/// A record's sleeve: whole, square corners, nothing printed on it. A cover that isn't square keeps its shape.
struct Cover: View {
    var album: Album?
    var size: CoverStore.Size = .small
    @Environment(AppModel.self) private var model
    /// With the cover it belongs to: a view that gets another record must not go on showing the old one.
    @State private var loaded: (id: String, image: CGImage)?
    @State private var isMissing = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit() } else {
                Rectangle().fill(.quaternary.opacity(0.7))
                if isMissing { Plain(title: album?.name ?? "") }
            }
        }
        .aspectRatio(image.map { Double($0.width) / Double($0.height) } ?? 1, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .aspectRatio(1, contentMode: .fit)
        .task(id: Key(id: album?.coverArt, size: size, isIn: model.connection == .connected)) { await load() }
        .accessibilityHidden(true)
    }

    private var image: CGImage? { loaded.flatMap { $0.id == album?.coverArt ? $0.image : nil } ?? ready }
    /// From memory, so that a page that comes up has its covers in the first frame.
    private var ready: CGImage? { album?.coverArt.flatMap { Pictures.shared[$0, size] ?? Pictures.shared[$0, .small] } }
    private struct Key: Hashable { var id: String?; var size: CoverStore.Size; var isIn: Bool }

    /// Without a cover the record shows its title, like a plain sleeve somebody wrote on.
    private struct Plain: View {
        var title: String
        var body: some View {
            GeometryReader { g in
                if g.size.width > 110 { Text(title).font(.system(size: max(11, g.size.width * 0.09), weight: .semibold)).foregroundStyle(.secondary).padding(g.size.width * 0.07).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading) }
                else { Circle().strokeBorder(.secondary, lineWidth: 1.5).padding(g.size.width * 0.27) }
            }
        }
    }

    private func load() async {
        guard let id = album?.coverArt else { isMissing = true; return }
        isMissing = false
        if let hit = Pictures.shared[id, size] { loaded = (id, hit); return }
        // The small one is usually here already and stands in until the large one comes.
        let new = await model.picture(id, size)
        guard !Task.isCancelled else { return }
        if let new { loaded = (id, new) }
        isMissing = image == nil
    }
}

/// Decoded covers, as many as fit into a fixed amount of memory.
@MainActor final class Pictures {
    static let shared = Pictures()
    private final class Box { let image: CGImage; init(_ i: CGImage) { image = i } }
    private let cache = NSCache<NSString, Box>()
    init() { cache.totalCostLimit = 160 << 20 }
    subscript(_ id: String, _ size: CoverStore.Size) -> CGImage? {
        get { cache.object(forKey: "\(id) \(size.rawValue)" as NSString)?.image }
        set { if let newValue { cache.setObject(Box(newValue), forKey: "\(id) \(size.rawValue)" as NSString, cost: newValue.bytesPerRow * newValue.height) } }
    }
    @concurrent nonisolated static func decode(_ d: Data, _ side: Int) async -> CGImage? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
    }
}

extension AppModel {
    func picture(_ id: String, _ size: CoverStore.Size) async -> CGImage? {
        guard let d = await covers.cover(id, size, from: client), let i = await Pictures.decode(d, size.rawValue) else { return nil }
        Pictures.shared[id, size] = i
        return i
    }
}
