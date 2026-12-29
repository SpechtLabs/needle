#if os(iOS)
import AppCore
import GameController
import OpenSubsonic
import SwiftUI

/// The field songs are typed into, wherever it stands. With a keyboard attached the arrows walk through the results.
struct LineField: View {
    var prompt: String
    var startsFocused = false
    @Environment(Place.self) private var place
    @FocusState private var isFocused: Bool
    var body: some View {
        @Bindable var place = place
        TextField(prompt, text: $place.text).focused($isFocused).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search)
            .onSubmit {
                // On glass the key says Search and puts the keyboard away; the results are tapped.
                if GCKeyboard.coalesced != nil, place.isSplit { place.enter(); isFocused = true }
            }
            .onKeyPress(.downArrow) { place.move(1); return .handled }.onKeyPress(.upArrow) { place.move(-1); return .handled }
            .onKeyPress(.escape) { if !place.escape() { place.endTyping(); isFocused = false }; return .handled }
            .onChange(of: isFocused) { if isFocused { place.isTyping = true } }
            .onChange(of: place.isTyping) { if !place.isTyping { isFocused = false } }
            .onChange(of: place.focusCalls) { isFocused = true }
            .task { if startsFocused || place.message != nil { try? await Task.sleep(for: .milliseconds(80)); isFocused = true } }
            .accessibilityIdentifier("line")
    }
}

/// The line under a playlist and the queue: the field, and what just happened.
struct TouchLine: View {
    var prompt: String
    @Environment(\.hasColumn) private var hasColumn
    @Environment(Place.self) private var place
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus").foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
            if hasColumn { Button { place.isTyping = true } label: { Text(prompt).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain) } else { LineField(prompt: prompt) }
            LineEnd()
        }
        .padding(.horizontal, 8).frame(minHeight: 54).background(Color.page)
        .overlay(alignment: .top) { Rectangle().fill(Color.hair).frame(height: 1) }.overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
    }
}

private struct LineEnd: View {
    @Environment(\.hasColumn) private var hasColumn
    @Environment(Place.self) private var place
    var body: some View {
        if let m = place.message {
            Text(m.text).small().lineLimit(2).minimumScaleFactor(0.8)
            if m.canUndo { Button("Undo") { place.undo() }.fontWeight(.semibold).buttonStyle(.plain).frame(minHeight: 44).fixedSize() }
            if !m.again.isEmpty { Button("Add Again") { place.perform(.add, m.again, evenIfIn: true) }.fontWeight(.semibold).buttonStyle(.plain).frame(minHeight: 44).fixedSize() }
        } else if place.canSuggest, !place.isSuggesting {
            if place.isSplit, !hasColumn { Text("\(place.found.count)").small().monospacedDigit() }
            Button("Suggest") { place.isTyping = hasColumn; place.suggest() }.buttonStyle(CapsuleButton())
        }
    }
}

