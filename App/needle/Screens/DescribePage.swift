import AppCore
import Library
import OpenSubsonic
import Suggestions
import SwiftUI

// A playlist from a description: the field for it, and the draft it turns into. The draft is a playlist page like every other
// one, only that its songs arrive by themselves and its line takes sentences.

/// The field for a new one, or a draft.
struct DescribePage: View {
    var id: String?
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        let c = model.composer, d = c.draft(id)
        Group {
            if id != nil, d == nil { ContentUnavailableView("This draft is gone", systemImage: "pencil.line", description: Text("It was saved or discarded.")) }
            else if let d, c.asksAgain != d.id { DraftPage(draft: d) }
            else if c.isPossible || c.isBusy { AskPage(draft: d) }
            else { ContentUnavailableView("Not possible right now", systemImage: "pencil.line", description: Text("Your server has no model to ask, or can't reach it.")) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.page)
        // Coming back from another page, a draft is what somebody wants to see.
        .onDisappear { if let id { if c.asksAgain == id { c.keepDraft() }; place.left(id) } }
        .onChange(of: c.announcement) { _, t in if !t.isEmpty { AccessibilityNotification.Announcement(t).post() } }
    }
}

/// A field for sentences. It grows with them, and Return sends.
private struct Prose: View {
    var prompt: String
    @Binding var text: String
    var lines: ClosedRange<Int>
    var startsFocused = false
    /// Goes up when it should take the keyboard.
    var calls = 0
    var name: String
    @Binding var isTyping: Bool
    var send: () -> Void, escape: () -> Void
    @FocusState private var isFocused: Bool
    var body: some View {
        TextField(prompt, text: $text, axis: .vertical).lineLimit(lines).textFieldStyle(.plain).focused($isFocused).accessibilityIdentifier(name)
            #if os(macOS)
            .onSubmit(send).onExitCommand { escape() }
            #else
            .submitLabel(.send)
            // A field with several lines takes Return as a new one.
            .onChange(of: text) { old, new in if new.count == old.count + 1, new.count(where: \.isNewline) > old.count(where: \.isNewline) { text = old; send() } }
            .onKeyPress(.escape) { escape(); isFocused = false; return .handled }
            #endif
            .onChange(of: isFocused) { isTyping = isFocused }.onDisappear { isTyping = false }.onChange(of: calls) { isFocused = true }
            .task { guard startsFocused else { return }; for wait in [80, 600] { try? await Task.sleep(for: .milliseconds(wait)); if !isFocused, !Task.isCancelled { isFocused = true } } }
    }
}

// MARK: Asking

private struct AskPage: View {
    /// The one whose description is written again.
    var draft: Draft?
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @State private var calls = 0
    @State private var isTyping = false
    #if os(iOS)
    private static let size = 38.0
    #else
    private static let size = Head<EmptyView>.size
    #endif

    private var examples: [String] {
        let last = model.history.plays.last.flatMap { model.catalogue.song($0.songID) }, list = model.recentSources.first { $0.kind == .playlist }.flatMap { s in model.playlists.first { $0.id == s.id } }
        return ["Something for cooking on a Sunday. Warm, not too fast, about an hour."]
            + (last.map { ["Like \($0.title) by \($0.artist ?? ""), but heavier and less melodic. No ballads."] } ?? [])
            + (list.map { ["Similar vibe to \($0.name), for a long drive. Like 3 hours."] } ?? [])
            + ["Zum Einschlafen. Ruhig, ohne Gesang, eine halbe Stunde."]
    }

