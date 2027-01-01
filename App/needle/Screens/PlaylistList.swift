import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// The songs of a playlist and everything that can be done with them where they stand.
struct PlaylistList<Header: View>: View {
    var playlist: SavedPlaylist
    /// Stands above the first song and scrolls away with it.
    @ViewBuilder var header: () -> Header
    /// Stands below the last song.
    var ending: AnyView?
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var selection: Set<Int> = []
    @State private var redraws = 0
    /// What others added since somebody looked. It stays marked as long as this page is open, though the server knows it was seen.
    @State private var news: Set<String> = []
    #if os(iOS)
    @Environment(\.editMode) private var editMode
    #endif

    /// By the handles a song moves in its list. If it could also be picked up for another one, iOS would take that way and count the rows wrong.
    private var isMoving: Bool {
        #if os(iOS)
        editMode?.wrappedValue.isEditing == true
        #else
        false
        #endif
    }
    private var source: QueueSource { QueueSource(.playlist, id: playlist.id, title: playlist.name) }

    var body: some View {
        let rows = rows, who = model.adders(playlist)
        // The same face in every row says nothing.
        let adders = Set(who?.map(\.user) ?? []).count > 1 ? who : nil
        ScrollViewReader { reader in
            List(selection: $selection) {
                header().listRowSeparator(.hidden).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).selectionDisabled()
                ForEach(rows, id: \.at) { row in
                    let i = row.i, s = row.song
                    Group {
                        if let s {
                            SongLine(song: s, number: i + 1, isNow: isNow(s, i, source), isFresh: place.fresh.contains(s.id), hasMenu: !isMoving, remove: model.canRemove(at: i, from: playlist) ? { remove(i) } : nil, by: adders?[i], isNew: news.contains("\(i) \(s.id)"))
                                .modifier(Pickup(isOn: !isMoving) { drag(i) })
                        } else { Text("A song that's no longer on the server").foregroundStyle(.secondary).padding(.leading, 36).frame(height: Fit.row) }
                    }
                    .plainRow().tag(i)
                    #if os(iOS)
                    .swipeActions(edge: .leading) { if let s { SwipeCommands(songs: [s]) } }
                    .swipeActions(edge: .trailing) { if model.canRemove(at: i, from: playlist) { Button("Remove", systemImage: "minus", role: .destructive) { remove(i) }.labelStyle(.iconOnly).tint(.red) } }
                    #endif
                }
                #if os(iOS)
                .onMove(perform: playlist.isReadOnly ? nil : { from, to in withTransaction(\.disablesAnimations, true) { model.moveSongs(at: from, to: to, in: playlist.id) }; selection = []; afterDrop { redraws += 1 }; place.say("Moved \(Say.count(from.count, "song"))", canUndo: true) })
                #endif
                .dropDestination(for: Dragged.self) { d, to in for x in d { drop(x, at: to) } }
                if let ending { ending.plainRow().selectionDisabled() }
            }
            .songList().pulls()
            .onChange(of: playlist.from?.fresh, initial: true) { _, new in for i in new ?? [] where playlist.songIDs.indices.contains(i) { news.insert("\(i) \(playlist.songIDs[i])") }; model.saw(playlist) }
            // The selection counts rows, and another device just moved them.
            .onChange(of: playlist.songIDs) { if !playlist.isWaiting { selection = [] } }
            .contextMenu(forSelectionType: Int.self) { menu($0, source) } primaryAction: { play($0, source) }
            #if os(macOS)
            .onDeleteCommand { removeSelected() }
            #else
            .onChange(of: place.removals) { removeSelected() }
            .onChange(of: selection) { place.selectedCount = selection.count }
            #endif
            .onChange(of: place.arrivals) {
                let f = place.fresh
                if let i = model.list(playlist.id)?.songIDs.lastIndex(where: f.contains) { go(to: i, reader) }
            }
            .onChange(of: place.isSplit || place.isTyping) { _, on in if on, !playlist.songIDs.isEmpty { go(to: playlist.songIDs.count - 1, reader) } }
        }
    }

    /// A row belongs to its song, and to which time it is if the song is in here twice. Its place must not be part of any identity,
    /// not even as `.id` for scrolling: a move would then be a delete and a move of one row, and iOS aborts.
    private var rows: [(at: Placed<String>, i: Int, song: Song?)] {
        var seen: [String: Int] = [:]
        return playlist.songIDs.enumerated().map { i, id in
            seen[id, default: 0] += 1
            return (Placed(id: "\(id) \(seen[id]!)", redraws: redraws), i, model.catalogue.song(id))
        }
    }

    private func removeSelected() {
        if !selection.isEmpty { take(out: selection.sorted()) }
    }
    /// A moment later: the list needs its new row and its new height before it can go there.
    private func go(to i: Int, _ reader: ScrollViewProxy) { Task { try? await Task.sleep(for: .milliseconds(250)); let r = rows; if r.indices.contains(i) { reader.scrollTo(r[i].at, anchor: .bottom) } } }
    private func isNow(_ s: Song, _ i: Int, _ source: QueueSource) -> Bool {
        // A song that's in here twice is only playing once.
        model.isNow(s) && model.queue.source == source && model.queue.current?.isAdded == false && playlist.songIDs[..<i].filter { $0 == s.id }.count == model.queue.played.count { $0.songID == s.id && !$0.isAdded }
    }
    private func chosen(_ i: Int) -> [Int] { selection.count > 1 && selection.contains(i) ? selection.sorted() : [i] }
    private func songs(_ places: [Int]) -> [Song] { places.compactMap { playlist.songIDs.indices.contains($0) ? model.catalogue.song(playlist.songIDs[$0]) : nil } }
    private func drag(_ i: Int) -> Dragged { let p = chosen(i); return Dragged(songs: p.map { playlist.songIDs[$0] }, playlist: playlist.id, places: p) }
    private func remove(_ i: Int) { take(out: chosen(i)) }
    /// In somebody else's playlist only what was put in from here.
    private func take(out places: [Int]) {
        let p = places.filter { model.canRemove(at: $0, from: playlist) }, owner = playlist.from?.owner.name ?? ""
        selection = []
        guard !p.isEmpty else { if playlist.from != nil { place.say("Only \(owner) can take that out") }; return }
        model.removeSongs(at: IndexSet(p), from: playlist.id)
        place.say("Removed \(Say.count(p.count, "song"))" + (p.count < places.count ? ". The others are \(owner)'s" : ""), canUndo: true)
    }
    private func drop(_ d: Dragged, at i: Int) {
        guard playlist.takesSongs, !playlist.isReadOnly || d.playlist != playlist.id else { return }
        if d.playlist == playlist.id { model.moveSongs(at: IndexSet(d.places), to: i, in: playlist.id); selection = []; place.say("Moved \(Say.count(d.places.count, "song"))", canUndo: true) }
        else { place.add(model.songs(d), to: playlist, at: i) }
    }
    private func play(_ ids: Set<Int>, _ source: QueueSource) {
        guard let i = ids.min(), let s = songs([i]).first else { return }
        // Missing songs aren't in what's played, so the place is counted without them.
        let there = playlist.songIDs[..<i].count { model.catalogue.song($0) != nil }
        run { await model.play(source, model.songs(playlist), at: there) }
        place.say("Playing \(s.title) and the rest of the playlist", canUndo: true)
    }
    @ViewBuilder private func menu(_ ids: Set<Int>, _ source: QueueSource) -> some View {
        let p = ids.sorted(), s = songs(p)
        if !p.isEmpty {
            if p.count == 1 { Button("Play from Here") { play(ids, source) } }
            let own = p.filter { model.canRemove(at: $0, from: playlist) }
            if !own.isEmpty { Button(own.count == 1 ? "Remove from Playlist" : "Remove \(own.count) Songs from Playlist") { take(out: own) } }
            Divider()
            SongMenu(songs: s)
            if !playlist.isReadOnly {
                Divider()
                Button("Move to Top") { model.moveSongs(at: IndexSet(p), to: 0, in: playlist.id) }
                Button("Move to Bottom") { model.moveSongs(at: IndexSet(p), to: playlist.songIDs.count, in: playlist.id) }
            }
        }
    }
}

struct Pickup: ViewModifier {
    var isOn: Bool
    var what: () -> Dragged
    func body(content: Content) -> some View { if isOn { content.draggable(what()) } else { content } }
}