/// Found or suggested songs. In a playlist a tap puts one in; elsewhere the button says what it does and a tap plays.
struct TouchResults: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if place.isAskingWithoutModel { note("Suggestions are off. needle can ask Apple's model on this \(Say.device), Claude with your own key, or a model you run yourself.", "Choose in Settings") { place.showsSettings = true } }
        else if case .looking = model.suggesting { VStack(alignment: .leading, spacing: 14) { Text("Looking through your library for songs that fit.").foregroundStyle(.secondary); ProgressView() }.padding(.top, 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        else if case .failed(let why) = model.suggesting { note(why, "Try Again") { place.suggest() } }
        else if place.isSplit, place.rows.isEmpty { note("No song, artist or album matches “\(place.text)”.") }
        else {
            ScrollViewReader { reader in
                List(place.rows) { r in
                    TouchResult(row: r).id(r.id).plainRow().listRowBackground(GCKeyboard.coalesced != nil && r.id == place.selected && place.isTyping ? Color.chosen : Color.clear)
                        .swipeActions(edge: .leading) { SwipeCommands(songs: [r.song]) }
                }
                .songList().scrollDismissesKeyboard(.interactively)
                .onChange(of: place.selected) { _, id in if let id, GCKeyboard.coalesced != nil { reader.scrollTo(id) } }
                .onChange(of: place.text) { if let id = place.rows.first?.id { reader.scrollTo(id, anchor: .top) } }
            }
        }
    }
    private func note(_ t: String, _ button: String? = nil, _ action: @escaping () -> Void = {}) -> some View {
        VStack(alignment: .leading, spacing: 14) { Text(t).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); if let button { Button(button, action: action).buttonStyle(CapsuleButton()) } }
            .padding(.top, 18).padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct TouchResult: View {
    var row: Place.Row
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let s = row.song, isHeard = model.preview?.song == s, list = place.playlist.flatMap { $0.isReadOnly ? nil : $0 }
        HStack(spacing: 12) {
            Button { place.listen(s) } label: {
                Cover(album: model.album(of: s)).frame(width: Fit.cover, height: Fit.cover).clipShape(.rect(cornerRadius: 3))
                    .overlay { if isHeard { Image(systemName: "stop.fill").foregroundStyle(.white).frame(width: Fit.cover, height: Fit.cover).background(.black.opacity(0.55), in: .rect(cornerRadius: 3)) } }
            }
            .buttonStyle(.plain).accessibilityLabel(isHeard ? "Stop listening" : "Listen to \(s.title)")
            Button { place.perform(list == nil ? .play : .add, [s]) } label: {
                Names(song: s, second: isHeard ? "Listening, your music waits" : "\(s.artist ?? "") · \(row.reason ?? s.album ?? "")", isNow: model.isNow(s)).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint(list == nil ? "Plays it now" : "Adds it")
            if let list {
                if let n = list.songIDs.firstIndex(of: s.id) { Text("\(n + 1)").foregroundStyle(.secondary).monospacedDigit().frame(minWidth: 40).accessibilityLabel("Already in, number \(n + 1)") }
                else { Button("Add \(s.title)", systemImage: "plus") { place.perform(.add, [s]) }.labelStyle(.iconOnly).font(.body.weight(.medium)).buttonStyle(.plain).frame(width: 44, height: 44).contentShape(.rect) }
            } else if place.fresh.contains(s.id) { Text(place.primary == .queue ? "In queue" : "Next").small().fixedSize() }
            else { Button { place.perform(place.primary, [s]) } label: { if type.isAccessibilitySize { Image(systemName: "text.badge.plus") } else { Text(place.primary == .queue ? "Add to Queue" : "Play Next") } }.buttonStyle(CapsuleButton()).fixedSize().accessibilityLabel(place.primary == .queue ? "Add to queue" : "Play next") }
        }
        .padding(.horizontal, 8).frame(minHeight: Fit.row).opacity(model.canPlay(s) ? 1 : 0.45)
        .contextMenu { Button("Play") { place.perform(.play, [s]) }; SongMenu(songs: [s]) }
    }
}

/// Which of the two the buttons in the results do.
struct VerbPicker: View {
    @Environment(Place.self) private var place
    var body: some View {
        @Bindable var place = place
        Picker("Songs you tap", selection: $place.picksQueue) { Text("Play Next").tag(false); Text("Add to Queue").tag(true) }.pickerStyle(.segmented)
    }
}

/// The message after a command, where there's no line to say it in.
struct Said: View {
    @Environment(Place.self) private var place
    var body: some View {
        if let m = place.message { HStack(spacing: 12) { Text(m.text).foregroundStyle(.secondary).lineLimit(1); if m.canUndo { Button("Undo") { place.undo() }.fontWeight(.semibold).buttonStyle(.plain) } }.font(.subheadline) }
    }
}

/// A playlist, the line under its last song, and while something is typed, the results.
struct TouchPlaylistPage: View {
    var playlist: SavedPlaylist
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.hasColumn) private var hasColumn
    @ScaledMetric(relativeTo: .body) private var row = Fit.row
    @State private var head = 120.0
    @State private var edit = EditMode.inactive
    @State private var deleting: SavedPlaylist?
    @State private var isRenaming = false
    @State private var name = ""

    var body: some View {
        // Beside the page there's a column for the results. Without one, page and results share the height.
        let isBusy = (place.isTyping || place.isSplit) && place.playlist?.id == playlist.id, splits = isBusy && !hasColumn
        GeometryReader { g in
            let room = max(0, g.size.height - (playlist.isReadOnly ? 0 : 54)), all = Double(playlist.songIDs.count) * row + (isBusy ? 0 : head) + 4
            VStack(spacing: 0) {
                PlaylistList(playlist: playlist) { if !isBusy { PlaylistHead(playlist: playlist).padding(.horizontal, 8).onGeometryChange(for: Double.self) { $0.size.height } action: { head = $0 } } }
                    .frame(height: min(all, splits ? room * (g.size.width < 500 ? 0.45 : 0.64) : room))
                if !playlist.isReadOnly { TouchLine(prompt: playlist.songIDs.isEmpty ? "Type the first song" : "Add a song") }
                if splits { TouchResults() } else { Spacer(minLength: 0) }
            }
            .animation(.easeOut(duration: 0.2), value: isBusy)
        }
        .padding(.horizontal, Fit.margin - 8).environment(\.editMode, $edit)
        .pageBar(isBusy ? (playlist.name, AppModel.sum(model.songs(playlist))) : nil) {
            if splits { Button("Done") { place.endTyping() } }
            else if edit.isEditing {
                if place.selectedCount > 0 { Button("Remove \(place.selectedCount)") { place.removeSelected() } }
                Button("Done") { edit = .inactive }
            } else {
                Menu("More", systemImage: "ellipsis") {
                    if !playlist.isReadOnly { Button("Move and Remove Songs", systemImage: "line.3.horizontal") { edit = .active }; Button("Rename…", systemImage: "pencil") { name = playlist.name; isRenaming = true } }
                    PlaylistMenu(playlist: playlist, delete: { deleting = playlist })
                }
            }
        }
        .alert("Rename playlist", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Rename") { if !name.isEmpty { model.changePlaylist(playlist.id, "Rename") { $0.name = name } } }
            Button("Cancel", role: .cancel) {}
        }
        .deletes($deleting)
    }
}