    var body: some View {
        @Bindable var c = model.composer
        let isEmpty = c.wish.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Describe a playlist").headline(Self.size).accessibilityAddTraits(.isHeader)
                Prose(prompt: "What's it for, and what should it sound like?", text: $c.wish, lines: 3...8, startsFocused: true, calls: calls, name: "describe", isTyping: $isTyping, send: send, escape: leave).font(.title2)
                if let t = c.trouble { ProblemNote(trouble: t, again: send) }
                else if c.isBusy { Text("\(c.draft(c.writing).flatMap { $0.name.isEmpty ? nil : "“\($0.name)”" } ?? "Another playlist") is being written. This one can start right after it.").foregroundStyle(.secondary) }
                else { Text("A few sentences will do. Name a song it should be like, say what to leave out and how long.").foregroundStyle(.secondary) }
                buttons(isEmpty).padding(.vertical, 4)
                if isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("For instance").small().padding(.bottom, 4)
                        ForEach(Array(examples.enumerated()), id: \.offset) { i, x in
                            if i > 0 { Rectangle().fill(Color.hair).frame(height: 1) }
                            Button { c.wish = x; calls += 1 } label: { Text(x).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.vertical, 4).contentShape(.rect) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 10)
                }
                Text("Your words and the titles in your library go to the model your server is set up with. No sound, no files.").font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
            }
            .frame(maxWidth: 640, alignment: .leading).padding(.horizontal, Fit.side).padding(.bottom, 28).frame(maxWidth: .infinity, alignment: .leading)
            #if os(macOS)
            .padding(.top, Head<EmptyView>.top)
            #endif
        }
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively).navigationBarTitleDisplayMode(.inline).pageBar(nil) { EmptyView() }
        .onChange(of: isTyping) { place.isTyping = isTyping }.onDisappear { place.isTyping = false }
        #endif
        .onChange(of: place.focusCalls) { calls += 1 }
    }

    @ViewBuilder private func buttons(_ isEmpty: Bool) -> some View {
        let back = draft == nil ? "Cancel" : "Back to the Draft"
        #if os(macOS)
        HStack(spacing: 10) { Button(model.composer.isBusy ? "Make It Next" : "Make Playlist", action: send).buttonStyle(InkButton(isPrimary: true)).disabled(isEmpty); Button(back, action: leave).buttonStyle(InkButton()) }
        #else
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { both(isEmpty, back).fixedSize(horizontal: draft != nil, vertical: false) }.frame(maxWidth: 480)
            VStack(spacing: 10) { both(isEmpty, back) }.frame(maxWidth: 480)
        }
        #endif
    }
    #if os(iOS)
    @ViewBuilder private func both(_ isEmpty: Bool, _ back: String) -> some View {
        Button(model.composer.isBusy ? "Make It Next" : "Make Playlist", action: send).buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: true)).disabled(isEmpty)
        if draft != nil || !place.isPhone { Button(back, action: leave).buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: false)) }
    }
    #endif
    private func send() { place.compose(again: draft?.id) }
    private func leave() { if draft != nil { model.composer.keepDraft() } else if place.isPhone || !place.back.isEmpty { place.goBack() } else { place.open(.home) } }
}

/// Why a description came back.
private struct ProblemNote: View {
    var trouble: Draft.Trouble
    var again: () -> Void
    var body: some View {
        let (text, canRepeat) = words
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { Text(text).fixedSize(); button(canRepeat) }
            VStack(alignment: .leading, spacing: 8) { Text(text).fixedSize(horizontal: false, vertical: true); button(canRepeat) }
        }
        .accessibilityElement(children: .contain).onAppear { AccessibilityNotification.Announcement(text).post() }
    }
    @ViewBuilder private func button(_ isOn: Bool) -> some View { if isOn { Chip("Try Again", again) } }
    private var words: (String, Bool) {
        switch trouble.kind {
        case .away: ("The model can't be reached right now. Your words are still here.", true)
        case .budget: ("The budget for this is used up for now. Whoever runs the server can say when there's more.", false)
        case .busy: ("The server's busy with another playlist. Give it a minute.", true)
        case .refused: ("The model wouldn't take this one. Try other words.", false)
        case .large: ("Your library is too large for the model.", false)
        case .failed: ("That didn't work. Your words are still here.", true)
        case .slow: ("No answer after two minutes. Your words are still here.", true)
        case .offline: ("The server can't be reached. Your words are still here.", true)
        case .cut: ("needle was closed before the first song. Your words are still here.", true)
        case .nothing: ("Nothing in your library fits that.\(trouble.lacks.isEmpty ? "" : " \(trouble.lacks)")", false)
        }
    }
}

