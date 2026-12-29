#if os(macOS)
import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// A playlist has the page to itself. While something is searched it keeps two thirds of it.
struct PlaylistPage: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var selection: Set<Int> = []
    @State private var head = 130.0

    var body: some View {
        let songs = playlist.songIDs.map { model.catalogue.song($0) }, there = songs.compactMap(\.self), source = QueueSource(.playlist, id: playlist.id, title: playlist.name)
        GeometryReader { g in
            let room = max(0, g.size.height - head - (playlist.isReadOnly ? 0 : Line.height)), all = Double(max(1, songs.count)) * SongLine.height + 8
            VStack(alignment: .leading, spacing: 0) {
                Head(title: playlist.name, meta: AppModel.sum(there) + (playlist.isReadOnly ? " · Can't be changed here" : "")) {
                    Button("Play") { run { await model.play(source, there) } }.disabled(there.isEmpty)
                    Button("Shuffle") { run { await model.shuffle(source, there) } }.disabled(there.isEmpty)
                }
                .onGeometryChange(for: Double.self) { $0.size.height } action: { head = $0 }
                list(songs, source).frame(height: min(all, place.isSplit ? (room * 2 / 3).rounded() : room))
                if !playlist.isReadOnly { Line(prompt: "Add a song") }
                if place.isSplit { Results() }
            }
            .animation(.easeOut(duration: 0.2), value: place.isSplit)
        }
        .padding(.horizontal, 28)
    }

    @ViewBuilder private func list(_ songs: [Song?], _ source: QueueSource) -> some View {
        if songs.isEmpty { Text("Empty. Songs you add stand here, in the order you add them.").foregroundStyle(.secondary).padding(.leading, 36).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) } else {
            ScrollViewReader { reader in
                List(selection: $selection) {
                    ForEach(Array(songs.enumerated()), id: \.offset) { i, s in
                        Group {
                            if let s {
                                SongLine(song: s, number: i + 1, isNow: isNow(s, i, source), isFresh: place.fresh.contains(s.id), remove: playlist.isReadOnly ? nil : { remove(i) })
                                    .draggable(drag(i))
                            } else { Text("A song that's no longer on the server").foregroundStyle(.secondary).padding(.leading, 36).frame(height: SongLine.height) }
                        }
                        .plainRow().id(i)
                    }
                    .dropDestination(for: Dragged.self) { d, to in for x in d { drop(x, at: to) } }
                }
                .songList()
                .contextMenu(forSelectionType: Int.self) { menu($0, source) } primaryAction: { play($0, source) }
                .onDeleteCommand { model.removeSongs(at: IndexSet(selection), from: playlist.id); place.say("Removed \(Say.count(selection.count, "song"))", canUndo: true); selection = [] }
                .onChange(of: place.fresh) { _, f in
                    if let i = model.playlists.first(where: { $0.id == playlist.id })?.songIDs.lastIndex(where: f.contains) { go(to: i, reader) }
                }
                .onChange(of: place.isSplit) { _, on in if on, !playlist.songIDs.isEmpty { go(to: playlist.songIDs.count - 1, reader) } }
            }
        }
    }

    /// A moment later: the list needs its new row and its new height before it can go there.
    private func go(to i: Int, _ reader: ScrollViewProxy) { Task { try? await Task.sleep(for: .milliseconds(250)); reader.scrollTo(i, anchor: .bottom) } }
    private func isNow(_ s: Song, _ i: Int, _ source: QueueSource) -> Bool {
        // A song that's in here twice is only playing once.
        model.isNow(s) && model.queue.source == source && model.queue.current?.isAdded == false && playlist.songIDs[..<i].filter { $0 == s.id }.count == model.queue.played.count { $0.songID == s.id && !$0.isAdded }
    }
    private func chosen(_ i: Int) -> [Int] { selection.count > 1 && selection.contains(i) ? selection.sorted() : [i] }
    private func songs(_ places: [Int]) -> [Song] { places.compactMap { playlist.songIDs.indices.contains($0) ? model.catalogue.song(playlist.songIDs[$0]) : nil } }
    private func drag(_ i: Int) -> Dragged { let p = chosen(i); return Dragged(songs: p.map { playlist.songIDs[$0] }, playlist: playlist.id, places: p) }
    private func remove(_ i: Int) { let p = chosen(i); model.removeSongs(at: IndexSet(p), from: playlist.id); selection = []; place.say("Removed \(Say.count(p.count, "song"))", canUndo: true) }
    private func drop(_ d: Dragged, at i: Int) {
        guard !playlist.isReadOnly else { return }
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
            SongMenu(songs: s)
            if !playlist.isReadOnly {
                Divider()
                Button("Move to Top") { model.moveSongs(at: IndexSet(p), to: 0, in: playlist.id) }
                Button("Move to Bottom") { model.moveSongs(at: IndexSet(p), to: playlist.songIDs.count, in: playlist.id) }
                Divider()
                Button(p.count == 1 ? "Remove from Playlist" : "Remove \(p.count) Songs from Playlist") { model.removeSongs(at: IndexSet(p), from: playlist.id); selection = []; place.say("Removed \(Say.count(p.count, "song"))", canUndo: true) }
            }
        }
    }
}

