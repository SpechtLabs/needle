import AppCore
import OpenSubsonic
import Suggestions
import SwiftUI

enum Page: Hashable { case home, favorites, playlists, nowPlaying, search, upNext, songs, albums, artists, downloaded, describe, draft(String), playlist(String), album(String), artist(String) }

/// What can be done with a found song. In a playlist Return adds it, elsewhere it plays next.
enum Verb { case add, next, queue, play }

/// Where somebody is in the app, and the line they type songs into.
@Observable final class Place {
    /// `open` is a page with what it's about.
    struct Message: Equatable { var text: String; var canUndo = false; var again: [Song] = []; var open: Page?; var save: String? }
    struct Row: Identifiable, Equatable { var song: Song; var reason: String?; var id: String { song.id } }

    /// The four stacks of pages on a phone. Wider devices have one page and a way back.
    enum Tab: Hashable { case home, playlists, library, search }

    @ObservationIgnored weak var model: AppModel? { didSet { model?.composer.onEnd = { [weak self] in self?.ended($0) } } }
    private(set) var page = Page.home
    /// The player fills the window or the screen, above every page.
    var showsPlayer = false {
        didSet {
            guard showsPlayer != oldValue else { return }
            // Emptied when it opens and not when it closes, or the player would flash up on the way out.
            if showsPlayer { endTyping(); playerPath = [] }
            follow()
        }
    }
    /// On a phone the player has pages of its own: an album opened from it lies on it, and the way back leads to it.
    var playerPath: [Page] = [] { didSet { follow() } }
    /// The queue as a sheet, where there's no column for it.
    var showsQueue = false { didSet { if showsQueue != oldValue { clear() } } }
    var showsSettings = false
    /// The bar with the paused song was put away. It's back as soon as something plays.
    var isAway = UserDefaults.standard.bool(forKey: "barIsAway") { didSet { if isAway != oldValue { UserDefaults.standard.set(isAway, forKey: "barIsAway") } } }
    /// The other device somebody didn't want to control, until it stops.
    var ignored: String?
    /// The sheet about sharing a playlist, and about letting go of one that somebody shared.
    enum Sharing: Equatable { case share(String), leave(String); var id: String { switch self { case .share(let id), .leave(let id): id } } }
    var sharing: Sharing?
    var showsSidebar = true
    /// The player took the whole screen by itself, so it gives it back.
    var filledScreen = false
    /// The line has the keyboard. Only touch devices make room for that.
    var isTyping = false
    /// On a touch device, whether a found song plays next or goes to the end of the queue.
    var picksQueue = false
    /// Goes up when the selected songs of the open playlist should go.
    private(set) var removals = 0
    var selectedCount = 0

    var isPhone = false { didSet { if isPhone != oldValue { rearrange() } } }
    var tab = Tab.home { didSet { if tab != oldValue { follow() } } }
    var paths: [Tab: [Page]] = [:] { didSet { follow() } }
    private(set) var back: [Page] = []
    /// The page asks for the name of a new playlist.
    private(set) var isNaming = false

    var text = "" { didSet { if text != oldValue { typed() } } }
    private(set) var found: [Song] = []
    /// The row the keys work on, and more rows if several were picked.
    var selected: String?
    var picked: Set<String> = []
    private(set) var message: Message? { didSet { fade() } }
    /// Rows that just arrived somewhere, for a moment.
    private(set) var fresh: Set<String> = []
    /// Goes up when songs came into a playlist, which then shows them.
    private(set) var arrivals = 0
    /// Goes up when the line should take the keyboard.
    private(set) var focusCalls = 0
    private(set) var isAskingWithoutModel = false
    @ObservationIgnored private var fading: Task<Void, Never>?

    // MARK: The bar with the song