private struct Chip: View {
    var name: String, key: String?, act: () -> Void
    init(_ name: String, key: String? = nil, _ act: @escaping () -> Void) { self.name = name; self.key = key; self.act = act }
    var body: some View {
        #if os(macOS)
        Button(action: act) { if let key { Keyed(name, key) } else { Text(name) } }.buttonStyle(QuietButton()).fixedSize()
        #else
        Button(name, action: act).buttonStyle(CapsuleButton()).fixedSize()
        #endif
    }
}

// MARK: The draft

private struct DraftPage: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var isNaming = false
    @State private var name = ""
    @State private var head = 150.0
    @State private var foot = 90.0
    #if os(iOS)
    @State private var edge: Ground?
    @State private var edit = EditMode.inactive
    #endif

    private var composer: Composer { model.composer }
    private var isBusy: Bool { composer.writing == draft.id }
    private var isOn: Bool { model.queue.source?.id == draft.sourceID && !model.queue.isEmpty }
    private var songs: [Song] { draft.songIDs.compactMap { model.catalogue.song($0) } }
    /// The model's sentence about what it understood, or the person's own words until that's there.
    private var about: String? { draft.understood.isEmpty ? (draft.waits ?? draft.turns.first?.wish).map { "“\($0)”" } : draft.understood }

    var body: some View {
        let songs = songs, saving = model.playlists.contains { $0.id == draft.list } ? composer.isUntouched(draft) ? "No changes yet" : "Changes not saved" : "Not saved", state = draft.waits == nil ? saving : "Waits its turn", meta = songs.isEmpty ? state : "\(AppModel.sum(songs)) · \(state)"
        page(songs, meta)
            .alert("Rename playlist", isPresented: $isNaming) { TextField("Name", text: $name); Button("Rename") { composer.rename(draft.id, name) }; Button("Cancel", role: .cancel) {} }
    }

    #if os(macOS)
    private func page(_ songs: [Song], _ meta: String) -> some View {
        GeometryReader { g in
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Head(title: draft.title, meta: meta, isPale: draft.name.isEmpty) {
                        Button(isOn && model.isPlaying ? "Pause" : "Play", action: play).disabled(songs.isEmpty)
                        Button("Save") { place.saveDraft() }.disabled(songs.isEmpty || isBusy || draft.waits != nil).help("Save to your playlists (⌘S)")
                        Menu("More", systemImage: "ellipsis") { items(songs) }.menuStyle(.button).menuIndicator(.hidden).labelStyle(.iconOnly)
                    }
                    Words(about: about, draft: draft).frame(maxWidth: 680, alignment: .leading).padding(.bottom, 12)
                }
                .onGeometryChange(for: Double.self) { $0.size.height } action: { head = $0 }
                DraftList(draft: draft, play: play) { EmptyView() } ending: { EmptyView() }
                    .frame(height: min(Double(draft.songIDs.count) * Fit.row + (songs.isEmpty ? 0 : 8), max(0, g.size.height - head - foot)))
                VStack(alignment: .leading, spacing: 0) { DraftNotes(draft: draft); ChangeLine(draft: draft, songs: songs) }.onGeometryChange(for: Double.self) { $0.size.height } action: { foot = $0 }
            }
        }
        .padding(.horizontal, Fit.margin)
    }
    #else
    /// Before the first sleeve is there: the same quiet tone as the sidebar.
    private static func blank(_ s: ColorScheme) -> Ground { s == .dark ? Ground(r: 0.125, g: 0.122, b: 0.114) : Ground(r: 0.965, g: 0.961, b: 0.949) }
    private func page(_ songs: [Song], _ meta: String) -> some View {
        let albums = model.sleeves(songs), ground = (edge ?? Self.blank(scheme)).fitting(isDark: scheme == .dark), hasHead = !(edit.isEditing && place.isPhone)
        return DraftList(draft: draft, play: play) {
            if hasHead {
                Hero(albums: albums, title: draft.title, meta: meta, ground: ground, isPale: draft.name.isEmpty, isReady: !songs.isEmpty, isSmall: true, isPlaying: isOn && model.isPlaying, play: play, shuffle: {}, save: isBusy || draft.waits != nil ? nil : { place.saveDraft() }, savesInstead: true) {
                    Words(about: about, draft: draft, side: place.isPhone ? .center : .leading).font(.subheadline)
                }
                .padding(.bottom, 8)
            }
        } ending: { DraftNotes(draft: draft).padding(.horizontal, 8).padding(.bottom, 12) }
        .environment(\.editMode, $edit).edge(of: albums.first, $edge).animation(.easeOut(duration: 0.4), value: edge)
        .safeAreaInset(edge: .bottom, spacing: 0) { if !edit.isEditing { ChangeLine(draft: draft, songs: songs) } }
        .modifier(HeroBar(title: draft.title, ground: ground, isOn: hasHead) {
            if edit.isEditing {
                if place.selectedCount > 0 { Button("Remove \(place.selectedCount)") { place.removeSelected() } }
                Button("Done") { edit = .inactive }
            } else {
                Menu("More", systemImage: "ellipsis") {
                    if !songs.isEmpty, !isBusy { Button("Edit Songs", systemImage: "line.3.horizontal") { edit = .active }; Divider() }
                    items(songs)
                }
            }
        })
        .onChange(of: isBusy) { if isBusy { edit = .inactive } }
        .sensoryFeedback(.impact(weight: .light), trigger: songs.isEmpty) { _, isEmpty in !isEmpty && isBusy }
        .sensoryFeedback(.success, trigger: isBusy) { _, busy in !busy && draft.trouble == nil }
    }
    #endif

    @ViewBuilder private func items(_ songs: [Song]) -> some View {
        Group {
            Button("Shuffle", systemImage: "shuffle") { run { await model.shuffle(draft.source, songs) } }
            Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") { place.perform(.next, songs) }
            Button("Add to Queue", systemImage: "text.append") { place.perform(.queue, songs) }
        }
        .disabled(songs.isEmpty)
        Divider()
        Button("Rename…", systemImage: "pencil") { name = draft.name; isNaming = true }.disabled(isBusy)
        if draft.list == nil, !draft.turns.isEmpty, composer.isPossible { Button("Edit the Description", systemImage: "pencil.line") { composer.askAnew(draft.id) }.disabled(composer.isBusy) }
        Divider()
        Button("Discard Draft", systemImage: "trash", role: .destructive) { place.discardDraft(draft.id) }
    }
    private func play() { run { if isOn { await model.toggle() } else { await model.play(draft.source, songs) } } }
}