/// One song in a list, with its place, its album and its length.
struct SongLine: View {
    var song: Song
    var number: Int?
    var isNow = false
    var isFresh = false
    var showsAlbum = true
    var showsCover = true
    var remove: (() -> Void)?
    static let height = 52.0
    @Environment(AppModel.self) private var model
    @Environment(\.isWide) private var isWide
    @State private var isHovered = false
    var body: some View {
        HStack(spacing: 12) {
            if let number { Text("\(number)").font(.callout).monospacedDigit().foregroundStyle(.tertiary).frame(width: 24, alignment: .trailing) }
            if showsCover { Cover(album: model.album(of: song)).frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 3)) }
            // An album says once whose it is; only guests are named again.
            Names(song: song, second: !showsCover && song.artist == model.album(of: song)?.artist ? "" : nil, isNow: isNow).frame(maxWidth: .infinity, alignment: .leading)
            if showsAlbum, isWide { Text(song.album ?? "").foregroundStyle(.secondary).lineLimit(1).frame(width: 200, alignment: .leading) }
            Group {
                if isHovered, let remove { Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain).help("Remove") } else { Text(Say.clock(song.duration ?? 0)).monospacedDigit() }
            }
            .foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 8).frame(height: Self.height).background(isFresh ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        .opacity(model.canPlay(song) ? 1 : 0.45).onHover { isHovered = $0 }.help(song.title.count > 60 ? song.title : "")
        .accessibilityElement(children: .combine)
    }
}

extension EnvironmentValues {
    /// The page has room for a column more than the song needs.
    @Entry var isWide = true
}

extension View {
    func plainRow() -> some View { listRowSeparator(.hidden).listRowInsets(EdgeInsets()) }
    func songList() -> some View { listStyle(.plain).scrollContentBackground(.hidden).environment(\.defaultMinListRowHeight, 1).scrollIndicators(.automatic).padding(.horizontal, -8) }
}

struct NewPlaylistPage: View {
    @Environment(Place.self) private var place
    @State private var name = ""
    @FocusState private var isFocused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name this playlist", text: $name).textFieldStyle(.plain).headline(42).focused($isFocused).onSubmit { place.name(name) }.onExitCommand { place.name("") }
            Text("Return keeps the name. Then you type songs into it.").foregroundStyle(.secondary)
        }
        .padding(.top, 44).padding(.horizontal, 28).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { isFocused = true }
    }
}

struct SearchPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Search").headline(24).padding(.top, 44).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            Line(prompt: "Find a song", symbol: "magnifyingglass")
            if place.isSplit { Results() } else {
                Text("Return plays a song next, ⇧Return adds it to the queue. A double click plays it now, and the queue waits.").foregroundStyle(.secondary).padding(.top, 20).padding(.leading, 36)
                Spacer()
            }
        }
        .padding(.horizontal, 28)
    }
}