/// What plays next. The handles move songs, also from the rest into the queue.
struct TouchQueue: View {
    enum Part { case column, page, sheet }
    var part: Part
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.hasColumn) private var hasColumn

    /// What the list shows. It changes in `onMove` itself, see `Placed`.
    @State private var shown: [Row] = []
    @State private var redraws = 0
    private enum Row: Identifiable, Equatable {
        case title(String), now(Song), entry(AppCore.PlayQueue.Entry, Song), line, none
        var id: String { switch self { case .title(let t): "t" + t; case .now: "now"; case .entry(let e, _): e.id.uuidString; case .line: "line"; case .none: "none" } }
        var entry: AppCore.PlayQueue.Entry? { if case .entry(let e, _) = self { e } else { nil } }
        var isEntry: Bool { entry != nil }
    }
    private func rows() -> [Row] {
        let q = model.queue
        func all(_ e: [AppCore.PlayQueue.Entry]) -> [Row] { e.compactMap { e in model.catalogue.song(e.songID).map { .entry(e, $0) } } }
        var r: [Row] = []
        if part != .column, let s = model.currentSong { r += [.now(s)] }
        r += [.title("Queue")] + (q.added.isEmpty ? [.none] : all(q.added))
        if part != .column { r.append(.line) }
        if !q.rest.isEmpty { r += [.title("Rest of \(q.source?.title ?? "")")] + all(q.rest) }
        return r
    }

    var body: some View {
        let rows = rows(), isBusy = part != .column && (place.isTyping || place.isSplit), splits = isBusy && !hasColumn
        GeometryReader { g in
            VStack(spacing: 0) {
                ScrollViewReader { reader in
                    List {
                        ForEach((shown.isEmpty ? rows : shown).map { (at: Placed(id: $0.id, redraws: redraws), row: $0) }, id: \.at) { x in let r = x.row; view(r).plainRow().listRowBackground(Color.clear).moveDisabled(!r.isEntry).id(r.id) }
                            .onMove { from, to in withTransaction(\.disablesAnimations, true) { move(shown.isEmpty ? rows : shown, from, to); shown = self.rows() }; afterDrop { redraws += 1 } }
                            .dropDestination(for: Dragged.self) { d, _ in for x in d where x.entries.isEmpty { place.perform(.queue, model.songs(x)) } }
                    }
                    .songList().environment(\.editMode, .constant(.active))
                    .onChange(of: rows, initial: true) { shown = rows }
                    .onChange(of: place.fresh) { if let e = model.queue.added.last(where: { place.fresh.contains($0.songID) }) { Task { try? await Task.sleep(for: .milliseconds(200)); withAnimation { reader.scrollTo(e.id.uuidString) } } } }
                }
                .frame(height: splits ? (g.size.height - 54) * 0.42 : g.size.height)
                if splits { TouchLine(prompt: "Add a song to the queue"); TouchResults() }
            }
        }
        .padding(.horizontal, part == .column ? 10 : Fit.margin - 8)
        .modifier(PageOnly(isOn: part == .page, splits: splits))
    }

    @ViewBuilder private func view(_ r: Row) -> some View {
        let q = model.queue
        switch r {
        case .title(let t):
            HStack(spacing: 10) {
                Text(t == "Queue" && part != .column ? "Added by you" : t).fontWeight(.semibold).lineLimit(1); Spacer(minLength: 4)
                Text(t == "Queue" ? (q.added.isEmpty ? "" : AppModel.sum(songs(q.added))) : Say.count(q.rest.count, "song")).small().monospacedDigit()
                if t == "Queue", !q.added.isEmpty { Button("Clear") { run { await model.clearAdded() }; place.say("Queue cleared", canUndo: true) }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 36) }
            }
            .padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
        case .none: Text("Nothing queued. Play Next and Add to Queue put songs here.").small().padding(.horizontal, 8).padding(.vertical, 8)
        case .now(let s): SongLine(song: s, isNow: true)
        case .line:
            // While typing, the line stands above the results instead.
            if !(place.isTyping || place.isSplit) || hasColumn { TouchLine(prompt: "Add a song to the queue") }
        case .entry(let e, let s):
            Button { run { await model.jump(to: e.id) } } label: {
                HStack(spacing: 12) { Cover(album: model.album(of: s)).frame(width: Fit.cover, height: Fit.cover).clipShape(.rect(cornerRadius: 3)); Names(song: s).frame(maxWidth: .infinity, alignment: .leading) }
                    .padding(.horizontal, 8).frame(minHeight: Fit.row).background(e.isAdded && place.fresh.contains(s.id) ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
            }
            .buttonStyle(.plain).opacity(model.canPlay(s) ? 1 : 0.45)
            .contextMenu {
                Button("Play") { run { await model.jump(to: e.id) } }
                Button("Move to Top of Queue") { run { await model.moveInQueue([e.id], toAdded: true, before: q.added.first { $0.id != e.id }?.id) } }
                Button("Listen") { place.listen(s) }
                Divider()
                Button("Remove", systemImage: "minus.circle", role: .destructive) { remove(e) }
            }
            .accessibilityAction(named: "Remove") { remove(e) }
        }
    }
    private func remove(_ e: AppCore.PlayQueue.Entry) { run { await model.removeFromQueue([e.id]) }; place.say("Removed 1 song", canUndo: true) }
    private func songs(_ e: [AppCore.PlayQueue.Entry]) -> [Song] { e.compactMap { model.catalogue.song($0.songID) } }

    /// The list is one, with titles in between; above the title of the rest is the queue.
    private func move(_ rows: [Row], _ from: IndexSet, _ to: Int) {
        let ids = from.compactMap { rows[$0].entry?.id }, border = rows.lastIndex { if case .title(let t) = $0 { t != "Queue" } else { false } } ?? rows.count
        // Dropped on the line or the title between the two, a song belongs to the queue.
        let toAdded = to <= border
        let before = rows[min(to, rows.count)...].compactMap(\.entry).first { !ids.contains($0.id) && $0.isAdded == toAdded }?.id
        model.moveInQueueNow(ids, toAdded: toAdded, before: before)
    }
}
private struct SaveQueueButton: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var isSaving = false
    @State private var name = ""
    var body: some View {
        Button("Save as Playlist") { name = ""; isSaving = true }.disabled(model.queue.isEmpty)
            .alert("Save the queue as a playlist", isPresented: $isSaving) {
                TextField("Name", text: $name)
                Button("Save") { if !name.isEmpty { let p = model.saveQueue(as: name); place.showsPlayer = false; place.open(.playlist(p.id)) } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The song that plays and the queued ones, in this order.") }
    }
}

private struct PageOnly: ViewModifier {
    var isOn: Bool, splits: Bool
    @Environment(Place.self) private var place
    func body(content: Content) -> some View { if isOn { content.pageBar(("Queue", "")) { if splits { Button("Done") { place.endTyping() } } else { SaveQueueButton() } } } else { content } }
}

/// The queue where it isn't a column.
struct QueueSheet: View {
    @Environment(Place.self) private var place
    var body: some View {
        NavigationStack {
            TouchQueue(part: .sheet).background(Color.page).navigationTitle("Queue").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "chevron.down") { place.showsQueue = false } }
                    ToolbarItem(placement: .topBarTrailing) { if place.isTyping || place.isSplit { Button("Done") { place.endTyping() } } else { SaveQueueButton() } }
                }
        }
        .tint(.primary).environment(\.isWide, false)
    }
}