    var hasBar: Bool {
        guard let m = model else { return false }
        if m.preview != nil || m.isPlaying { return true }
        if let d = m.elsewhere, d.id != ignored { return true }
        return !isAway && (m.currentSong != nil || m.controlled != nil || !m.devices.isEmpty)
    }
    var canPutAway: Bool { model.map { !$0.isPlaying && $0.preview == nil } ?? false }
    private static let away = "Put away, and kept on Home"
    func putAway() {
        // It may say what plays elsewhere, and then that's what goes.
        if let d = model?.elsewhere, d.id != ignored { withAnimation(.snappy) { ignored = d.id }; return }
        withAnimation(.snappy) { isAway = true }; message = Message(text: Self.away, canUndo: true)
    }

    // MARK: Going around

    func open(_ p: Page) {
        if p == .nowPlaying { showsPlayer = true; return }
        // Over the player if that's open, and closing it leads back there.
        if isPhone, p == .upNext { showsQueue = true; return }
        let wasInPlayer = showsPlayer
        if isPhone {
            showsQueue = false; isNaming = false
            switch p {
            case .album, .artist, .playlist, .favorites: if wasInPlayer { if p != playerPath.last { playerPath.append(p) }; return }
            default: break
            }
            showsPlayer = false
            if [.songs, .albums, .artists, .downloaded].contains(p) { tab = .library; paths[.library] = [p]; return }
            if p == .home || p == .playlists { tab = p == .home ? .home : .playlists; paths[tab] = []; return }
            if p == .search { tab = .search; focus() } else if p != paths[tab]?.last { paths[tab, default: []].append(p) }
            return
        }
        showsPlayer = false
        // The way back leads to the player again, and closing that to the page below it.
        if wasInPlayer { back += [page, .nowPlaying]; show(p); return }
        guard p != page || isNaming else { if p == .search { focus() }; return }
        if !isNaming { back.append(page); if back.count > 50 { back.removeFirst() } }
        show(p)
    }
    /// From the sidebar: a page of its own, with nothing to go back to.
    func go(to p: Page) { open(p); if !isPhone, p != .nowPlaying { back = [] } }
    func goBack() { if isPhone { _ = paths[tab]?.popLast() } else if let p = back.popLast() {
        guard p == .nowPlaying else { show(p); return }
        if let below = back.popLast() { show(below) }
        showsPlayer = true
    } }
    private func show(_ p: Page) { isNaming = false; page = p; clear(); if p == .search { focus() } }
    private func clear() { text = ""; endSuggesting(); message = nil; isTyping = false }
    func begin(_ p: Page) {
        back = []; showsPlayer = false
        if isPhone { isNaming = false; paths = [:]; tab = .home; if p != .home { open(p) } } else { show(p) }
    }
    /// On a phone the page is whatever lies on top.
    private func follow() {
        guard isPhone else { return }
        let p = (showsPlayer ? playerPath.last : nil) ?? paths[tab]?.last ?? (tab == .search ? .search : tab == .playlists ? .playlists : .home)
        if p != page { page = p; clear() }
    }
    /// An iPad's window can become as narrow as a phone and wide again.
    private func rearrange() {
        if isPhone { tab = page == .search ? .search : page == .playlists ? .playlists : .home; paths = [.home: [.home, .search, .playlists, .upNext].contains(page) ? [] : [page]]; follow() }
    }
    func endTyping() { isTyping = false; text = ""; endSuggesting() }
    func removeSelected() { removals += 1 }
    func focus() { focusCalls += 1 }
    /// The line of the open list. On an iPad it only comes when somebody wants to type.
    func typeHere() {
        #if os(iOS)
        if playlist?.takesSongs ?? (page == .upNext) { isTyping = true }
        #endif
        focus()
    }

    /// The songs the new playlist starts with, for "Add to Playlist".
    @ObservationIgnored private var firstSongs: [Song] = []