struct UpNextPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var isSaving = false
    @State private var name = ""
    @State private var head = 130.0
    var body: some View {
        let q = model.queue, rest = q.rest.count, meta = [q.added.isEmpty ? nil : "\(Say.count(q.added.count, "song")) queued", rest > 0 ? "\(rest) from \(q.source?.title ?? "")" : nil].compactMap(\.self).joined(separator: ", then ")
        GeometryReader { g in
            let room = max(0, g.size.height - head - Line.height), top = Double(q.added.count) * SongLine.height + SongLine.height + 76
            VStack(alignment: .leading, spacing: 0) {
                Head(title: "Up next", meta: meta.isEmpty ? "Nothing queued" : meta) {
                    Button("Save as Playlist…") { name = ""; isSaving = true }.disabled(q.isEmpty)
                    Button("Clear Queue") { run { await model.clearAdded() }; place.say("Queue cleared", canUndo: true) }.disabled(q.added.isEmpty)
                }
                .onGeometryChange(for: Double.self) { $0.size.height } action: { head = $0 }
                QueueList(part: .top).frame(height: min(top, room * (place.isSplit || rest == 0 ? 2 / 3 : 0.55)))
                Line(prompt: "Add a song to the queue")
                if place.isSplit { Results() } else if rest > 0 { QueueList(part: .rest) }
            }
        }
        .padding(.horizontal, 28)
        .alert("Save the queue as a playlist", isPresented: $isSaving) {
            TextField("Name", text: $name)
            Button("Save") { if !name.isEmpty { place.open(.playlist(model.saveQueue(as: name).id)) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The song that plays and the queued ones, in this order.") }
    }
}

/// What plays next. Songs can be moved within the queue, and from the rest into it.
struct QueueList: View {
    enum Part { case all, top, rest }
    var part = Part.all
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var selection: Set<UUID> = []

    var body: some View {
        let q = model.queue, isSmall = part == .all
        ScrollViewReader { reader in
            List(selection: $selection) {
                if part == .top, let c = q.current { title("Playing"); line(c, false).plainRow() }
                if part != .rest {
                    title("Queue", q.added.isEmpty ? "" : AppModel.sum(songs(q.added)), clear: isSmall && !q.added.isEmpty)
                    if q.added.isEmpty { Text("Nothing queued. Play Next and Add to Queue put songs here.").small().padding(.horizontal, 8).padding(.vertical, 6).plainRow().dropDestination(for: Dragged.self) { d, _ in d.forEach { drop($0, true, 0) }; return true } }
                    ForEach(q.added) { line($0, true).draggable(drag($0)).plainRow() }.dropDestination(for: Dragged.self) { d, i in d.forEach { drop($0, true, i) } }
                }
                if part != .top, !q.rest.isEmpty {
                    title("Rest of \(q.source?.title ?? "")", AppModel.sum(songs(q.rest)))
                    ForEach(q.rest) { line($0, true).draggable(drag($0)).plainRow() }.dropDestination(for: Dragged.self) { d, i in d.forEach { drop($0, false, i) } }
                }
            }
            .songList()
            .contextMenu(forSelectionType: UUID.self) { ids in
                let e = q.upcoming.filter { ids.contains($0.id) }
                if !e.isEmpty {
                    if e.count == 1 { Button("Play") { run { await model.jump(to: e[0].id) } } }
                    Button("Move to Top of Queue") { run { await model.moveInQueue(e.map(\.id), toAdded: true, before: q.added.first { !ids.contains($0.id) }?.id) } }
                    if e.count == 1, let s = songs(e).first { Button("Listen") { place.listen(s) }; if let a = model.album(of: s) { Button("Go to Album") { place.open(.album(a.id)) } } }
                    Divider()
                    Button("Remove") { remove(ids) }
                }
            } primaryAction: { ids in if let id = ids.first { run { await model.jump(to: id) } } }
            .onDeleteCommand { remove(selection) }
            .onChange(of: place.fresh) { if let e = q.added.first(where: { place.fresh.contains($0.songID) }) { withAnimation { reader.scrollTo(e.id) } } }
        }
    }

    @ViewBuilder private func line(_ e: AppCore.PlayQueue.Entry, _ canGo: Bool) -> some View {
        if let s = model.catalogue.song(e.songID) {
            if part == .all { SmallLine(song: s, isFresh: e.isAdded && place.fresh.contains(s.id)) { remove([e.id]) } }
            else { SongLine(song: s, isNow: !canGo, isFresh: e.isAdded && place.fresh.contains(s.id), remove: canGo ? { remove([e.id]) } : nil) }
        }
    }
    private func title(_ t: String, _ sum: String = "", clear: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(t).fontWeight(.semibold).lineLimit(1); Spacer(minLength: 4); Text(sum).small().monospacedDigit().lineLimit(1).layoutPriority(1)
            if clear { Button("Clear") { run { await model.clearAdded() } }.buttonStyle(.plain).small() }
        }
        .padding(.horizontal, 8).padding(.top, 12).padding(.bottom, 4).selectionDisabled().plainRow().accessibilityAddTraits(.isHeader)
    }
    private func songs(_ e: [AppCore.PlayQueue.Entry]) -> [Song] { e.compactMap { model.catalogue.song($0.songID) } }
    private func remove(_ ids: Set<UUID>) { let all = selection.isSuperset(of: ids) && selection.count > 1 ? selection : ids; selection = []; run { await model.removeFromQueue(all) }; place.say("Removed \(Say.count(all.count, "song"))", canUndo: true) }
    private func drag(_ e: AppCore.PlayQueue.Entry) -> Dragged {
        let all = selection.contains(e.id) && selection.count > 1 ? model.queue.upcoming.filter { selection.contains($0.id) } : [e]
        return Dragged(songs: all.map(\.songID), entries: all.map(\.id))
    }
    private func drop(_ d: Dragged, _ toAdded: Bool, _ i: Int) {
        let group = toAdded ? model.queue.added : model.queue.rest, before = group[min(i, group.count)...].first { !d.entries.contains($0.id) }?.id
        if !d.entries.isEmpty { run { await model.moveInQueue(d.entries, toAdded: toAdded, before: before) } }
        // Songs from elsewhere belong to the queue; the rest is the playlist's own.
        else if toAdded { let s = model.songs(d); run { await model.addToQueue(s); let new = model.queue.added.suffix(s.count).map(\.id); if let before { await model.moveInQueue(new, toAdded: true, before: before) } } }
        else { place.perform(.queue, model.songs(d)) }
    }
}

private struct SmallLine: View {
    var song: Song, isFresh: Bool
    var remove: () -> Void
    @Environment(AppModel.self) private var model
    @State private var isHovered = false
    var body: some View {
        HStack(spacing: 10) {
            Cover(album: model.album(of: song)).frame(width: 36, height: 36).clipShape(.rect(cornerRadius: 3))
            Names(song: song).frame(maxWidth: .infinity, alignment: .leading)
            if isHovered { Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing) } else { Text(Say.clock(song.duration ?? 0)).small().monospacedDigit().frame(width: 40, alignment: .trailing) }
        }
        .padding(.horizontal, 8).frame(height: 46).background(isFresh ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        .opacity(model.canPlay(song) ? 1 : 0.45).onHover { isHovered = $0 }.accessibilityElement(children: .combine)
    }
}

/// The song that plays, and under it what comes next.
struct PlayingColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View { VStack(spacing: 0) { playing; if model.queue.isEmpty || place.page == .upNext { Spacer(minLength: 0) } else { QueueList().padding(.horizontal, 18) } } }

    private var playing: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let s = model.currentSong {
                HStack(spacing: 14) {
                    Cover(album: model.currentAlbum, size: .full).frame(width: 120, height: 120).clipShape(.rect(cornerRadius: 5))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title).headline(20).lineLimit(3).help(s.title)
                        Button(s.artist ?? "") { if let id = model.artistID(s) { place.open(.artist(id)) } }.buttonStyle(.plain).foregroundStyle(.secondary).lineLimit(2)
                        from.font(.callout).foregroundStyle(.secondary)
                    }
                }
                .contextMenu { SongMenu(songs: [s]) }.draggable(Dragged(songs: [s.id]))
                SeekBar().padding(.top, 12)
                HStack { Transport(); Spacer(); into(s) }.padding(.top, 4)
                if let p = model.soundPath { Text(p.line + (p.isCopyChanged ? "" : ", as it is on the server")).font(.callout).foregroundStyle(.secondary).padding(.top, 8).help(p.steps.map { "\($0.title): \($0.text)" + ($0.note.map { ". \($0)" } ?? "") }.joined(separator: "\n")) }
            } else {
                Text("Nothing is playing").headline(20)
                Text("Pick a playlist, or look up a song.").foregroundStyle(.secondary).padding(.top, 4)
            }
        }
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
    }

    @ViewBuilder private var from: some View {
        if model.preview != nil { Text("Paused while you listen") } else if let s = model.queue.source {
            Button(model.queue.current?.isAdded == true ? "then back to \(s.title)" : "from \(s.title)") {
                switch s.kind { case .playlist: place.open(.playlist(s.id)); case .album: place.open(.album(s.id)); case .artist: place.open(.artist(s.id)); case .songs: break }
            }
            .buttonStyle(.plain).lineLimit(2)
        }
    }
    /// The song that's heard into the open playlist, or into any.
    @ViewBuilder private func into(_ s: Song) -> some View {
        if let p = place.playlist, !p.isReadOnly {
            if let n = p.songIDs.firstIndex(of: s.id) { Text("Number \(n + 1) in this list").small() } else { Button("Add to \(p.name)") { place.perform(.add, [s]) }.buttonStyle(.plain).foregroundStyle(.secondary).lineLimit(1) }
        } else {
            Menu("Add to Playlist") { ForEach(model.playlists.filter { !$0.isReadOnly }) { p in Button(p.name) { place.add([s], to: p) } } }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary).disabled(model.playlists.isEmpty)
        }
    }
}
#endif