/// How the model read it, and what the library doesn't have.
private struct Words: View {
    var about: String?
    var draft: Draft
    var side = HorizontalAlignment.leading
    var body: some View {
        VStack(alignment: side, spacing: 4) {
            if let about { Text(about).lineLimit(draft.understood.isEmpty ? 2 : nil).contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: about) }
            if !draft.lacks.isEmpty { Text(draft.lacks).opacity(0.75) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// What the last change took out.
private struct DraftNotes: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    var body: some View {
        let busy = model.composer.writing == draft.id, gone = busy ? [] : (draft.turns.last?.gone ?? []).compactMap { model.catalogue.song($0)?.title }
        if !gone.isEmpty || draft.songIDs.isEmpty && !busy && !draft.turns.isEmpty {
            Text(gone.isEmpty ? "There are no songs in this draft." : "Taken out: \(gone.prefix(3).joined(separator: ", "))\(gone.count > 3 ? " and \(gone.count - 3) more" : "").")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 680, alignment: .leading).padding(.vertical, 12)
        }
    }
}

/// The songs, in the order they were written or moved to.
private struct DraftList<Header: View, Ending: View>: View {
    var draft: Draft
    var play: () -> Void
    @ViewBuilder var header: () -> Header
    @ViewBuilder var ending: () -> Ending
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var selection: Set<Int> = []
    @State private var redraws = 0
    /// The page goes along with the last song until somebody scrolls.
    @State private var follows = true
    #if os(iOS)
    @Environment(\.editMode) private var editMode
    #endif
    private var isMoving: Bool {
        #if os(iOS)
        editMode?.wrappedValue.isEditing == true
        #else
        false
        #endif
    }
    private var rows: [(at: Placed<String>, i: Int, song: Song)] {
        var seen: [String: Int] = [:]
        return draft.songIDs.enumerated().compactMap { i, id in
            seen[id, default: 0] += 1
            return model.catalogue.song(id).map { (Placed(id: "\(id) \(seen[id]!)", redraws: redraws), i, $0) }
        }
    }

