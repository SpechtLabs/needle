import AppCore
import Library
import OpenSubsonic
import Suggestions
import SwiftUI

// A playlist from a description: the field for it, and the draft it turns into. The draft is a playlist page like every other
// one, only that its songs arrive by themselves and its line takes sentences.

struct DescribePage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let c = model.composer
        Group {
            if let d = c.draft, !c.asksAgain { DraftPage(draft: d) }
            else if c.isPossible || c.isBusy { AskPage() }
            else { ContentUnavailableView("Not possible right now", systemImage: "pencil.line", description: Text("Your server has no model to ask, or can't reach it.")) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.page)
        // Coming back from another page, a draft is what somebody wants to see.
        .onDisappear { if c.asksAgain { c.keepDraft() } }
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
                if let t = c.trouble { ProblemNote(trouble: t, count: 0, again: send) }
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
        let back = model.composer.draft == nil ? "Cancel" : "Back to the Draft"
        #if os(macOS)
        HStack(spacing: 10) { Button("Make Playlist", action: send).buttonStyle(InkButton(isPrimary: true)).disabled(isEmpty); Button(back, action: leave).buttonStyle(InkButton()) }
        #else
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { both(isEmpty, back).fixedSize(horizontal: model.composer.draft != nil, vertical: false) }.frame(maxWidth: 480)
            VStack(spacing: 10) { both(isEmpty, back) }.frame(maxWidth: 480)
        }
        #endif
    }
    #if os(iOS)
    @ViewBuilder private func both(_ isEmpty: Bool, _ back: String) -> some View {
        Button("Make Playlist", action: send).buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: true)).disabled(isEmpty)
        if model.composer.draft != nil || !place.isPhone { Button(back, action: leave).buttonStyle(BigButton(ink: .primary, ground: .page, isPrimary: false)) }
    }
    #endif
    private func send() { model.composer.compose(model.composer.wish) }
    private func leave() { if model.composer.draft != nil { model.composer.keepDraft() } else if place.isPhone || !place.back.isEmpty { place.goBack() } else { place.open(.home) } }
}

