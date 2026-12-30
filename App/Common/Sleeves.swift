import AppCore
import OpenSubsonic
import SwiftUI

/// The colour of a sleeve's edge, kept so that a page has it at once the second time.
@MainActor enum Grounds {
    static var known: [String: Ground] = [:]
    static func of(_ a: Album?) -> Ground? { a?.coverArt.flatMap { known[$0] } }
}

private struct Edge: ViewModifier {
    var album: Album?
    @Binding var ground: Ground?
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        // Again when the server comes back: what it couldn't fetch before it can now.
        content.task(id: [album?.coverArt, model.connection == .connected ? "in" : nil]) {
            guard let id = album?.coverArt else { ground = nil; return }
            if let g = Grounds.known[id] { ground = g; return }
            var i = Pictures.shared[id, .small] ?? Pictures.shared[id, .full]
            if i == nil { i = await model.picture(id, .small) }
            guard !Task.isCancelled, let g = i.flatMap(Ground.init) else { return }
            Grounds.known[id] = g; ground = g
        }
    }
}
extension View { func edge(of a: Album?, _ g: Binding<Ground?>) -> some View { modifier(Edge(album: a, ground: g)) } }

/// Four sleeves as one square, or one if the songs come from fewer albums. None of them is cropped.
struct Mosaic: View {
    var albums: [Album]
    var body: some View {
        if albums.count >= 4 {
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { Cover(album: albums[0]); Cover(album: albums[1]) }
                GridRow { Cover(album: albums[2]); Cover(album: albums[3]) }
            }
            .aspectRatio(1, contentMode: .fit)
        } else if let a = albums.first { Cover(album: a, size: .full) }
        else { Rectangle().fill(Color.fill).overlay { Image(systemName: "music.note").font(.system(size: 34, weight: .medium)).foregroundStyle(.tertiary) }.aspectRatio(1, contentMode: .fit) }
    }
}

extension AppModel {
    /// The first albums the songs come from, each once.
    func sleeves(_ songs: [Song], _ n: Int = 4) -> [Album] {
        var seen = Set<String>(), out: [Album] = []
        for s in songs { guard out.count < n else { break }; if let a = album(of: s), a.coverArt != nil, seen.insert(a.coverArt!).inserted { out.append(a) } }
        return out
    }
}
