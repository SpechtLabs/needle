import AppCore
import OpenSubsonic
import SwiftUI

/// Tells a press on the first or last row from the press that led there. tvOS reports a move only after the focus has
/// moved, and keeps reporting while the ring is held, so a page is left only by a new press after a moment's rest.
private struct Rest<ID: Hashable> {
    private var row: ID?, since = ContinuousClock.now
    mutating func moved(to id: ID?) { row = id; since = .now }
    /// Whether this press starts on `id`. Every press counts as the end of the rest.
    mutating func pressed(on id: ID?) -> Bool {
        defer { since = .now }
        return id != nil && row == id && since.duration(to: .now) > .milliseconds(350)
    }
}

/// Below the player: the queue, then the rest of the playlist. Up from the first song, left, or Back lead to the player.
struct NextScreen: View {
    var go: (Spot) -> Void, say: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var ground: Ground?
    @FocusState private var focus: UUID?
    @State private var rest = Rest<UUID>()

    var body: some View {
        let g = (ground ?? Grounds.of(model.currentAlbum) ?? .plain).fitting(isDark: scheme == .dark), q = model.queue
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                if let s = model.currentSong {
                    Cover(album: model.currentAlbum, size: .full).frame(width: 480, height: 480).padding(.bottom, 24)
                    Text(s.title).headline(64).lineLimit(2).minimumScaleFactor(0.7)
                    Text(s.artist ?? "").font(.system(size: 32)).lineLimit(1).opacity(0.7)
                    Ticks {
                        let at = model.position(), length = s.duration ?? 0
                        VStack(spacing: 12) { Line(at: at, length: length, ink: g.ink); HStack { Text(Say.clock(at)); Spacer(); Text("-" + Say.clock(length - at)) }.font(.system(size: 27)).monospacedDigit().opacity(0.7) }
                    }
                    .padding(.top, 26)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 90).frame(width: 480).padding(.horizontal, 80).frame(maxHeight: .infinity).foregroundStyle(g.ink).background(g.color)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if q.upcoming.isEmpty {
                        Button { go(.player) } label: { Text("Nothing after this song. Back to the player").font(.system(size: 36, weight: .semibold)).padding(22) }.buttonStyle(RowButton())
                    }
                    if !q.added.isEmpty { head("Queue", q.added); rows(q.added) }
                    if !q.rest.isEmpty { head("Rest of \(q.source?.title ?? "the music")", q.rest); rows(q.rest) }
                }
                .padding(.leading, 70).padding(.trailing, 80).padding(.vertical, 66)
            }
            .focusSection()
        }
        .background(Color.page).ignoresSafeArea()
        .edge(of: model.currentAlbum, $ground)
        .defaultFocus($focus, q.upcoming.first?.id)
        .onExitCommand { go(.player) }.onPlayPauseCommand { run { await model.toggle() } }
        .onChange(of: focus, initial: true) { rest.moved(to: focus) }
        .onMoveCommand { way in
            let isFirst = rest.pressed(on: model.queue.upcoming.first?.id)
            if way == .left || way == .up && isFirst { go(.player) }
        }
    }

    private func head(_ title: String, _ e: [AppCore.PlayQueue.Entry]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(title).font(.system(size: 34, weight: .semibold)).lineLimit(1)
            Text("\(Say.count(e.count, "song")) · \(Say.length(e.reduce(0) { $0 + $1.item.song.duration }))").font(.system(size: 27)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 10)
    }
    private func rows(_ e: [AppCore.PlayQueue.Entry]) -> some View {
        ForEach(e) { x in
            if let s = model.catalogue.song(x.songID) {
                Button { run { await model.jump(to: x.id) }; go(.player) } label: { SongRow(song: s) }
                    .buttonStyle(RowButton()).focused($focus, equals: x.id)
                    .contextMenu { SongMenu(song: s, say: say); if x.isAdded { Button("Remove from Queue", systemImage: "minus.circle", role: .destructive) { run { await model.removeFromQueue([x.id]) } } } }
            }
        }
    }
}

/// Above the player: every playlist. The ways to describe one and to search come first, with what isn't saved yet between them.
struct ListsScreen: View {
    /// The playlist to begin at, by its ID on the server.
    var first: String?
    var go: (Spot) -> Void, say: (String) -> Void
    @Environment(AppModel.self) private var model
    @FocusState private var focus: String?
    @State private var rest = Rest<String>()

    @State private var talk: Talk.Call?

