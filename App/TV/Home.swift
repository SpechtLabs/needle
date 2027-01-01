import AppCore
import OpenSubsonic
import SwiftUI

/// The places there are. `list` is the playlists with one of them chosen, and a draft without an id is one that didn't come about.
enum Spot: Equatable { case player, next, lists, search, list(String), draft(String?) }

/// The player with a page above and one below it.
struct Home: View {
    var visit: TVStage.Visit?
    @Environment(AppModel.self) private var model
    @State private var spot = Spot.player
    /// Where the last page came from, so that it moves the way the ring was pressed.
    @State private var edge = Edge.bottom
    @State private var note: String?
    /// The playlist somebody chose on the Home Screen.
    @State private var visited: String?

    var body: some View {
        ZStack {
            // Without a song there's nothing to show, so the playlists come first.
            switch model.currentSong == nil && spot == .player ? .lists : spot {
            case .player: PlayerScreen(go: go, say: say).transition(way)
            case .next: NextScreen(go: go, say: say).transition(way)
            case .lists, .list: ListsScreen(first: visited, go: go, say: say).id(visited).transition(way)
            case .draft(let id): DraftScreen(id: id, go: go, say: say).id(id).transition(way)
            case .search: SearchScreen(go: go, say: say).transition(way)
            }
        }
        .overlay(alignment: .bottom) {
            if let note {
                Text(note).font(.system(size: 30, weight: .semibold)).foregroundStyle(Color.page).padding(.horizontal, 32).padding(.vertical, 18)
                    .background(Color.primary, in: .rect(cornerRadius: 16)).padding(.bottom, 64).transition(.opacity)
            }
        }
        .background(Color.page).ignoresSafeArea()
        .onAppear { model.composer.onEnd = ended }
        .onChange(of: visit, initial: true) { if let visit { visited = visit.list; go(visit.spot) } }
        .task(id: note) { if note != nil { try? await Task.sleep(for: .seconds(2.6)); withAnimation { note = nil } } }
    }

    @Environment(\.accessibilityReduceMotion) private var isStill
    private var way: AnyTransition { isStill ? .opacity : .asymmetric(insertion: .move(edge: edge).combined(with: .opacity), removal: .opacity) }

    private func go(_ to: Spot) {
        if to == .player, model.currentSong == nil { return }
        // Back from a draft, the focus is on its row.
        if case .list(let id) = to { visited = id } else if case .draft(let id) = spot, to == .lists { visited = id } else if to != .lists { visited = nil }
        edge = switch (spot, to) { case (.draft, .lists), (.draft, .list): .top; case (_, .draft): .bottom; case (_, .lists): .top; case (.lists, .player): .bottom; case (_, .next): .bottom; default: .top }
        withAnimation(.easeOut(duration: 0.26)) { spot = to }
    }
    /// A run is over. Whoever isn't looking hears of it where they are.
    private func ended(_ e: Composer.Ending) {
        guard let d = e.draft else {
            if case .draft(let id) = spot, model.composer.draft(id) == nil { spot = e.isStopped ? .lists : .draft(nil) } else if !e.isStopped { say("The playlist you described didn’t come about") }
            return
        }
        guard spot != .draft(d.id), !e.isStopped else { return }
        say(e.trouble == nil ? "\(d.title) is ready, above your playlists" : "\(d.title) broke off")
    }
    private func say(_ s: String) { withAnimation { note = s } }
}

/// A row that turns into ink when it has the focus.
struct RowButton: ButtonStyle {
    var corner = 18.0
    @Environment(\.isFocused) private var isFocused
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(isFocused ? Color.page : .primary).background(isFocused ? Color.primary : .clear, in: .rect(cornerRadius: corner))
            .environment(\.colorScheme, scheme).opacity(c.isPressed ? 0.8 : 1).animation(.easeOut(duration: 0.12), value: isFocused)
    }
    @Environment(\.colorScheme) private var scheme
}
/// Grey that can be read on both the page and the ink.
struct Quiet: ViewModifier { @Environment(\.isFocused) private var isFocused; func body(content: Content) -> some View { content.opacity(isFocused ? 0.75 : 0.62) } }
extension View { func quiet() -> some View { modifier(Quiet()) } }

struct SongRow: View {
    var song: Song
    var detail: String?
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 26) {
            Cover(album: model.album(of: song)).frame(width: 80, height: 80)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title).font(.system(size: 36, weight: .semibold)).lineLimit(1)
                Text(detail ?? song.artist ?? "").font(.system(size: 27)).lineLimit(1).quiet()
            }
            Spacer(minLength: 20)
            Text(Say.clock(song.duration ?? 0)).font(.system(size: 28)).monospacedDigit().quiet()
        }
        .padding(.horizontal, 22).frame(height: 112)
    }
}

/// What can be done with one song, the same everywhere.
struct SongMenu: View {
    var song: Song
    var say: (String) -> Void
    var isQueued = true
    @Environment(AppModel.self) private var model
    var body: some View {
        if isQueued {
            Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") { run { await model.playNext([song]) }; say("Plays next") }
            Button("Add to Queue", systemImage: "text.append") { run { await model.addToQueue([song]) }; say("Added to the queue") }
        }
        let isLoved = model.isLoved(song)
        Button(isLoved ? "Remove from Favorites" : "Add to Favorites", systemImage: isLoved ? "heart.slash" : "heart") { model.love([song], !isLoved); say(isLoved ? "Removed from Favorites" : "In Favorites") }
        SteerMenu(songs: [song], artist: song.mainArtist, say: say)
        Menu("Add to a Playlist", systemImage: "music.note.list") {
            ForEach(model.playlists.filter { !$0.isReadOnly }) { p in Button(p.name) { model.add([song], to: p.id); say("Added to \(p.name)") } }
        }
    }
}

/// How far the song is: one unbroken line.
struct Line: View {
    var at: Double, length: Double
    var height = 6.0
    var ink = Color.primary
    var body: some View {
        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(ink.opacity(0.22)); Capsule().fill(ink).frame(width: length > 0 ? max(height, g.size.width * min(1, at / length)) : 0) } }.frame(height: height)
    }
}
struct Ticks<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(AppModel.self) private var model
    var body: some View { TimelineView(.periodic(from: .now, by: model.now.phase == .playing ? 0.5 : 3600)) { _ in content() } }
}
