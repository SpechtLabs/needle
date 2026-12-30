import AppCore
import Library
import OpenSubsonic
import SwiftUI

// What Home and the pages behind it are made of, on every device.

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
    func newest(_ n: Int) -> [Album] { Array(catalogue.albums.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }.prefix(n)) }
}

extension EnvironmentValues {
    /// The page is wide enough for a cover beside its title.
    @Entry var isBroad = false
    /// What the system keeps for itself at the sides, so that colours can go on under it.
    @Entry var sides = EdgeInsets()
}

/// Tells a page how wide it is.
struct Measured<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var width = 0.0
    @State private var sides = EdgeInsets()
    var body: some View { content().environment(\.isBroad, width > 540).environment(\.isWide, width > 700).onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .onGeometryChange(for: EdgeInsets.self) { EdgeInsets(top: 0, leading: $0.safeAreaInsets.leading, bottom: 0, trailing: $0.safeAreaInsets.trailing) } action: { sides = $0 }.environment(\.sides, sides) }
}

func tiles(_ least: Double, _ gap: Double = 14) -> [GridItem] { [GridItem(.adaptive(minimum: least, maximum: least * 1.75), spacing: gap, alignment: .top)] }

/// The two buttons a page is about, wide enough for a thumb.
struct BigButton: ButtonStyle {
    var ink: Color, ground: Color
    var isPrimary: Bool
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 50).padding(.horizontal, 8)
            .foregroundStyle(isPrimary && isEnabled ? ground : ink.opacity(isEnabled ? 1 : 0.4)).background(isPrimary && isEnabled ? ink : ink.opacity(0.12), in: .capsule)
            .opacity(c.isPressed ? 0.7 : 1).contentShape(.capsule)
    }
}
struct PlayButtons: View {
    var ink = Color.primary, ground = Color.page
    var play: () -> Void, shuffle: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))) {
            Button("Play", systemImage: "play.fill", action: play).buttonStyle(BigButton(ink: ink, ground: ground, isPrimary: true))
            Button("Shuffle", systemImage: "shuffle", action: shuffle).buttonStyle(BigButton(ink: ink, ground: ground, isPrimary: false))
        }
    }
}

struct ShelfTitle: View {
    var text: String
    var under: String?
    /// The page with all of it.
    var more: (() -> Void)?
    var play: (() -> Void)?
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let more { Button(action: more) { HStack(spacing: 6) { title; Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary) }.contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel(text) } else { title }
                if let under { Text(under).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if let play { Button("Play \(text)", systemImage: "play.fill", action: play).labelStyle(.iconOnly).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.page).frame(width: 40, height: 40).background(.primary, in: .circle).contentShape(.circle).buttonStyle(.plain).help("Play all of them") }
        }
        .padding(.horizontal, Fit.side).padding(.top, 34).padding(.bottom, 12)
    }
    private var title: some View { Text(text).headline(26).multilineTextAlignment(.leading).accessibilityAddTraits(.isHeader) }
}

/// A row of tiles that goes on past the edge.
struct Shelf<Tiles: View>: View {
    @Environment(\.isBroad) private var isBroad
    @ViewBuilder var tiles: () -> Tiles
    var body: some View {
        ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: isBroad ? 18 : 14) { tiles() }.scrollTargetLayout() }
            .contentMargins(.horizontal, Fit.side, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
    }
}

/// A sleeve with two or three lines under it.
struct Tile<Picture: View>: View {
    var title: String, second: String, third: String?
    var plays = false
    @ViewBuilder var picture: () -> Picture
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.isBroad) private var isBroad
    @ScaledMetric(relativeTo: .footnote) private var grown = 100.0
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            picture().padding(.bottom, 6)
            HStack(spacing: 5) { if plays { Bars().foregroundStyle(Color.needle) }; Text(title).font(.subheadline.weight(.semibold)).lineLimit(type.isAccessibilitySize ? 2 : 1) }
            Text(second).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            if let third { Text(third).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
        }
        .multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
}
extension Tile {
    init(_ title: String, _ second: String, _ third: String? = nil, plays: Bool = false, @ViewBuilder picture: @escaping () -> Picture) { self.init(title: title, second: second, third: third, plays: plays, picture: picture) }
    /// As wide as it is on a shelf.
    func onShelf(_ isBroad: Bool) -> some View { frame(width: (isBroad ? 172 : 148) * min(1.4, max(1, grown / 100))) }
}

