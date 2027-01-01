#if os(macOS)
import AppCore
import Library
import OpenSubsonic
import SwiftUI

/// A playlist has the page to itself. While something is searched it keeps two thirds of it.
struct PlaylistPage: View {
    var playlist: SavedPlaylist
    @Environment(Place.self) private var place
    @State private var head = 130.0

    var body: some View {
        GeometryReader { g in
            let room = max(0, g.size.height - head - (playlist.takesSongs ? Line.height : 0)), all = Double(max(1, playlist.songIDs.count)) * Fit.row + 8
            VStack(alignment: .leading, spacing: 0) {
                PlaylistHead(playlist: playlist).onGeometryChange(for: Double.self) { $0.size.height } action: { head = $0 }
                Group {
                    if playlist.songIDs.isEmpty { EmptyNote() } else { PlaylistList(playlist: playlist) { EmptyView() } }
                }
                .frame(height: min(all, place.isSplit ? (room * 2 / 3).rounded() : room))
                if playlist.takesSongs { Line(prompt: playlist.from.map { "Add a song, and \($0.owner.name) gets it too" } ?? "Add a song") }
                if place.isSplit { Results() }
            }
            .animation(.easeOut(duration: 0.2), value: place.isSplit)
        }
        .padding(.horizontal, Fit.margin)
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
            let room = max(0, g.size.height - head - Line.height), top = Double(q.added.count) * Fit.row + Fit.row + 76
            VStack(alignment: .leading, spacing: 0) {
                Head(title: "Queue", meta: meta.isEmpty ? "Nothing queued" : meta) {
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
                    title(isSmall ? "Queue" : "Added by you", q.added.isEmpty ? "" : AppModel.sum(songs(q.added)), clear: isSmall && !q.added.isEmpty)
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
                    if e.count == 1, let s = songs(e).first { Button("Preview") { place.listen(s) }; if let a = model.album(of: s) { Button("Go to Album") { place.open(.album(a.id)) } } }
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
            DownloadMark(state: model.presence(song))
            if isHovered { Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing) } else { Text(Say.clock(song.duration ?? 0)).small().monospacedDigit().frame(width: 40, alignment: .trailing) }
        }
        .padding(.horizontal, 8).frame(height: 46).background(isFresh ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        .opacity(model.canPlay(song) ? 1 : 0.45).onHover { isHovered = $0 }.accessibilityElement(children: .combine)
    }
}

#endif