private struct ProblemNote: View {
    var trouble: Composer.Trouble
    /// How many songs are there already.
    var count: Int
    var again: () -> Void
    var body: some View {
        let (text, canRepeat) = words
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { Text(text).fixedSize(); button(canRepeat) }
            VStack(alignment: .leading, spacing: 8) { Text(text).fixedSize(horizontal: false, vertical: true); button(canRepeat) }
        }
        .accessibilityElement(children: .contain).onAppear { AccessibilityNotification.Announcement(text).post() }
    }
    @ViewBuilder private func button(_ isOn: Bool) -> some View {
        #if os(macOS)
        if isOn { Button("Try Again", action: again).buttonStyle(QuietButton()) }
        #else
        if isOn { Button("Try Again", action: again).buttonStyle(CapsuleButton()) }
        #endif
    }
    private var words: (String, Bool) {
        if count > 0 {
            switch trouble.kind {
            case .nothing: return ("Nothing changed.", false)
            case .budget: return ("The budget for this is used up for now. The \(Say.count(count, "song")) are kept.", false)
            default: return ("It broke off at \(Say.count(count, "song")). They're kept.", true)
            }
        }
        return switch trouble.kind {
        case .away: ("The model can't be reached right now. Your words are still here.", true)
        case .budget: ("The budget for this is used up for now. Whoever runs the server can say when there's more.", false)
        case .busy: ("The server's busy with another playlist. Give it a minute.", true)
        case .refused: ("The model wouldn't take this one. Try other words.", false)
        case .large: ("Your library is too large for the model.", false)
        case .failed: ("That didn't work. Your words are still here.", true)
        case .slow: ("No answer after two minutes. Your words are still here.", true)
        case .offline: ("The server can't be reached. Your words are still here.", true)
        case .nothing: ("Nothing in your library fits that.\(trouble.lacks.isEmpty ? "" : " \(trouble.lacks)")", false)
        }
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
    private var songs: [Song] { draft.songIDs.compactMap { model.catalogue.song($0) } }
    /// The model's sentence about what it understood, or the person's own words until that's there.
    private var about: String? { draft.understood.isEmpty ? draft.turns.first.map { "“\($0.wish)”" } : draft.understood }

    var body: some View {
        let songs = songs, meta = songs.isEmpty ? "Not saved" : "\(AppModel.sum(songs)) · Not saved"
        page(songs, meta)
            .alert("Rename playlist", isPresented: $isNaming) { TextField("Name", text: $name); Button("Rename") { composer.rename(name) }; Button("Cancel", role: .cancel) {} }
            .onChange(of: composer.isBusy) { _, busy in if !busy { say() } }
    }

    #if os(macOS)
    private func page(_ songs: [Song], _ meta: String) -> some View {
        GeometryReader { g in
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Head(title: draft.title, meta: meta, isPale: draft.name.isEmpty) {
                        Button("Play", action: play).disabled(songs.isEmpty)
                        Button("Save") { place.saveDraft() }.disabled(songs.isEmpty || composer.isBusy).help("Save to your playlists (⌘S)")
                        Menu("More", systemImage: "ellipsis") { items(songs) }.menuStyle(.button).menuIndicator(.hidden).labelStyle(.iconOnly)
                    }
                    if let about { Text(about).foregroundStyle(.secondary).lineLimit(draft.understood.isEmpty ? 2 : nil).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 680, alignment: .leading).padding(.bottom, 12).contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: about) }
                }
                .onGeometryChange(for: Double.self) { $0.size.height } action: { head = $0 }
                DraftList(draft: draft, play: play) { EmptyView() } ending: { EmptyView() }
                    .frame(height: min(Double(draft.songIDs.count) * Fit.row + (songs.isEmpty ? 0 : 8), max(0, g.size.height - head - foot)))
                VStack(alignment: .leading, spacing: 0) { DraftNotes(draft: draft); ChangeLine(draft: draft, count: songs.count) }.onGeometryChange(for: Double.self) { $0.size.height } action: { foot = $0 }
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
                Hero(albums: albums, title: draft.title, meta: meta, ground: ground, isPale: draft.name.isEmpty, isReady: !songs.isEmpty, play: play, shuffle: {}, save: composer.isBusy ? nil : { place.saveDraft() }, savesInstead: true) {
                    if let about { Text(about).font(.subheadline).opacity(0.85).lineLimit(draft.understood.isEmpty ? 2 : nil).fixedSize(horizontal: false, vertical: true).contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: about) }
                }
                .padding(.bottom, 8)
            }
        } ending: { DraftNotes(draft: draft).padding(.horizontal, 8).padding(.bottom, 12) }
        .environment(\.editMode, $edit).edge(of: albums.first, $edge).animation(.easeOut(duration: 0.4), value: edge)
        .safeAreaInset(edge: .bottom, spacing: 0) { if !edit.isEditing { ChangeLine(draft: draft, count: songs.count) } }
        .modifier(HeroBar(title: draft.title, ground: ground, isOn: hasHead) {
            if edit.isEditing {
                if place.selectedCount > 0 { Button("Remove \(place.selectedCount)") { place.removeSelected() } }
                Button("Done") { edit = .inactive }
            } else {
                Menu("More", systemImage: "ellipsis") {
                    if !songs.isEmpty, !composer.isBusy { Button("Edit Songs", systemImage: "line.3.horizontal") { edit = .active }; Divider() }
                    items(songs)
                }
            }
        })
        .onChange(of: composer.isBusy) { if composer.isBusy { edit = .inactive } }
        .sensoryFeedback(.impact(weight: .light), trigger: songs.isEmpty) { _, isEmpty in !isEmpty && composer.isBusy }
        .sensoryFeedback(.success, trigger: composer.isBusy) { _, busy in !busy && composer.trouble == nil }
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
        Button("Rename…", systemImage: "pencil") { name = draft.name; isNaming = true }.disabled(composer.isBusy)
        if draft.list == nil, composer.isPossible { Button("Edit the Description", systemImage: "pencil.line") { composer.askAnew() }.disabled(composer.isBusy) }
        Divider()
        Button("Discard Draft", systemImage: "trash", role: .destructive) { place.discardDraft() }
    }
    private func play() { run { await model.play(draft.source, songs) } }
    private func say() {
        guard let d = composer.draft, let t = d.turns.last, composer.trouble == nil else { return }
        if t.isStopped { place.say("Stopped at \(Say.count(d.songIDs.count, "song"))", canUndo: !d.isFirst) } else if !d.isFirst { place.say(t.sentence, canUndo: true) }
    }
}