    private struct Item: Identifiable { var source: QueueSource; var songs: [Song]; var given: SavedPlaylist?; var id: String { source.kind.rawValue + source.id } }
    private static func row(_ d: Draft) -> String { "draft" + d.id }
    private var items: [Item] {
        let loved = model.lovedSongs
        return (loved.isEmpty ? [] : [Item(source: QueueSource(.songs, id: "favorites", title: "Favorites"), songs: loved)])
            + (model.playlists + model.theirs).map { Item(source: QueueSource(.playlist, id: $0.id, title: $0.name), songs: model.songs($0), given: $0.from == nil ? nil : $0) }.filter { !$0.songs.isEmpty }
    }

    var body: some View {
        let all = items, c = model.composer, unsaved = c.unsaved, big = all.first { $0.id == focus }, draft = unsaved.first { Self.row($0) == focus }
        HStack(alignment: .top, spacing: 100) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ways(unsaved)
                    Button { go(.search) } label: { row("Search", "Say it or type it") { Image(systemName: "magnifyingglass").font(.system(size: 54, weight: .medium)) } }
                        .buttonStyle(RowButton(corner: 22)).focused($focus, equals: "search")
                    ForEach(all) { i in
                        Button { play(i) } label: {
                            row(i.source.title, i.given.map { $0.given(news: focus == i.id ? Color(light: 0xA83A00, dark: 0xA83A00) : .needle) } ?? Text("\(Say.count(i.songs.count, "song")) · \(Say.length(i.songs.reduce(0) { $0 + ($1.duration ?? 0) }))"), isOn: i.source == model.queue.source) { Mosaic(albums: model.sleeves(i.songs)).overlay(alignment: .bottomTrailing) { if let f = i.given?.from { Face(person: f.owner, size: 46).offset(x: 10, y: 10).accessibilityHidden(true) } } }
                        }
                        .buttonStyle(RowButton(corner: 22)).focused($focus, equals: i.id)
                        .contextMenu {
                            Button("Play from the Start", systemImage: "play") { play(i) }
                            Button("Shuffle", systemImage: "shuffle") { run { await model.shuffle(i.source, i.songs) }; go(.player) }
                            Button("Add All to Queue", systemImage: "text.append") { run { await model.addToQueue(i.songs) }; say("\(Say.count(i.songs.count, "song")) added to the queue") }
                        }
                    }
                }
                .padding(.vertical, 84).padding(.leading, 94).padding(.trailing, 10)
            }
            .scrollClipDisabled().frame(width: 1120).focusSection()
            // The system would take the first row, which is the search.
            .task { let first = start(all, unsaved); try? await Task.sleep(for: .milliseconds(50)); focus = first }
            beside(big, draft, isEmpty: all.isEmpty)
            .frame(width: 580, alignment: .topLeading).padding(.top, 150)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.page).ignoresSafeArea()
        .background { Talk(call: $talk) { if let id = c.compose($0) { go(.draft(id)) } }.frame(width: 1, height: 1) }
        .animation(.easeOut(duration: 0.2), value: focus)
        .defaultFocus($focus, start(all, unsaved))
        // With nothing playing this is the top, and Back leaves needle.
        .onExitCommand(perform: model.currentSong == nil ? nil : { go(.player) }).onPlayPauseCommand { run { await model.toggle() } }
        .onChange(of: focus, initial: true) { rest.moved(to: focus) }
        .onMoveCommand { way in
            let isLast = rest.pressed(on: all.last?.id)
            if way == .down && isLast { go(.player) }
        }
    }

    @ViewBuilder private func ways(_ unsaved: [Draft]) -> some View {
        let c = model.composer
        if c.isPossible {
            Button { talk = .new } label: { row("Describe a Playlist", "Say what it’s for and how it should sound") { Image(systemName: "mic").font(.system(size: 54, weight: .medium)) } }
                .buttonStyle(RowButton(corner: 22)).focused($focus, equals: "describe")
        }
        ForEach(unsaved) { d in
            let songs = c.songs(d)
            Button { go(.draft(d.id)) } label: { row(d.label, "Not saved yet · \(c.standing(d))", isOn: d.sourceID == model.queue.source?.id) { Mosaic(albums: model.sleeves(songs)) } }
                .buttonStyle(RowButton(corner: 22)).focused($focus, equals: Self.row(d))
                .contextMenu {
                    if !songs.isEmpty { Button("Play", systemImage: "play") { run { await model.play(d.source, songs); go(.player) } } }
                    if c.canSave(d) { Button("Save", systemImage: "checkmark") { c.saveDraft(d.id); say("Saved to your playlists") } }
                    Button("Discard", systemImage: "trash", role: .destructive) { c.discard(d.id); say("Discarded") }
                }
        }
    }
    /// What the row with the focus is about.
    @ViewBuilder private func beside(_ big: Item?, _ draft: Draft?, isEmpty: Bool) -> some View {
        if let big {
            VStack(alignment: .leading, spacing: 26) {
                Mosaic(albums: model.sleeves(big.songs)).frame(width: 580, height: 580).id(big.id).transition(.opacity)
                Text("Press to play it\(big.source == model.queue.source ? " from the start" : ""). Hold for shuffle and more.\nWhat you queued stays in the queue.").font(.system(size: 28)).foregroundStyle(.secondary)
            }
        } else if let draft, !draft.songIDs.isEmpty {
            VStack(alignment: .leading, spacing: 26) {
                Mosaic(albums: model.sleeves(model.composer.songs(draft))).frame(width: 580, height: 580).id(draft.id).transition(.opacity)
                Text("Press to open it. Hold to play, save or discard it.").font(.system(size: 28)).foregroundStyle(.secondary)
            }
        } else if focus == "describe" {
            VStack(alignment: .leading, spacing: 34) {
                Text("For instance").font(.system(size: 30)).foregroundStyle(.secondary)
                ForEach(examples, id: \.self) { Text($0).font(.system(size: 40)).fixedSize(horizontal: false, vertical: true) }
            }
        } else if focus == "search", !isEmpty { Text("A song, an artist or an album, said or typed.").font(.system(size: 34)).foregroundStyle(.secondary) } else if isEmpty { Text("There are no playlists on the server yet. Make one in needle on an iPhone, iPad or Mac, or search for a song.").font(.system(size: 34)).foregroundStyle(.secondary) }
    }
    /// Where somebody came from, else what plays, else the first playlist.
    private func start(_ all: [Item], _ unsaved: [Draft]) -> String {
        if let d = unsaved.first(where: { $0.id == first }) { return Self.row(d) }
        if let i = all.first(where: { $0.source.id == first }) { return i.id }
        let on = model.queue.source
        if let d = unsaved.first(where: { $0.sourceID == on?.id }) { return Self.row(d) }
        return (all.first { $0.source == on } ?? all.first)?.id ?? (model.composer.isPossible ? "describe" : "search")
    }
    private var examples: [String] {
        ["“Something for a slow dinner. Warm voices, no ballads, two hours.”"] + (model.playlists.first { !$0.songIDs.isEmpty }.map { ["“Like \($0.name), but louder.”"] } ?? []) + ["„Zum Aufräumen. Laut und schnell, eine Stunde.“"]
    }
    private func play(_ i: Item) { if let p = i.given { model.saw(p) }; run { await model.play(i.source, i.songs); go(.player) } }

    private func row(_ name: String, _ detail: String, isOn: Bool = false, @ViewBuilder _ picture: () -> some View) -> some View { row(name, Text(detail), isOn: isOn, picture) }
    private func row(_ name: String, _ detail: Text, isOn: Bool = false, @ViewBuilder _ picture: () -> some View) -> some View {
        HStack(spacing: 34) {
            picture().frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 20) { Text(name).headline(66).lineLimit(1).minimumScaleFactor(0.6); if isOn { Image(systemName: "speaker.wave.2.fill").font(.system(size: 30)).accessibilityLabel("On now") } }
                detail.font(.system(size: 28)).lineLimit(1).quiet()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26).frame(height: 150)
    }
}

/// The system's own search page: its keyboard, dictation, and the keyboard on an iPhone nearby.
struct SearchScreen: View {
    var go: (Spot) -> Void, say: (String) -> Void
    @Environment(AppModel.self) private var model
    @State private var text = ""
    var body: some View {
        let found = text.isEmpty ? [] : Array(model.catalogue.songs(matching: text).prefix(40))
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(found) { s in
                        Button { run { await model.playNow(s); go(.player) } } label: { SongRow(song: s, detail: [s.artist, s.album].compactMap(\.self).joined(separator: " · ")) }
                            .buttonStyle(RowButton()).contextMenu { SongMenu(song: s, say: say) }
                    }
                    if found.isEmpty { Text(text.isEmpty ? "A song, an artist or an album. A press plays it now, and the playlist goes on afterwards. Hold for Play Next and Add to Queue." : "Nothing in your library is called that.").foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 900).padding(.top, 60) }
                }
                .frame(maxWidth: 1300).padding(.vertical, 30).frame(maxWidth: .infinity)
            }
            .searchable(text: $text, prompt: "Songs, artists, albums")
        }
        .background(Color.page)
        .onExitCommand { go(.lists) }.onPlayPauseCommand { run { await model.toggle() } }
    }
}