    func newPlaylist(with songs: [Song] = []) {
        firstSongs = songs; text = ""; endSuggesting(); message = nil
        guard showsPlayer else { isNaming = true; return }
        // The page that asks for the name lies below the player, so that has to be gone first.
        showsPlayer = false; showsQueue = false
        Task { try? await Task.sleep(for: .milliseconds(600)); isNaming = true }
    }
    func name(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let songs = firstSongs; firstSongs = []
        guard let model, !n.isEmpty else { isNaming = false; return }
        let p = model.makePlaylist(n, songs)
        isNaming = false
        if isPhone { tab = .playlists; paths[.playlists] = [.playlist(p.id)] } else { show(.playlist(p.id)) }
        if isPhone { isTyping = true }
        message = Message(text: songs.isEmpty ? "Now type a song" : "Starts with \(Say.count(songs.count, "song"))"); focus()
    }

    // MARK: Describing a playlist

    /// The field for a new one. Words to begin with stand in it, and the ones that were there can be had back.
    func describe(_ words: String = "") {
        let c = model?.composer, was = words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : c?.begin(words)
        if c?.asksAgain != nil { c?.keepDraft() }
        isNaming = false; open(.describe)
        if let was { otherWords = was; message = Message(text: "Your other words made room", canUndo: true) }
    }
    @ObservationIgnored private var otherWords: String?
    /// A saved playlist, to be changed in words.
    func describe(changing p: SavedPlaylist) { message = nil; if let id = model?.composer.change(p) { open(.draft(id)); focus() } }
    func compose(again id: String? = nil) {
        guard let c = model?.composer, let new = c.compose(c.wish, again: id), id == nil else { return }
        swap(.describe, for: .draft(new))
    }
    /// A description that waits goes back into the field.
    func takeBack(_ id: String) {
        guard let c = model?.composer else { return }
        c.takeBack(id)
        if c.draft(id) == nil { swap(.draft(id), for: .describe) }
    }
    /// One page takes the place of another, also on the way back.
    private func swap(_ old: Page, for new: Page?) {
        if isPhone { paths = paths.mapValues { $0.compactMap { $0 == old ? new : $0 } }; return }
        back = back.compactMap { $0 == old ? new : $0 }
        if page == old { if let new { show(new) } else if !back.isEmpty { goBack() } else { show(.home) } }
    }
    /// A playlist that isn't here any longer. Its page closes, or becomes another one.
    func left(_ p: Page, for new: Page?) { swap(p, for: new) }
    func saveDraft() { if case .draft(let d) = page { saveDraft(d) } }
    /// From wherever it's offered. Its page becomes the playlist's.
    func saveDraft(_ d: String) {
        let isHere = page == .draft(d)
        guard let id = model?.composer.saveDraft(d) else { return }
        swap(.draft(d), for: .playlist(id))
        message = Message(text: "Saved to your playlists", open: isHere ? nil : .playlist(id))
    }
    /// Somebody went somewhere that doesn't show it, so it's said once where it is.
    private func remind(_ id: String) {
        guard let c = model?.composer, let d = c.draft(id), c.canSave(d), !c.isUntouched(d), reminded[id] != d.songIDs, !showsPlayer, message == nil else { return }
        if isPhone, paths[tab]?.contains(.draft(id)) == true { return }
        // A phone's library is a tab of its own, without a page.
        switch page { case .home where isPhone && tab == .library: break; case .draft, .describe, .home, .playlists: return; default: break }
        reminded[id] = d.songIDs
        message = Message(text: "\(d.label) isn't saved, and it's kept in Playlists", open: .draft(id), save: id)
    }
    @ObservationIgnored private var reminded: [String: [String]] = [:]
    func discardDraft(_ id: String) {
        guard let c = model?.composer else { return }
        c.discard(id); swap(.draft(id), for: nil)
        message = Message(text: "Draft discarded", canUndo: true)
    }
    /// A page of a draft went out of sight. If nothing was done to it, it goes, and no way back leads to it. On a phone
    /// it may only lie under another page or in another tab.
    func left(_ id: String) {
        defer { remind(id) }
        guard let c = model?.composer, !(isPhone && paths.values.contains { $0.contains(.draft(id)) }) else { return }
        c.leave(id)
        if c.draft(id) == nil { back.removeAll { $0 == .draft(id) } }
    }
    var draft: Draft? { if case .draft(let id) = page, !isNaming { model?.composer.draft(id) } else { nil } }
    /// The draft's own line says what happened.
    var isOnDraft: Bool { draft.map { model?.composer.asksAgain != $0.id } ?? false }
    /// A run is over. Whoever isn't looking hears of it where they are.
    private func ended(_ e: Composer.Ending) {
        let onField = page == .describe && !showsPlayer
        guard let d = e.draft else {
            // Back to the field, with the words in it.
            if case .draft(let id) = page, model?.composer.draft(id) == nil { swap(page, for: .describe) }
            else { paths = paths.mapValues { $0.filter { if case .draft(let id) = $0 { model?.composer.draft(id) != nil } else { true } } } }
            if !onField, page != .describe || showsPlayer, !e.isStopped { message = Message(text: "The playlist you described didn't come about", open: .describe) }
            return
        }
        guard page != .draft(d.id) || showsPlayer, !e.isStopped else { return }
        let did = e.trouble?.did == true
        message = Message(text: e.trouble == nil ? e.isChange ? "\(d.title) is changed" : "\(d.title) is ready, \(Say.count(d.songIDs.count, "song"))" : did ? "\(d.title) broke off at \(Say.count(d.songIDs.count, "song"))" : "The change to \(d.title) didn't go through", open: .draft(d.id))
    }
    /// Puts the keyboard away.
    func escapeLine() {
        #if os(macOS)
        NSApp.keyWindow?.makeFirstResponder(nil)
        #endif
    }
    var startsWithSongs: Bool { !firstSongs.isEmpty }