/// What the last change took out, and what the library doesn't have.
private struct DraftNotes: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    var body: some View {
        let busy = model.composer.isBusy, gone = busy ? [] : (draft.turns.last?.gone ?? []).compactMap { model.catalogue.song($0)?.title }
        VStack(alignment: .leading, spacing: 8) {
            if !gone.isEmpty { Text("Taken out: \(gone.prefix(3).joined(separator: ", "))\(gone.count > 3 ? " and \(gone.count - 3) more" : "").") }
            if !draft.lacks.isEmpty, !model.composer.isLeaving { Text(draft.lacks) }
            if draft.songIDs.isEmpty, !busy { Text("There are no songs in this draft.") }
        }
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 680, alignment: .leading)
        .padding(.top, gone.isEmpty && draft.lacks.isEmpty && !draft.songIDs.isEmpty ? 0 : 12).padding(.bottom, gone.isEmpty && draft.lacks.isEmpty ? 0 : 12)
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
        let c = model.composer, busy = c.isBusy, rows = rows, brought = draft.brought, isOn = model.queue.source?.id == Draft.id && model.queue.current?.isAdded == false
        ScrollViewReader { reader in
            List(selection: $selection) {
                header().id("head").listRowSeparator(.hidden).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).selectionDisabled()
                ForEach(rows, id: \.at) { row in
                    SongLine(song: row.song, number: row.i + 1, isNow: isOn && model.isNow(row.song), hasMenu: !isMoving, remove: busy ? nil : { remove(row.i) })
                        .overlay(alignment: .leading) { if brought.contains(row.song.id) { Rectangle().fill(.primary).frame(width: 2).padding(.vertical, 8).accessibilityLabel("Added just now") } }
                        .opacity(c.isLeaving ? 0.4 : 1)
                        .modifier(Pickup(isOn: !isMoving && !busy) { drag(row.i) })
                        .plainRow().tag(row.i)
                        #if os(iOS)
                        .swipeActions(edge: .leading) { SwipeCommands(songs: [row.song]) }
                        .swipeActions(edge: .trailing) { if !busy { Button("Remove", systemImage: "minus", role: .destructive) { remove(row.i) }.labelStyle(.iconOnly).tint(.red) } }
                        #endif
                }
                #if os(iOS)
                .onMove(perform: busy ? nil : { from, to in withTransaction(\.disablesAnimations, true) { c.move(from, to: to) }; selection = []; afterDrop { redraws += 1 }; place.say("Moved \(Say.count(from.count, "song"))", canUndo: true) })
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
            .onScrollPhaseChange { _, p in if p == .interacting { follows = false } }
            // On a phone the head leaves room for a song or two, so the page goes along, and then back up to what it's called.
            .onChange(of: draft.songIDs.count) { if goes, let last = self.rows.last { withAnimation(isStill ? nil : .easeOut(duration: 0.2)) { reader.scrollTo(last.at, anchor: .bottom) } } }
            #endif
            .onChange(of: busy) { _, busy in
                selection = []
                if busy { follows = true } else if follows, draft.isFirst, place.isPhone { withAnimation(isStill ? nil : .default) { reader.scrollTo("head", anchor: .top) } }
            }
        }
    }
    private var goes: Bool { follows && model.composer.isBusy && draft.isFirst && place.isPhone }

    private func start(_ i: Int) {
        let there = draft.songIDs[..<min(i, draft.songIDs.count)].count { model.catalogue.song($0) != nil }
        run { await model.play(draft.source, draft.songIDs.compactMap { model.catalogue.song($0) }, at: there) }
    }
    private func chosen(_ i: Int) -> [Int] { selection.count > 1 && selection.contains(i) ? selection.sorted() : [i] }
    private func drag(_ i: Int) -> Dragged { let p = chosen(i); return Dragged(songs: p.map { draft.songIDs[$0] }, playlist: Draft.id, places: p) }
    private func remove(_ i: Int) { take(out: chosen(i)) }
    private func removeSelected() { if !selection.isEmpty { take(out: selection.sorted()) } }
    private func take(out p: [Int]) { guard !model.composer.isBusy else { return }; model.composer.remove(at: IndexSet(p)); selection = []; place.say("Removed \(Say.count(p.count, "song"))", canUndo: true) }
    private func drop(_ d: Dragged, at i: Int) {
        guard !model.composer.isBusy else { return }
        if d.playlist == Draft.id { model.composer.move(IndexSet(d.places), to: i); place.say("Moved \(Say.count(d.places.count, "song"))", canUndo: true) }
        else { model.composer.insert(model.songs(d), at: i); place.say("Added \(Say.count(d.songs.count, "song"))", canUndo: true) }
        selection = []
    }
    @ViewBuilder private func menu(_ ids: Set<Int>) -> some View {
        let p = ids.sorted(), s = p.compactMap { draft.songIDs.indices.contains($0) ? model.catalogue.song(draft.songIDs[$0]) : nil }
        if !s.isEmpty {
            if p.count == 1 { Button("Play from Here") { start(p[0]) } }
            if !model.composer.isBusy { Button(p.count == 1 ? "Remove from Draft" : "Remove \(p.count) Songs from Draft") { take(out: p) } }
            Divider()
            SongMenu(songs: s)
        }
    }
}

