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
            .task {
                guard startsFocused || place.message != nil else { return }
                // A sheet on its way out keeps the keyboard for a moment, so a second try follows.
                for wait in [80, 600] { try? await Task.sleep(for: .milliseconds(wait)); if !isFocused, !Task.isCancelled, !place.isSuggesting { isFocused = true } }
            }
            .accessibilityIdentifier("line")
    }
}

/// The line under a playlist and the queue: the field, and what just happened.
struct TouchLine: View {
    var prompt: String
    var startsFocused = false
    @Environment(\.hasColumn) private var hasColumn
    @Environment(Place.self) private var place
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus").foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
            if hasColumn { Button { place.isTyping = true } label: { Text(prompt).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain) } else { LineField(prompt: prompt, startsFocused: startsFocused) }
            LineEnd()
        }
        .padding(.horizontal, 8).frame(minHeight: 54).background(Color.page)
        .overlay(alignment: .top) { Rectangle().fill(Color.hair).frame(height: 1) }.overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
    }
}

private struct LineEnd: View {
    var body: some View {
        HStack(spacing: 8) {
            end
            if !place.isSplit, place.canDescribeChange, let p = place.playlist { Button("Change in Words", systemImage: "pencil.line") { place.describe(changing: p) }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).frame(width: 40, height: 44).contentShape(.rect) }
        }
        .layoutPriority(1)
    }
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.hasColumn) private var hasColumn
    @Environment(Place.self) private var place
    @ViewBuilder private var end: some View {
        if let m = place.message {
            Text(m.text).small().lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8).layoutPriority(1)
            if m.canUndo { Button("Undo") { place.undo() }.fontWeight(.semibold).buttonStyle(.plain).frame(minHeight: 44).fixedSize() }
            if let d = m.save { Button("Save") { place.saveDraft(d) }.fontWeight(.semibold).buttonStyle(.plain).frame(minHeight: 44).fixedSize() }
            if !m.again.isEmpty { Button("Add Again") { place.perform(.add, m.again, evenIfIn: true) }.fontWeight(.semibold).buttonStyle(.plain).frame(minHeight: 44).fixedSize() }
        } else if place.canSuggest, !place.isSuggesting {
            Button("Suggest") { place.isTyping = hasColumn; place.suggest() }.buttonStyle(CapsuleButton())
        }
    }
}