    var playlist: SavedPlaylist? { if case .playlist(let id) = page, !isNaming, !showsQueue { model?.list(id) } else { nil } }

    // MARK: The line

    var primary: Verb { playlist.map { $0.takesSongs ? .add : .next } ?? (page == .upNext || showsQueue || picksQueue ? .queue : .next) }
    var isSuggesting: Bool { model?.suggesting != nil || isAskingWithoutModel }
    /// Something stands below the line: results or suggestions.
    var isSplit: Bool { !text.trimmingCharacters(in: .whitespaces).isEmpty || isSuggesting }

    var rows: [Row] {
        switch model?.suggesting {
        case .found(let s): s.map { Row(song: $0.song, reason: $0.reason) }
        case .looking, .failed: []
        case nil: found.map { Row(song: $0) }
        }
    }
    private func typed() {
        found = model?.catalogue.songs(matching: text) ?? []
        selected = found.first?.id; picked = []; message = nil
        if !text.isEmpty { endSuggesting(); if model?.preview != nil { run { await self.model?.stopListening() } } }
    }
    func move(_ by: Int, extend: Bool = false) {
        let r = rows
        guard !r.isEmpty else { return }
        let i = r.firstIndex { $0.id == selected } ?? 0, j = min(r.count - 1, max(0, i + by))
        if extend { if picked.isEmpty { picked = [r[i].id] }; picked.insert(r[j].id) } else { picked = [] }
        selected = r[j].id
    }
    /// The rows a command works on: the picked ones if this is one of them.
    func songs(for id: String) -> [Song] { picked.count > 1 && picked.contains(id) ? rows.filter { picked.contains($0.id) }.map(\.song) : rows.filter { $0.id == id }.map(\.song) }

    func enter(_ verb: Verb? = nil) {
        guard let id = selected else { return }
        let songs = songs(for: id)
        perform(verb ?? primary, songs)
        if songs.count == 1, verb != .play { move(1) }
        picked = []
    }

