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

    var body: some View {
        List(selection: Binding<Page?> { place.isNaming ? nil : place.showsPlayer ? .nowPlaying : place.page } set: { if let p = $0 { Self.go(place, p) } }) {
            Label("Now Playing", systemImage: "play.square").tag(Page.nowPlaying)
            Label("Home", systemImage: "house").tag(Page.home)
            Label("Search", systemImage: "magnifyingglass").tag(Page.search)
            Label("Queue", systemImage: "list.bullet").badge(model.queue.added.count).tag(Page.upNext)
                .dropDestination(for: Dragged.self) { (d: [Dragged], _: CGPoint) -> Bool in drop(d) { place.perform(.queue, $0) } }
            HStack { Label("Favorites", systemImage: "heart"); Spacer(minLength: 4); DownloadMark(state: model.mark(HomePage.favorites)) }.tag(Page.favorites)
                .dropDestination(for: Dragged.self) { (d: [Dragged], _: CGPoint) -> Bool in drop(d) { model.love($0, true); place.say("Added \(Say.count($0.count, "song")) to Favorites") } }
            Label("Songs", systemImage: "music.note").tag(Page.songs)
            Label("Albums", systemImage: "square.stack").tag(Page.albums)
            Label("Artists", systemImage: "music.microphone").tag(Page.artists)
            Label("Downloaded", systemImage: "arrow.down.circle").tag(Page.downloaded)
            if !model.composer.unsaved.isEmpty {
                Section("Not saved yet") {
                    ForEach(model.composer.unsaved) { d in
                        HStack(spacing: 9) {
                            Mosaic(albums: model.sleeves(model.composer.songs(d))).frame(width: 32, height: 32).clipShape(.rect(cornerRadius: 3))
                            VStack(alignment: .leading, spacing: 1) { Text(d.label).fontWeight(.medium).lineLimit(type.isAccessibilitySize ? 2 : 1); Text(model.composer.standing(d)).font(.caption).opacity(0.7).lineLimit(type.isAccessibilitySize ? 2 : 1).monospacedDigit() }
                        }
                        .accessibilityElement(children: .combine).tag(Page.draft(d.id)).contextMenu { DraftMenu(draft: d) }
                    }
                }
            }
            Section {
                ForEach(model.playlists + model.theirs) { p in
                    HStack {
                        Text(p.name).lineLimit(type.isAccessibilitySize ? 2 : 1)
                        Spacer(minLength: 4)
                        if let f = p.from { Image(systemName: "person.2").font(.caption).foregroundStyle(.secondary).accessibilityLabel("From \(f.owner.name)").help("From \(f.owner.name)") }
                        if model.queue.source == QueueSource(.playlist, id: p.id, title: p.name), !model.queue.isEmpty { Bars().foregroundStyle(.secondary) }
                        DownloadMark(state: model.mark(.init(.playlist, id: p.id, title: "")))
                    }
                    .tag(Page.playlist(p.id))
                    .dropDestination(for: Dragged.self) { (d: [Dragged], _: CGPoint) -> Bool in p.takesSongs && d.first?.playlist != p.id && drop(d) { place.add($0, to: p) } }
                    .contextMenu { PlaylistMenu(playlist: p, rename: { renaming = p }, delete: { deleting = p }) }
                }
                Button { place.newPlaylist() } label: { Label("New Playlist", systemImage: "plus") }.buttonStyle(.plain).foregroundStyle(.secondary)
                if model.composer.isPossible { Label("Describe a Playlist", systemImage: "pencil.line").lineLimit(type.isAccessibilitySize ? 2 : 1).foregroundStyle(.secondary).tag(Page.describe) }
            } header: {
                // The page with all of them.
                Button { Self.go(place, .playlists) } label: { HStack(spacing: 4) { Text("Playlists"); Image(systemName: "chevron.right").font(.caption2.weight(.bold)).opacity(0.6); Spacer(minLength: 0) }.contentShape(.rect) }
                    .buttonStyle(.plain).foregroundStyle(place.page == .playlists ? .primary : .secondary).help("All playlists")
            }
        }
        .tint(.gray).foregroundStyle(.primary)
        .safeAreaInset(edge: .bottom) { Standing() }
        .renames($renaming).deletes($deleting)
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