/// Found or suggested songs. In a playlist a tap puts one in; elsewhere the button says what it does and a tap plays.
struct TouchResults: View {
    @Environment(\.rowInset) private var inset
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        if place.isAskingWithoutModel { note("Your server has no model to ask. needle can ask Apple's model on this \(Say.device) instead.", "Choose in Settings") { place.showsSettings = true } }
        else if case .looking = model.suggesting { VStack(alignment: .leading, spacing: 14) { Text("Looking through your library for songs that fit.").foregroundStyle(.secondary); ProgressView() }.padding(.top, 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        else if case .failed(let why) = model.suggesting { note(why, "Try Again") { place.suggest() } }
        else if place.isSplit, place.rows.isEmpty { note("No song, artist or album matches “\(place.text)”.") }
        else {
            ScrollViewReader { reader in
                List {
                    if place.page == .search, !place.showsQueue, !place.isSuggesting { VStack(spacing: 0) { Places(text: place.text) }.frame(maxWidth: .infinity, minHeight: 1, alignment: .leading).id("top").plainRow() }
                    ForEach(place.rows) { r in
                    TouchResult(row: r).id(r.id).plainRow().listRowBackground(GCKeyboard.coalesced != nil && r.id == place.selected && place.isTyping ? Color.chosen : Color.clear)
                        .swipeActions(edge: .leading) { SwipeCommands(songs: [r.song]) }
                    }
                }
                .songList().scrollDismissesKeyboard(.interactively)
                .onChange(of: place.selected) { _, id in if let id, GCKeyboard.coalesced != nil { reader.scrollTo(id) } }
                .onChange(of: place.text) { if place.page == .search, !place.showsQueue { reader.scrollTo("top", anchor: .top) } else if let id = place.rows.first?.id { reader.scrollTo(id, anchor: .top) } }
            }
        }
    }
    private func note(_ t: String, _ button: String? = nil, _ action: @escaping () -> Void = {}) -> some View {
        VStack(alignment: .leading, spacing: 14) { Text(t).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); if let button { Button(button, action: action).buttonStyle(CapsuleButton()) } }
            .padding(.top, 18).padding(.horizontal, 8 + inset).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
            Button { if list == nil, !isHeard { place.perform(.play, [s]) } else { place.listen(s) } } label: {
                Thumb(album: model.album(of: s))
                    .overlay(alignment: .bottomTrailing) { if list != nil, !isHeard { Image(systemName: "play.fill").font(.system(size: 8)).foregroundStyle(.white).frame(width: 18, height: 18).background(.black.opacity(0.6), in: .circle).padding(3) } }
                    .overlay { if isHeard { Image(systemName: "stop.fill").foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.55), in: .rect(cornerRadius: 3)) } }
            }
            .buttonStyle(.plain).accessibilityHidden(list == nil && !isHeard).accessibilityLabel(isHeard ? "Stop the preview" : "Preview \(s.title)")
            Button { place.perform(list == nil ? .play : .add, [s]) } label: {
                Names(song: s, second: isHeard ? "Preview, your music waits" : "\(s.artist ?? "") · \(row.reason ?? s.album ?? "")", isNow: model.isNow(s)).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint(list == nil ? "Plays it now" : "Adds it")
            DownloadMark(state: model.presence(s))
            if let list {
                if let n = list.songIDs.firstIndex(of: s.id) { Image(systemName: "checkmark").font(.body.weight(.medium)).foregroundStyle(.secondary).frame(width: 44, height: 44).accessibilityLabel("Already in, number \(n + 1)") }
                else { Button("Add \(s.title)", systemImage: "plus") { place.perform(.add, [s]) }.labelStyle(.iconOnly).font(.body.weight(.medium)).buttonStyle(.plain).frame(width: 44, height: 44).contentShape(.rect) }
            } else if place.fresh.contains(s.id) { Text(place.primary == .queue ? "In queue" : "Next").small().fixedSize() }
            else { Button { place.perform(place.primary, [s]) } label: { if type.isAccessibilitySize { Image(systemName: "text.badge.plus") } else { Text(place.primary == .queue ? "Queue" : "Next") } }.buttonStyle(CapsuleButton()).fixedSize().accessibilityLabel(place.primary == .queue ? "Add to queue" : "Play next") }
        }
        .padding(.horizontal, 8).frame(minHeight: Fit.row).opacity(model.canPlay(s) ? 1 : 0.45)
        .contextMenu { Button("Play") { place.perform(.play, [s]) }; SongMenu(songs: [s]) }
    }
}

/// Artists and albums with that name, above the songs.
private struct Places: View {
    var text: String
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let words = Self.plain(text).split(separator: " "), fits = { (s: String) in let p = Self.plain(s).split(separator: " "); return !words.isEmpty && words.allSatisfy { w in p.contains { $0.hasPrefix(w) } } }
        let artists = model.catalogue.artists.filter { fits($0.name) }.prefix(6), albums = model.catalogue.albums.filter { fits($0.name) || fits($0.name + " " + ($0.artist ?? "")) }.prefix(12)
        if !artists.isEmpty || !albums.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(artists) { a in card(model.catalogue.albums(by: a).first, a.name, "Artist", .artist(a.id)) }
                    ForEach(albums) { a in card(a, a.name, "Album · \(a.artist ?? "")", .album(a.id)) }
                }
                .padding(.horizontal, 8)
            }
            .scrollIndicators(.hidden).padding(.top, 4).padding(.bottom, 10)
        }
    }
    private func card(_ cover: Album?, _ name: String, _ kind: String, _ page: Page) -> some View {
        Button { place.open(page) } label: {
            HStack(spacing: 10) { Thumb(album: cover); VStack(alignment: .leading, spacing: 1) { Text(name).font(.subheadline.weight(.semibold)); Text(kind).font(.footnote).foregroundStyle(.secondary) }.lineLimit(1).frame(maxWidth: 170, alignment: .leading) }
                .padding(7).padding(.trailing, 7).background(Color.fill, in: .rect(cornerRadius: 9)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
    private static func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }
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
        if let m = place.message { HStack(spacing: 12) { Text(m.text).foregroundStyle(.secondary).lineLimit(2); if m.canUndo { Button("Undo") { place.undo() }.fontWeight(.semibold).buttonStyle(.plain) } }.font(.subheadline) }
    }
}