    func perform(_ verb: Verb, _ songs: [Song], evenIfIn: Bool = false) {
        guard let model, let first = songs.first else { return }
        switch verb {
        case .add:
            guard let p = playlist else { return }
            let new = evenIfIn ? songs : songs.filter { !p.songIDs.contains($0.id) }
            guard !new.isEmpty else {
                fresh = Set(songs.map(\.id)); arrivals += 1
                message = Message(text: songs.count > 1 ? "All of them are in already" : "Already in, number \((p.songIDs.firstIndex(of: first.id) ?? 0) + 1)", again: songs)
                return
            }
            model.add(new, to: p.id); fresh = Set(new.map(\.id)); arrivals += 1
            message = Message(text: new.count == 1 ? "Added as number \(p.songIDs.count + 1)" : "Added \(new.count) songs\(new.count < songs.count ? ", the others were in" : "")", canUndo: true)
        case .next:
            fresh = Set(songs.map(\.id)); run { await model.playNext(songs) }
            message = Message(text: songs.count == 1 ? "Plays next" : "\(songs.count) songs play next", canUndo: true)
        case .queue:
            let n = model.queue.added.count
            fresh = Set(songs.map(\.id)); run { await model.addToQueue(songs) }
            message = Message(text: n == 0 ? "Added to the queue" : "Queued after \(Say.count(n, "song"))", canUndo: true)
        case .play:
            run { await model.playNow(first) }
            message = Message(text: model.queue.source.map { "Playing now, then back to \($0.title)" } ?? "Playing now", canUndo: true)
        }
    }
    func add(_ songs: [Song], to p: SavedPlaylist, at i: Int? = nil) {
        model?.add(songs, to: p.id, at: i); fresh = Set(songs.map(\.id)); arrivals += 1
        message = Message(text: "Added \(Say.count(songs.count, "song")) to \(p.name)", canUndo: true)
    }
    func undo() {
        if isAway, message?.text == Self.away { withAnimation(.snappy) { isAway = false }; message = nil; return }
        if let w = otherWords, message?.text == "Your other words made room" { otherWords = nil; model?.composer.wish = w; message = nil; return }
        undoStep()
    }
    private func undoStep() { guard let model, let s = model.steps.last else { return }; run { await model.undo() }; message = Message(text: "Undone: \(s.name.lowercased())") }
    func say(_ t: String, canUndo: Bool = false) { message = Message(text: t, canUndo: canUndo) }

    // MARK: Suggestions

    /// The line of a playlist leads to changing it in words.
    var canDescribeChange: Bool { canSuggest && playlist?.isReadOnly == false && model?.composer.isPossible == true }
    var canSuggest: Bool { playlist.map { $0.takesSongs && !$0.songIDs.isEmpty } ?? false }
    /// What's typed goes along as a wish: "slower, no drums".
    func suggest() {
        guard let model, let p = playlist, canSuggest else { return }
        guard model.canSuggest else { isAskingWithoutModel = true; return }
        #if os(iOS)
        // The answer stands where the results do.
        isTyping = true
        #endif
        let wish = text
        text = ""; selected = nil; picked = []
        run { await model.suggest(for: p.id, wish: wish); self.selected = self.rows.first?.id }
    }
    func endSuggesting() { isAskingWithoutModel = false; if model?.suggesting != nil { model?.endSuggesting(); selected = found.first?.id } }

    /// Escape gives back one thing at a time. False when there's nothing left to close.
    func escape() -> Bool {
        if model?.preview != nil { run { await self.model?.stopListening() }; return true }
        if isSuggesting { endSuggesting(); return true }
        if !text.isEmpty { text = ""; return true }
        return false
    }

    func listen(_ s: Song) { guard let model else { return }; run { if model.preview?.song == s { await model.stopListening() } else { await model.listen(to: s) } } }

    private func fade() {
        fading?.cancel()
        guard message != nil || !fresh.isEmpty else { return }
        fading = Task { try? await Task.sleep(for: .seconds(1.6)); if !Task.isCancelled { fresh = [] }; try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled { message = nil } }
    }
}
