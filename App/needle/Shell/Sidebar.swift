import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// Where to go. On the iPad it's the same, behind a button.
struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    @State private var renaming: SavedPlaylist?
    @State private var deleting: SavedPlaylist?
    @State private var name = ""

    var body: some View {
        List(selection: Binding<Page?> { place.isNaming ? nil : place.showsPlayer ? .nowPlaying : place.page } set: { if let p = $0 { Self.go(place, p) } }) {
            Label("Now Playing", systemImage: "play.square").tag(Page.nowPlaying)
            Label("Home", systemImage: "house").tag(Page.home)
            Label("Search", systemImage: "magnifyingglass").tag(Page.search)
            Label("Queue", systemImage: "list.bullet").badge(model.queue.added.count).tag(Page.upNext)
                .dropDestination(for: Dragged.self) { d, _ in drop(d) { place.perform(.queue, $0) } }
            Label("Favorites", systemImage: "heart").tag(Page.favorites)
                .dropDestination(for: Dragged.self) { d, _ in drop(d) { model.love($0, true); place.say("Added \(Say.count($0.count, "song")) to Favorites") } }
            Label("Songs", systemImage: "music.note").tag(Page.songs)
            Label("Albums", systemImage: "square.stack").tag(Page.albums)
            Label("Artists", systemImage: "music.microphone").tag(Page.artists)
            Section("Playlists") {
                ForEach(model.playlists) { p in
                    HStack {
                        Text(p.name).lineLimit(type.isAccessibilitySize ? 2 : 1)
                        Spacer(minLength: 4)
                        if model.queue.source == QueueSource(.playlist, id: p.id, title: p.name), !model.queue.isEmpty { Bars().foregroundStyle(.secondary) }
                    }
                    .tag(Page.playlist(p.id))
                    .dropDestination(for: Dragged.self) { d, _ in !p.isReadOnly && d.first?.playlist != p.id && drop(d) { place.add($0, to: p) } }
                    .contextMenu {
                        let source = QueueSource(.playlist, id: p.id, title: p.name), songs = model.songs(p)
                        Button("Play") { run { await model.play(source, songs) } }.disabled(songs.isEmpty)
                        Button("Shuffle") { run { await model.shuffle(source, songs) } }.disabled(songs.isEmpty)
                        Button("Play Next") { place.perform(.next, songs) }.disabled(songs.isEmpty)
                        Button("Add to Queue") { place.perform(.queue, songs) }.disabled(songs.isEmpty)
                        Divider()
                        Button(model.isKept(source) ? "Don't Keep on This \(Say.device)" : "Keep on This \(Say.device)") { run { if model.isKept(source) { await model.release(source) } else { await model.keep(source) } } }
                        Button("Duplicate") { place.open(.playlist(model.makePlaylist(p.name + " copy", songs).id)) }
                        if !p.isReadOnly { Button("Rename…") { name = p.name; renaming = p }; Divider(); Button("Delete…") { deleting = p } }
                    }
                }
                Button { place.newPlaylist() } label: { Label("New Playlist", systemImage: "plus") }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .tint(.gray).foregroundStyle(.primary)
        .safeAreaInset(edge: .bottom) { Standing() }
        .alert("Rename playlist", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }) {
            TextField("Name", text: $name)
            Button("Rename") { if let p = renaming, !name.isEmpty { model.changePlaylist(p.id, "Rename") { $0.name = name } } }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }) {
            Button("Delete Playlist", role: .destructive) { if let p = deleting { run { await model.deletePlaylist(p.id); if place.page == .playlist(p.id) { place.begin(.search) } } } }
        } message: { Text("It goes from the server and from your other devices as well. The songs stay in your library.") }
    }
    private static func go(_ place: Place, _ p: Page) {
        #if os(iOS)
        place.go(to: p)
        #else
        place.open(p)
        #endif
    }
    private func drop(_ d: [Dragged], _ body: ([Song]) -> Void) -> Bool { let s = d.flatMap(model.songs); guard !s.isEmpty else { return false }; body(s); return true }
}

/// Says when something isn't as usual: no server, changes that wait. Otherwise it's empty.
struct Standing: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let t = text { Text(t).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12) }
    }
    private var text: String? {
        let waiting = model.playlists.count { $0.isWaiting && !$0.isReadOnly }
        let later = waiting > 0 ? " \(Say.count(waiting, "playlist")) will be sent when it's back." : ""
        if model.prefersOffline { return "Offline, because you said so." }
        switch model.connection {
        case .unreachable: return "The server can't be reached. What's on this \(Say.device) plays." + later
        case .refused(let why): return why
        default: return model.progress.map { "Reading album \($0.done) of \($0.of)" }
        }
    }
}