/// What plays next. The handles move songs, also from the rest into the queue.
struct TouchQueue: View {
    enum Part { case column, page, sheet }
    var part: Part
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.hasColumn) private var hasColumn
    @Environment(\.dynamicTypeSize) private var type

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
                .frame(height: splits ? min(260, (g.size.height - 54) * 0.42) : g.size.height)
                if splits { TouchLine(prompt: "Add a song to the queue", startsFocused: true); TouchResults() }
            }
        }
        .padding(.horizontal, part == .column ? 18 : Fit.side).environment(\.rowInset, 0).frame(maxWidth: part == .column ? .infinity : 860).frame(maxWidth: .infinity)
        .modifier(PageOnly(isOn: part == .page, splits: splits))
    }

    @ViewBuilder private func view(_ r: Row) -> some View {
        let q = model.queue
        switch r {
        case .title(let t):
            HStack(spacing: 10) {
                Text(t == "Queue" && part != .column ? "Added by you" : t).fontWeight(.semibold).lineLimit(type.isAccessibilitySize ? 2 : 1); Spacer(minLength: 4)
                if !type.isAccessibilitySize { Text(t == "Queue" ? (q.added.isEmpty ? "" : AppModel.sum(songs(q.added))) : Say.count(q.rest.count, "song")).small().monospacedDigit() }
                if t == "Queue", !q.added.isEmpty { Button("Clear") { run { await model.clearAdded() }; place.say("Queue cleared", canUndo: true) }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).foregroundStyle(.secondary).frame(minHeight: 44).contentShape(.rect) }
            }
            .padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
        case .none: Text("Nothing queued. Play Next and Add to Queue put songs here.").small().padding(.horizontal, 8).padding(.vertical, 8)
        // Its dots stand above the others, which have a handle beside them.
        case .now(let s): SongLine(song: s, isNow: true, showsAlbum: false).environment(\.rowEnd, 40)
        case .line:
            // While typing, the line stands above the results instead.
            if !(place.isTyping || place.isSplit) || hasColumn { TouchLine(prompt: "Add a song to the queue") }
        case .entry(let e, let s):
            HStack(spacing: 0) {
                Button { run { await model.jump(to: e.id) } } label: {
                    HStack(spacing: 12) { Thumb(album: model.album(of: s)); Names(song: s).frame(maxWidth: .infinity, alignment: .leading); DownloadMark(state: model.presence(s)) }.padding(.leading, 8).frame(minHeight: Fit.row).contentShape(.rect)
                }
                .buttonStyle(.plain)
                // Beside the handles iOS allows neither swipes nor long presses.
                Menu {
                    Button("Play") { run { await model.jump(to: e.id) } }
                    Button("Move to Top of Queue") { run { await model.moveInQueue([e.id], toAdded: true, before: q.added.first { $0.id != e.id }?.id) } }
                    Button("Preview") { place.listen(s) }
                    Divider()
                    Button("Remove from Queue", systemImage: "minus.circle", role: .destructive) { remove(e) }
                } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 40, height: 44).contentShape(.rect) }.buttonStyle(.borderless).tint(.primary).accessibilityLabel("More for \(s.title)")
            }
            .padding(.vertical, type.isAccessibilitySize ? 6 : 0).modifier(SwipedAway { remove(e) })
            .background(e.isAdded && place.fresh.contains(s.id) ? Color.chosen : .clear, in: .rect(cornerRadius: 8)).opacity(model.canPlay(s) ? 1 : 0.45)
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