/// Songs in columns, side by side as far as there's room, the rest a swipe away.
struct SongShelf: View {
    struct Entry: Identifiable { var song: Song; var note: String?; var id: String { song.id } }
    var entries: [Entry]
    var play: (Int) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.isBroad) private var isBroad
    var body: some View {
        let tall = isBroad && entries.count < 5 ? 2 : type.isAccessibilitySize ? 3 : 4, columns = stride(from: 0, to: entries.count, by: tall).map { Array(entries.indices[$0..<min($0 + tall, entries.count)]) }
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(columns, id: \.first) { c in
                    VStack(spacing: 0) { ForEach(c, id: \.self) { i in line(i) } }
                        // As many whole columns as fit, and the beginning of one more.
                        .containerRelativeFrame(.horizontal) { w, _ in let n = max(1, (w / 250).rounded(.down)); return columns.count <= Int(n) ? (w - 16 * (n - 1)) / n : (w - 16 * n - 28) / n }
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, Fit.side, for: .scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
    }
    private func line(_ i: Int) -> some View {
        let s = entries[i].song
        return Button { play(i) } label: {
            HStack(spacing: 12) {
                Thumb(album: model.album(of: s))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) { if model.isNow(s) { Bars().foregroundStyle(Color.needle) }; Text(s.title).fontWeight(.medium).foregroundStyle(model.isNow(s) ? Color.needle : .primary) }
                    Text([s.artist, entries[i].note].compactMap(\.self).joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                }
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6).opacity(model.canPlay(s) ? 1 : 0.45).contentShape(.rect)
        }
        .buttonStyle(.plain).contextMenu { SongMenu(songs: [s]) }.accessibilityElement(children: .combine)
    }
}

/// Loved or not. A heart is a star on the server.
struct Heart: View {
    var song: Song
    var size = 20.0
    @Environment(AppModel.self) private var model
    var body: some View {
        let on = model.isLoved(song)
        Button(on ? "Remove from Favorites" : "Add to Favorites", systemImage: on ? "heart.fill" : "heart") { model.love([song], !on) }
            .labelStyle(.iconOnly).font(.system(size: size, weight: .medium)).contentTransition(.symbolEffect(.replace)).symbolEffect(.bounce, value: on)
            .buttonStyle(.plain).frame(width: 44, height: 44).contentShape(.rect).help(on ? "Remove from Favorites" : "Add to Favorites")
    }
}

struct PlaylistMenu: View {
    var playlist: SavedPlaylist
    var rename: () -> Void, delete: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let source = QueueSource(.playlist, id: playlist.id, title: playlist.name), songs = model.songs(playlist)
        Button("Play", systemImage: "play") { run { await model.play(source, songs) } }.disabled(songs.isEmpty)
        Button("Shuffle", systemImage: "shuffle") { run { await model.shuffle(source, songs) } }.disabled(songs.isEmpty)
        Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") { place.perform(.next, songs) }.disabled(songs.isEmpty)
        Button("Add to Queue", systemImage: "text.append") { place.perform(.queue, songs) }.disabled(songs.isEmpty)
        Divider()
        Button(model.isKept(source) ? "Don't Keep on This \(Say.device)" : "Keep on This \(Say.device)", systemImage: "arrow.down.circle") { run { if model.isKept(source) { await model.release(source) } else { await model.keep(source) } } }
        Button("Duplicate", systemImage: "plus.square.on.square") { place.open(.playlist(model.makePlaylist(playlist.name + " copy", songs).id)); place.say("This is the copy") }
        if !playlist.isReadOnly { Button("Rename…", systemImage: "pencil", action: rename); Divider(); Button("Delete…", systemImage: "trash", role: .destructive, action: delete) }
    }
}

private struct Renames: ViewModifier {
    @Binding var playlist: SavedPlaylist?
    @Environment(AppModel.self) private var model
    @State private var name = ""
    func body(content: Content) -> some View {
        content.onChange(of: playlist?.id) { if let p = playlist { name = p.name } }
            .alert("Rename playlist", isPresented: Binding { playlist != nil } set: { if !$0 { playlist = nil } }) {
                TextField("Name", text: $name)
                Button("Rename") { if let p = playlist, !name.isEmpty { model.changePlaylist(p.id, "Rename") { $0.name = name } } }
                Button("Cancel", role: .cancel) {}
            }
    }
}
private struct Deletes: ViewModifier {
    @Binding var playlist: SavedPlaylist?
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    func body(content: Content) -> some View {
        content.alert("Delete “\(playlist?.name ?? "")”?", isPresented: Binding { playlist != nil } set: { if !$0 { playlist = nil } }) {
            Button("Delete Playlist", role: .destructive) { if let p = playlist { run { await model.deletePlaylist(p.id); if place.page == .playlist(p.id) { place.begin(.home) } } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It goes from the server and from your other devices as well. The songs stay in your library.") }
    }
}
extension View {
    func deletes(_ p: Binding<SavedPlaylist?>) -> some View { modifier(Deletes(playlist: p)) }
    func renames(_ p: Binding<SavedPlaylist?>) -> some View { modifier(Renames(playlist: p)) }
}