/// It takes sentences, and says how far things are where they were typed.
private struct ChangeLine: View {
    var draft: Draft
    var count: Int
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    @State private var calls = 0
    @State private var isTyping = false

    var body: some View {
        @Bindable var c = model.composer
        let busy = c.isBusy, hasHint = !busy && c.isPossible && c.trouble == nil && draft.isFirst
        VStack(alignment: .leading, spacing: 0) {
            if c.isPossible || busy {
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))) {
                    HStack(spacing: 12) {
                        Image(systemName: "pencil.line").foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
                        if busy { doing } else {
                            Prose(prompt: place.message == nil || type.isAccessibilitySize ? "Change it in words" : "Change it", text: $c.change, lines: 1...4, startsFocused: startsFocused, calls: calls, name: "change", isTyping: $isTyping, send: send) { if c.change.isEmpty { place.escapeLine() } else { c.change = "" } }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    end.layoutPriority(1)
                }
                .padding(.vertical, 8).frame(minHeight: 52)
                .overlay(alignment: .top) { rule(false) }.overlay(alignment: .bottom) { rule(isTyping) }
                if let t = c.trouble, !busy { ProblemNote(trouble: t, count: count) { c.compose(t.wish) }.padding(.vertical, 12) }
                else if hasHint, Self.isMac || isTyping && c.change.isEmpty { Text("Say what's off: “three more”, “less melodic”, “make it 3 hours”, “add” and the name of a song.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10) }
            } else { Text("Changing it in words isn't possible right now.").foregroundStyle(.secondary).padding(.vertical, 14) }
        }
        #if os(iOS)
        .padding(.horizontal, Fit.side).background(Color.page)
        .onChange(of: isTyping) { place.isTyping = isTyping }
        #endif
        .onChange(of: place.focusCalls) { calls += 1 }
    }
    #if os(macOS)
    private static let isMac = true
    private var startsFocused: Bool { true }
    #else
    private static let isMac = false
    /// On glass the keyboard would cover the songs somebody wants to see.
    private var startsFocused: Bool { false }
    #endif
    private func rule(_ isOn: Bool) -> some View { Rectangle().fill(isOn ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.hair)).frame(height: 1) }
    private func send() { model.composer.compose(model.composer.change) }