    var body: some View {
        let c = model.composer, busy = c.writing == draft.id, rows = rows, brought = draft.brought, isOn = model.queue.source?.id == draft.sourceID && model.queue.current?.isAdded == false
        ScrollViewReader { reader in
            List(selection: $selection) {
                header().id("head").listRowSeparator(.hidden).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).selectionDisabled()
                ForEach(rows, id: \.at) { row in
                    SongLine(song: row.song, number: row.i + 1, isNow: isOn && model.isNow(row.song), hasMenu: !isMoving, remove: busy ? nil : { remove(row.i) })
                        .overlay(alignment: .leading) { if brought.contains(row.song.id) { Rectangle().fill(.primary).frame(width: 2).padding(.vertical, 8).accessibilityLabel("Added just now") } }
                        .opacity(busy && c.isLeaving ? 0.4 : 1)
                        .modifier(Pickup(isOn: !isMoving && !busy) { drag(row.i) })
                        .plainRow().tag(row.i)
                        #if os(iOS)
                        .swipeActions(edge: .leading) { SwipeCommands(songs: [row.song]) }
                        .swipeActions(edge: .trailing) { if !busy { Button("Remove", systemImage: "minus", role: .destructive) { remove(row.i) }.labelStyle(.iconOnly).tint(.red) } }
                        #endif
                }
                #if os(iOS)
                .onMove(perform: busy ? nil : { from, to in withTransaction(\.disablesAnimations, true) { c.move(from, to: to, in: draft.id) }; selection = []; afterDrop { redraws += 1 }; place.say("Moved \(Say.count(from.count, "song"))", canUndo: true) })
                #endif
                .dropDestination(for: Dragged.self) { d, to in for x in d { drop(x, at: to) } }
                ending().plainRow().selectionDisabled()
            }
            .songList().animation(busy && !isStill ? .easeOut(duration: 0.2) : nil, value: draft.songIDs)
            .contextMenu(forSelectionType: Int.self) { menu($0) } primaryAction: { ids in if let i = ids.min() { start(i) } }
            #if os(macOS)
            .onDeleteCommand { removeSelected() }
            #else
            .onChange(of: place.removals) { removeSelected() }.onChange(of: selection) { place.selectedCount = selection.count }
            .onScrollPhaseChange { _, p in if p == .interacting { follows = false; if !busy, !draft.isChanged { c.seen(draft.id) } } }
            // On a phone the head leaves room for a song or two, so the page goes along, and then back up to what it's called.
            .onChange(of: draft.songIDs.count) { if goes, let last = self.rows.last { withAnimation(isStill ? nil : .easeOut(duration: 0.2)) { reader.scrollTo(last.at, anchor: .bottom) } } }
            #endif
            .onChange(of: busy) { _, busy in
                selection = []
                if busy { follows = true } else if follows, !draft.isChanged, place.isPhone { withAnimation(isStill ? nil : .default) { reader.scrollTo("head", anchor: .top) } }
            }
        }
    }
    private var isBusy: Bool { model.composer.writing == draft.id }
    private var goes: Bool { follows && isBusy && !draft.isChanged && place.isPhone }