/// Beside the handles iOS has no swipes of its own, and a finger that slides over a row would count as a tap on it. To the left
/// takes the song out, to the right does nothing.
private struct SwipedAway: ViewModifier {
    var remove: () -> Void
    @State private var x = 0.0
    private static let far = 90.0
    func body(content: Content) -> some View {
        content.offset(x: x)
            .background(alignment: .trailing) {
                // Looks like the system's own, and turns red once letting go removes the song.
                if x < 0 {
                    Image(systemName: "minus").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 50, height: 50)
                        .background(x < -Self.far ? Color.red : Color(light: 0x6E6B66, dark: 0x55534F), in: .circle).scaleEffect(min(1, -x / 70)).frame(width: -x).accessibilityHidden(true)
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: x < -Self.far) { _, isFar in isFar }
            .gesture(Sideways { x = min(0, $0) } ended: { distance, speed in
                if distance < -Self.far || (distance < -40 && speed < -900) { x = 0; remove() } else { withAnimation(.easeOut(duration: 0.2)) { x = 0 } }
            })
    }
}
/// A finger that moves sideways. Up and down belongs to the list.
private struct Sideways: UIGestureRecognizerRepresentable {
    var moved: (Double) -> Void, ended: (Double, Double) -> Void
    final class Judge: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let v = (g as? UIPanGestureRecognizer)?.velocity(in: g.view) else { return false }
            return abs(v.x) > abs(v.y) * 1.5
        }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Judge { Judge() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer { let g = UIPanGestureRecognizer(); g.delegate = context.coordinator; g.maximumNumberOfTouches = 1; return g }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let d = g.translation(in: g.view).x
        switch g.state {
        case .began, .changed: moved(d)
        case .ended: ended(d, g.velocity(in: g.view).x)
        default: ended(0, 0)
        }
    }
}

private struct SaveQueueButton: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var isSaving = false
    @State private var name = ""
    var body: some View {
        Button("Save…") { name = ""; isSaving = true }.accessibilityLabel("Save as Playlist").disabled(model.queue.isEmpty)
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
            TouchQueue(part: .sheet).scrollEdgeEffectStyle(.hard, for: .top).background(Color.page).navigationTitle("Queue").navigationBarTitleDisplayMode(.inline)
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
                Text("Search").headline(38).accessibilityAddTraits(.isHeader); Spacer(minLength: 8)
                if place.message != nil { Said() } else if place.isSplit { Text(Say.count(place.found.count, "song")).small() }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
            if place.isSplit { TouchResults() } else {
                Unasked()
            }
        }
        .background(Color.page).toolbarVisibility(.hidden, for: .navigationBar)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 10) {
                VerbPicker()
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); LineField(prompt: "Songs, albums, artists", startsFocused: true); ClearButton() }
                    .padding(.horizontal, 14).frame(minHeight: 48).glassEffect(.regular.interactive(), in: .capsule)
            }
            .padding(.horizontal, Fit.side).padding(.top, 10).padding(.bottom, 10).background { Color.page.padding(.bottom, -400) }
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
            Text("Search").headline(44).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); LineField(prompt: "Songs, albums, artists", startsFocused: true); ClearButton() }
                .padding(.horizontal, 14).frame(minHeight: 48).background(Color.fill, in: .capsule)
            HStack { VerbPicker().frame(maxWidth: 300); Spacer(); if place.message != nil { Said() } else if place.isSplit { Text(Say.count(place.found.count, "song")).small() } }.padding(.vertical, 12)
            Group { if place.isSplit { TouchResults() } else { Unasked() } }.environment(\.rowInset, 0)
        }
        .padding(.horizontal, Fit.side).pageBar(nil) { EmptyView() }
    }
}

/// Before anything is typed there's music here already.
private struct Unasked: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let heard = model.recentSongs(20)
        List {
            Text(heard.isEmpty ? "New in your library" : "Heard last").headline(24).padding(.horizontal, 8).padding(.bottom, 6).plainRow().accessibilityAddTraits(.isHeader)
            ForEach(heard.isEmpty ? model.newest(20).compactMap(\.songs.first) : heard) { TouchResult(row: Place.Row(song: $0)).plainRow() }
        }
        .songList().scrollDismissesKeyboard(.immediately)
    }
}
#endif