/// The search tab of a phone. The field and the switch stand where the thumb is.
struct PhoneSearch: View {
    @Environment(Place.self) private var place
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Search").headline(30).accessibilityAddTraits(.isHeader); Spacer(minLength: 8)
                if place.message != nil { Said() } else if place.isSplit { Text(Say.count(place.found.count, "song")).small() }
            }
            .padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 6)
            if place.isSplit { TouchResults() } else {
                Text("Find a song and play it next, or add it to the queue. A tap on its cover lets you listen into it.").foregroundStyle(.secondary).padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(.horizontal, Fit.margin - 8).background(Color.page).toolbarVisibility(.hidden, for: .navigationBar)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 10) {
                VerbPicker()
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); LineField(prompt: "Find a song", startsFocused: true); ClearButton() }
                    .padding(.horizontal, 14).frame(minHeight: 48).glassEffect(.regular.interactive(), in: .capsule)
            }
            .padding(.horizontal, Fit.margin).padding(.bottom, 10)
        }
    }
}

private struct ClearButton: View {
    @Environment(Place.self) private var place
    var body: some View { if !place.text.isEmpty { Button("Clear", systemImage: "xmark.circle.fill") { place.text = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.plain).frame(minWidth: 36, minHeight: 44) } }
}

/// Search as a page, on the iPad.
struct TouchSearch: View {
    @Environment(Place.self) private var place
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Search").headline(36).padding(.top, 4).padding(.bottom, 10).padding(.horizontal, 8).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); LineField(prompt: "Find a song", startsFocused: true); ClearButton() }
                .padding(.horizontal, 14).frame(minHeight: 48).background(Color.fill, in: .capsule)
            HStack { VerbPicker().frame(maxWidth: 300); Spacer(); if place.message != nil { Said() } else if place.isSplit { Text(Say.count(place.found.count, "song")).small() } }.padding(.vertical, 12)
            if place.isSplit { TouchResults() } else { Spacer() }
        }
        .padding(.horizontal, Fit.margin)
    }
}
#endif