    private func start(_ i: Int) {
        let there = draft.songIDs[..<min(i, draft.songIDs.count)].count { model.catalogue.song($0) != nil }
        run { await model.play(draft.source, draft.songIDs.compactMap { model.catalogue.song($0) }, at: there) }
    }
    private func chosen(_ i: Int) -> [Int] { selection.count > 1 && selection.contains(i) ? selection.sorted() : [i] }
    private func drag(_ i: Int) -> Dragged { let p = chosen(i); return Dragged(songs: p.map { draft.songIDs[$0] }, playlist: draft.sourceID, places: p) }
    private func remove(_ i: Int) { take(out: chosen(i)) }
    private func removeSelected() { if !selection.isEmpty { take(out: selection.sorted()) } }
    private func take(out p: [Int]) { guard !isBusy else { return }; model.composer.remove(at: IndexSet(p), from: draft.id); selection = []; place.say("Removed \(Say.count(p.count, "song"))", canUndo: true) }
    private func drop(_ d: Dragged, at i: Int) {
        guard !isBusy else { return }
        if d.playlist == draft.sourceID { model.composer.move(IndexSet(d.places), to: i, in: draft.id); place.say("Moved \(Say.count(d.places.count, "song"))", canUndo: true) }
        else { model.composer.insert(model.songs(d), at: i, in: draft.id); place.say("Added \(Say.count(d.songs.count, "song"))", canUndo: true) }
        selection = []
    }
    @ViewBuilder private func menu(_ ids: Set<Int>) -> some View {
        let p = ids.sorted(), s = p.compactMap { draft.songIDs.indices.contains($0) ? model.catalogue.song(draft.songIDs[$0]) : nil }
        if !s.isEmpty {
            if p.count == 1 { Button("Play from Here") { start(p[0]) } }
            if !isBusy { Button(p.count == 1 ? "Remove from Draft" : "Remove \(p.count) Songs from Draft") { take(out: p) } }
            Divider()
            SongMenu(songs: s)
        }
    }
}

/// What's to say about a draft: what just happened to it, what went wrong, or what the last wish brought.
private struct News: Equatable {
    enum Way { case undo, goOn, again, start, takeBack }
    var text: String, way: Way?, isBad = false

    @MainActor init?(_ d: Draft, _ songs: [Song], _ model: AppModel, _ place: Place) {
        let c = model.composer, can = c.isPossible && !c.isBusy, n = Say.count(d.songIDs.count, "song")
        if d.waits != nil {
            let one = c.draft(c.writing).flatMap { $0.name.isEmpty ? nil : "“\($0.name)”" } ?? "the one before it"
            self.init(c.isBusy ? "Starts by itself after \(one)." : "This one hasn't started yet.", can ? .start : .takeBack); return
        }
        if let m = place.message, m.open == nil { self.init(m.text, m.canUndo ? .undo : nil); return }
        if let t = d.trouble {
            if d.isBlank {
                switch t.kind {
                case .nothing: self.init(["Nothing in your library fits that.", t.lacks].filter { !$0.isEmpty }.joined(separator: " "), nil, true)
                case .budget: self.init("The budget for this is used up for now. Your words are still here.", nil, true)
                case .refused: self.init("The model wouldn't take this one. Try other words.", nil, true)
                default: self.init("That didn't work. Your words are still here.", can ? .again : nil, true)
                }
            }
            else if t.did, t.kind == .budget { self.init("The budget for this is used up for now. The \(n) are kept.", nil, true) }
            else if t.did { self.init(d.isChanged ? "That change broke off. So far: \(d.turns.last.map { $0.sentence.isEmpty ? "nothing" : $0.sentence } ?? "nothing")." : "It broke off at \(n). They're kept.", can ? .goOn : nil, true) }
            else {
                switch t.kind {
                case .nothing: self.init(["Nothing changed.", t.lacks].filter { !$0.isEmpty }.joined(separator: " "), nil, true)
                case .budget: self.init("The budget for this is used up for now, so nothing changed. Your words are still here.", nil, true)
                case .refused: self.init("The model wouldn't take that, so nothing changed. Try other words.", nil, true)
                default: self.init("That change didn't go through. Your words are still here.", can ? .again : nil, true)
                }
            }
            return
        }
        guard let t = d.turns.last, d.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let seconds = songs.reduce(0) { $0 + ($1.duration ?? 0) }, isSeen = d.isSeen == true
        if d.isChanged {
            // Once seen it only repeats what the page shows.
            if isSeen { return nil }
            self.init([t.isStopped ? "Stopped." : t.understood, (t.sentence.isEmpty ? "Nothing changed" : t.sentence) + "."].filter { !$0.isEmpty }.joined(separator: " "), model.steps.isEmpty ? nil : .undo); return
        }
        if t.isStopped { self.init("Stopped at \(n)", can ? .goOn : nil); return }
        if let m = d.goal?.minutes, seconds < Double(m) * 60 * 0.94 { self.init("Done · \(AppModel.sum(songs)) of \(Say.length(Double(m) * 60))", can ? .goOn : nil) }
        else if let w = d.goal?.songs, songs.count < w { self.init("Done · \(songs.count) of \(Say.count(w, "song"))", can ? .goOn : nil) }
        else if isSeen { return nil }
        else if let m = d.goal?.minutes, seconds > Double(m) * 66 { self.init("Done · \(AppModel.sum(songs)), longer than the \(Say.length(Double(m) * 60)) you asked for", nil) }
        else { self.init("Done · \(AppModel.sum(songs))", nil) }
    }
    private init(_ text: String, _ way: Way?, _ isBad: Bool = false) { self.text = text; self.way = way; self.isBad = isBad }
}