    private var doing: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let c = model.composer
            Text(!draft.isFirst ? draft.turns.last?.wish ?? "" : c.phase == .writing ? count > 0 ? "\(Say.count(count, "song")) so far" : "Choosing songs" : passed < 25 ? "Reading your library" : "Still reading. \(Say.count(model.catalogue.songCount, "song")) take a moment.")
                .foregroundStyle(.secondary).monospacedDigit().lineLimit(type.isAccessibilitySize ? 4 : 2)
        }
    }
    private var passed: Int { Int((ContinuousClock.now - model.composer.since).components.seconds) }

    @ViewBuilder private var end: some View {
        let c = model.composer
        if c.isBusy {
            HStack(spacing: 12) {
                if c.phase == .reading || !draft.isFirst { TimelineView(.periodic(from: .now, by: 0.5)) { _ in Text(Say.clock(Double(passed))).foregroundStyle(.secondary).monospacedDigit() }.accessibilityHidden(true) }
                chip("Stop") { c.stop() }.keyboardShortcut(.cancelAction)
            }
        } else if !c.change.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { chip("Change", send) }
        else if let m = place.message, c.trouble == nil {
            HStack(spacing: 12) { Text(m.text).foregroundStyle(.secondary).lineLimit(type.isAccessibilitySize ? 3 : 1).fixedSize(horizontal: !type.isAccessibilitySize, vertical: false); if m.canUndo { chip("Undo") { place.undo() } } }
        }
    }
    @ViewBuilder private func chip(_ t: String, _ act: @escaping () -> Void) -> some View {
        #if os(macOS)
        Button(action: act) { if t == "Change" { Keyed(t, "↩") } else if t == "Stop" { Keyed(t, "esc") } else { Keyed(t, "⌘Z") } }.buttonStyle(QuietButton()).fixedSize()
        #else
        Button(t, action: act).buttonStyle(CapsuleButton()).fixedSize()
        #endif
    }
}

// MARK: Ways in

extension Composer {
    /// Something to open: a way to describe a playlist, or a draft that's there.
    var isOffered: Bool { isPossible || draft != nil }
    var standing: String {
        let n = draft?.songIDs.count ?? 0
        return isBusy ? n > 0 ? "\(Say.count(n, "song")) so far" : "Being written" : "Draft · \(Say.count(n, "song"))"
    }
}

/// On Home, a line that looks like the one it leads to.
struct DescribeLine: View {
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let c = model.composer
        if c.isOffered {
            Button { place.describe() } label: {
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))) {
                    HStack(spacing: 12) { Image(systemName: "pencil.line").foregroundStyle(.secondary).frame(width: 24); Text(c.draft?.title ?? "Describe a playlist").foregroundStyle(c.draft == nil ? .secondary : .primary).lineLimit(type.isAccessibilitySize ? 2 : 1) }
                    if c.draft != nil { Spacer(minLength: 8); Text(c.standing).small().monospacedDigit() }
                }
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(.rect)
                .overlay(alignment: .top) { Rectangle().fill(Color.hair).frame(height: 1) }.overlay(alignment: .bottom) { Rectangle().fill(Color.hair).frame(height: 1) }
            }
            .buttonStyle(.plain).padding(.horizontal, Fit.side).padding(.top, 20).accessibilityElement(children: .combine).accessibilityIdentifier("describe-line")
        }
    }
}

struct DraftTile: View {
    var draft: Draft
    @Environment(AppModel.self) private var model
    @Environment(Place.self) private var place
    var body: some View {
        Button { place.describe() } label: { Tile(draft.title, model.composer.standing, plays: model.queue.source?.id == Draft.id) { Mosaic(albums: model.sleeves(draft.songIDs.compactMap { model.catalogue.song($0) })) } }
            .buttonStyle(.plain).contextMenu { Button("Discard Draft", systemImage: "trash", role: .destructive) { place.discardDraft() } }
    }
}