/// It takes sentences. What came of the last one stands on top of it, so it's seen wherever the page is scrolled to.
private struct ChangeLine: View {
    var draft: Draft
    var songs: [Song]
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    @State private var calls = 0
    @State private var isTyping = false
    @State private var showsAll = false

    private var isBusy: Bool { model.composer.writing == draft.id }
    private var isBlank: Bool { draft.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        let c = model.composer, busy = isBusy, id = draft.id, news = busy ? nil : News(draft, songs, model, place)
        VStack(alignment: .leading, spacing: 0) {
            if let news { says(news) }
            if draft.waits != nil { rule(false) } else if c.isPossible || busy {
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))) {
                    HStack(spacing: 12) {
                        Image(systemName: "pencil.line").foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
                        if busy { doing } else {
                            Prose(prompt: "Change it in words", text: Binding { model.composer.draft(id)?.typed ?? "" } set: { model.composer.type($0, in: id) }, lines: 1...4, startsFocused: Self.isMac, calls: calls, name: "change", isTyping: $isTyping, send: send) { if isBlank { place.escapeLine() } else { c.type("", in: id) } }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    end.layoutPriority(1)
                }
                .padding(.vertical, 8).frame(minHeight: 52)
                .overlay(alignment: .top) { rule(false) }.overlay(alignment: .bottom) { rule(isTyping) }
                if busy, !draft.isChanged, songs.isEmpty { patience }
                if !busy, draft.trouble == nil, !draft.isChanged, !draft.isBlank, Self.isMac || isTyping && isBlank { Text("Say what's off: “three more”, “less melodic”, “make it 3 hours”, “add” and the name of a song.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10) }
            } else { Text("Changing it in words isn't possible right now.").foregroundStyle(.secondary).padding(.vertical, 14).overlay(alignment: .top) { rule(false) } }
        }
        #if os(iOS)
        .padding(.horizontal, Fit.side).background(Color.page)
        .onChange(of: isTyping) { place.isTyping = isTyping }
        #endif
        .onChange(of: place.focusCalls) { calls += 1 }
    }
    #if os(macOS)
    private static let isMac = true
    #else
    /// On glass the keyboard would cover the songs somebody wants to see, so it waits to be called.
    private static let isMac = false
    #endif
    private func rule(_ isOn: Bool) -> some View { Rectangle().fill(isOn ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.hair)).frame(height: 1) }
    private func send() { model.composer.change(draft.id, draft.typed) }

    private func says(_ n: News) -> some View {
        HStack(spacing: 12) {
            Text(n.text).fontWeight(n.isBad ? .semibold : .regular).foregroundStyle(n.isBad ? .primary : .secondary).monospacedDigit().lineLimit(showsAll ? nil : type.isAccessibilitySize ? 5 : 3).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect).onTapGesture { showsAll.toggle() }.accessibilityIdentifier("news")
            switch n.way {
            case .undo: Chip("Undo", key: "⌘Z") { place.undo() }
            case .goOn: Chip("Go On") { model.composer.goOn(draft.id) }
            case .again: Chip("Try Again") { model.composer.change(draft.id, isBlank ? draft.trouble?.wish ?? "" : draft.typed) }
            case .start: Chip("Start") { model.composer.start(draft.id) }
            case .takeBack: Chip("Take Back") { place.takeBack(draft.id) }
            case nil: EmptyView()
            }
        }
        .font(Self.isMac ? .body : .subheadline).padding(.vertical, 6).padding(.leading, 36).frame(minHeight: Self.isMac ? 40 : 48).overlay(alignment: .top) { rule(false) }
        .onAppear { tell(n) }.onChange(of: n) { showsAll = false; tell(n) }
    }
    private func tell(_ n: News) { if n.isBad { AccessibilityNotification.Announcement(n.text).post() } }

    /// After a few seconds: how long it took the last time, and that nobody has to wait here.
    private var patience: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let last = model.composer.took.first
            Text((last.map { "The last one took \($0 < 90 ? Say.count($0, "second") : "about \(Int((Double($0) / 60).rounded())) minutes"). " } ?? "") + "needle says when it's ready, wherever you are.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10).padding(.leading, 36)
                .opacity(passed < 3 ? 0 : 1).animation(.easeOut(duration: 0.3), value: passed < 3)
        }
    }
    private var goal: String { draft.goal?.minutes.map { " for \(Say.length(Double($0) * 60))" } ?? draft.goal?.songs.map { " for \(Say.count($0, "song"))" } ?? "" }
    private var doing: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let c = model.composer
            Text(draft.isChanged ? draft.turns.last?.wish ?? "" : c.phase == .writing ? songs.isEmpty ? "Choosing songs" : "\(Say.count(songs.count, "song")) so far\(c.isFilling ? " · finding more\(goal)" : "")" : c.phase == .choosing ? passed < 40 ? "Choosing songs" : "Still choosing songs" : passed < 25 ? "Reading your library" : "Still reading. \(Say.count(model.catalogue.songCount, "song")) take a moment.")
                .foregroundStyle(.secondary).monospacedDigit().lineLimit(type.isAccessibilitySize ? 4 : 2)
        }
    }
    private var passed: Int { Int((ContinuousClock.now - model.composer.since).components.seconds) }

    @ViewBuilder private var end: some View {
        let c = model.composer
        if isBusy {
            HStack(spacing: 12) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in Text(Say.clock(Double(passed))).foregroundStyle(.secondary).monospacedDigit() }.accessibilityHidden(true)
                Chip("Stop", key: "esc") { c.stop() }.keyboardShortcut(.cancelAction)
            }
        } else if !isBlank { Chip("Change", key: "↩", send).disabled(c.isBusy) }
    }
}

// MARK: Ways in

extension Composer {
    /// Something to open: a way to describe a playlist, or a draft that's there.
    var isOffered: Bool { isPossible || !drafts.isEmpty }
    func standing(_ d: Draft) -> String {
        let n = Say.count(d.songIDs.count, "song")
        return d.waits != nil ? "Next" : writing == d.id ? d.songIDs.isEmpty ? "Being written" : "\(n) so far" : "\(d.trouble?.did == true ? "Broke off" : "Draft") · \(n)"
    }
}

/// On Home: the drafts that were begun last, and the way to a new one. They look like the line they lead to.
struct DescribeLine: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let c = model.composer, drafts = c.drafts.prefix(2)
        if c.isOffered {
            VStack(spacing: 0) {
                Rectangle().fill(Color.hair).frame(height: 1)
                ForEach(drafts) { d in line("pencil.line", d.label, c.standing(d)) { place.open(.draft(d.id)) } }
                if c.isPossible { line(drafts.isEmpty ? "pencil.line" : "plus", "Describe a playlist", nil) { place.describe() }.accessibilityIdentifier("describe-line") }
            }
            .padding(.horizontal, Fit.side).padding(.top, 20)
        }
    }
    private func line(_ symbol: String, _ name: String, _ standing: String?, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))) {
                HStack(spacing: 12) { Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 24); Text(name).foregroundStyle(standing == nil ? .secondary : .primary).lineLimit(type.isAccessibilitySize ? 2 : 1) }
                if let standing { Spacer(minLength: 8); Text(standing).small().monospacedDigit() }
            }
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(.rect)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

struct DraftTile: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        Button { place.open(.draft(draft.id)) } label: { Tile(draft.label, model.composer.standing(draft), plays: model.queue.source?.id == draft.sourceID) { Mosaic(albums: model.sleeves(draft.songIDs.compactMap { model.catalogue.song($0) })) } }
            .buttonStyle(.plain).contextMenu { Button("Discard Draft", systemImage: "trash", role: .destructive) { place.discardDraft(draft.id) } }
    }
}
