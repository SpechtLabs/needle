import Foundation
import Library
import Observation
import OpenSubsonic
import Suggestions

/// A playlist that's being written from a description. It's on this device only until somebody saves it.
public struct Draft: Codable, Sendable, Equatable {
    /// One thing somebody asked for, and what came of it.
    public struct Turn: Codable, Sendable, Equatable {
        public var wish: String, added: [String] = [], gone: [String] = [], isStopped = false
        var isEmpty: Bool { added.isEmpty && gone.isEmpty }
        /// "4 added, 6 taken out"
        public var sentence: String { [added.isEmpty ? nil : "\(added.count) added", gone.isEmpty ? nil : "\(gone.count) taken out"].compactMap(\.self).joined(separator: ", ") }
    }
    public internal(set) var name = "", understood = "", lacks = "", songIDs: [String] = [], turns: [Turn] = []
    /// Named by hand, so the model doesn't do it again.
    var isNamed = false
    /// A saved playlist that's being changed.
    public internal(set) var list: String?

    public var title: String { name.isEmpty ? "New playlist" : name }
    public var source: QueueSource { QueueSource(.songs, id: Self.id, title: title) }
    public static let id = "draft"
    /// Nothing but the first description was asked yet.
    public var isFirst: Bool { turns.count < 2 && list == nil }
    /// What the last change brought, until the next one.
    public var brought: Set<String> { isFirst ? [] : Set(turns.last?.added ?? []) }
}

/// Writes playlists from a description and changes them in words.
@MainActor @Observable public final class Composer {
    /// `reading` until the first word comes back.
    public enum Phase: Sendable { case idle, reading, writing }
    public struct Trouble: Equatable, Sendable { public var kind: ComposeEvent.Trouble, wish: String, lacks: String }
    private struct Saved: Codable, Sendable { var draft: Draft?, wish: String }

    /// The server has a model that works right now. Without one nothing about describing playlists shows.
    public internal(set) var isPossible = false
    public private(set) var draft: Draft? { didSet { if draft != oldValue { save(); follow() } } }
    public private(set) var phase = Phase.idle
    public private(set) var since = ContinuousClock.now
    public private(set) var trouble: Trouble?
    /// What's typed and not sent yet: the description, and a change.
    public var wish = "" { didSet { if wish != oldValue { save(); if !wish.isEmpty, phase == .idle, trouble?.wish != wish { trouble = nil } } } }
    public var change = "" { didSet { if !change.isEmpty, phase == .idle, trouble?.wish != change { trouble = nil } } }
    /// The description is being written again, though there's a draft.
    public var asksAgain = false
    /// The old songs stay, pale, until the first new one is there.
    public private(set) var isLeaving = false
    /// For people who listen to the screen.
    public private(set) var announcement = ""
    public var isBusy: Bool { phase != .idle }

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private let file: Keeper<Saved>
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var current: UUID?
    /// What was there when the last request went out, and what of it goes along.
    @ObservationIgnored private var start: (old: Draft?, before: Draft?)?
    /// How long a song waits for the one before it, how long with many of them, and how long the first word may take.
    @ObservationIgnored var pace = (song: Duration.milliseconds(90), rush: Duration.milliseconds(30), patience: Duration.seconds(120))

    init(folder: URL) {
        file = Keeper(folder.appending(path: "draft.json"))
        if let s = file.load() { draft = s.draft; wish = s.wish }
    }
    private func save() { let s = Saved(draft: draft, wish: wish); Task { await file.save(s) } }
    func flush() async { await file.save(Saved(draft: draft, wish: wish)); await file.flush() }
    /// Somebody else signs in.
    func forget() { end(); draft = nil; wish = ""; change = ""; trouble = nil; asksAgain = false; isPossible = false }

    // MARK: Asking

    private var server: Composing? {
        guard let model, let s = model.settings.server else { return nil }
        return Composing(address: model.settings.relay ?? s.address, header: model.liveHeader)
    }
    var suggester: (any Suggester)? { isPossible ? server : nil }

    /// Asks whether the server can do this.
    public func look() async {
        guard let server else { isPossible = false; return }
        let yes = await server.isPossible()
        if !isBusy, server.address == self.server?.address { isPossible = yes }
    }

    /// Writes a new draft from a description, or changes the one that's there.
    public func compose(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isBusy, let model, let server else { return }
        let old = draft, before = asksAgain ? nil : draft, id = UUID()
        var d = before ?? Draft()
        d.turns.append(.init(wish: text)); if before != nil { d.lacks = "" }
        current = id; start = (old, before); trouble = nil; phase = .reading; since = .now; draft = d; asksAgain = false
        announcement = before == nil ? "Making a playlist. Reading your library." : "Changing the playlist."
        let albums = model.suggestible, lists = model.playlists.filter { Self.speaks(text, of: $0.name) && !$0.songIDs.isEmpty }.prefix(3).map { Composing.Question.List(name: $0.name, songs: $0.songIDs) }
        let wishes = before?.turns.map(\.wish) ?? [], patience = pace.patience
        run = Task {
            let waiting = Composing.Waiting()
            var failed: ComposeEvent.Trouble?
            let question = await Task.detached { Composing.Question(.playlist, wish: text, before: wishes, name: before?.name ?? "", list: before?.songIDs ?? [], lists: Array(lists), albums: albums) }.value
            let watch = Task { [weak self] in
                try? await Task.sleep(for: patience)
                guard !Task.isCancelled, let self, self.current == id, self.phase == .reading else { return }
                self.finish(id, old, before, .slow)
            }
            defer { watch.cancel() }
            for await e in server.ask(question, waiting: waiting) {
                waiting.taken()
                guard current == id else { return }
                if case .trouble(let t) = e { failed = t; break }
                take(e, isNew: before == nil || before?.list != nil)
                // The network brings songs in bunches. They go into the list one by one, at an even pace.
                if case .add = e { try? await Task.sleep(for: waiting.count > 12 ? pace.rush : pace.song) }
            }
            finish(id, old, before, failed)
        }
    }

    /// Playlists a wish speaks of, as in "a similar vibe to Kitchen, loud".
    static func speaks(_ text: String, of name: String) -> Bool {
        func plain(_ s: String) -> String { " " + s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " " }
        return name.count > 3 && plain(text).contains(plain(name))
    }

    private func take(_ e: ComposeEvent, isNew: Bool) {
        phase = .writing
        if isLeaving { switch e { case .add, .done: isLeaving = false; draft?.songIDs = []; default: break } }
        guard var d = draft, var t = d.turns.popLast() else { return }
        switch e {
        case .understood(let s): if isNew { d.understood = s }; announcement = "Read as: \(s)"
        case .name(let s): if !d.isNamed { d.name = s; announcement = "Called \(s)." }
        case .lacks(let s): d.lacks = s
        case .clear: isLeaving = true; t.gone = d.songIDs
        case .remove(let id):
            d.songIDs.removeAll { $0 == id }
            if t.added.contains(id) { t.added.removeAll { $0 == id } } else { t.gone.append(id) }
        case .add(let id, let after, _):
            guard model?.catalogue.song(id) != nil, !d.songIDs.contains(id) else { break }
            d.songIDs.insert(id, at: after.map { a in a.isEmpty ? 0 : d.songIDs.firstIndex(of: a).map { $0 + 1 } ?? d.songIDs.count } ?? d.songIDs.count)
            if t.gone.contains(id) { t.gone.removeAll { $0 == id } } else { t.added.append(id) }
        case .done, .trouble: break
        }
        d.turns.append(t); draft = d
    }

    private func finish(_ id: UUID, _ old: Draft?, _ before: Draft?, _ failed: ComposeEvent.Trouble?, isStopped: Bool = false) {
        guard current == id else { return }
        current = nil; run?.cancel(); run = nil; phase = .idle
        if isLeaving { isLeaving = false; draft?.songIDs = [] }
        guard var d = draft, let t = d.turns.last else { return }
        let failed = failed ?? (t.isEmpty && !isStopped ? .nothing : nil)
        if let failed { trouble = Trouble(kind: failed, wish: t.wish, lacks: d.lacks) }
        if t.isEmpty {
            // Nothing came of it, so everything is as it was, and the words are back where they were typed.
            draft = old
            if before != nil { change = t.wish } else { wish = t.wish; asksAgain = old != nil }
        } else {
            if isStopped { d.turns[d.turns.count - 1].isStopped = true; draft = d }
            if before != nil { change = failed == nil ? "" : t.wish } else { wish = "" }
            announcement = isStopped ? "Stopped at \(d.songIDs.count) songs." : failed == nil ? before == nil ? "Done. \(d.songIDs.count) songs. \(d.lacks)" : t.sentence : announcement
            if let old { model?.step("Change", draft: old) }
        }
        if failed == .away { Task { await look() } }
    }

    /// Ends it where it is. What has arrived stays.
    public func stop() { if let current, let start { finish(current, start.old, start.before, nil, isStopped: true) } }
    private func end() { current = nil; run?.cancel(); run = nil; phase = .idle; isLeaving = false }

    // MARK: What hands do to the draft

    private func edit(_ name: String, _ body: (inout Draft) -> Void) {
        guard let old = draft, !isBusy else { return }
        var d = old; body(&d)
        guard d != old else { return }
        draft = d; model?.step(name, draft: old)
    }
    public func rename(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { edit("Rename") { $0.name = n; $0.isNamed = true } }
    }
    public func remove(at places: IndexSet) { edit("Remove") { d in d.songIDs = d.songIDs.enumerated().filter { !places.contains($0.offset) }.map(\.element) } }
    /// In front of the song at `index`, counted before the move.
    public func move(_ places: IndexSet, to index: Int) { edit("Move") { $0.songIDs = SavedPlaylist.moved($0.songIDs, places, to: index) } }
    public func insert(_ songs: [Song], at index: Int) { edit("Add") { d in d.songIDs.insert(contentsOf: songs.map(\.id).filter { !d.songIDs.contains($0) }, at: min(index, d.songIDs.count)) } }

    private func put(_ d: Draft?, _ name: String) {
        let old = draft
        end(); draft = d; trouble = nil; change = ""; asksAgain = false
        if let old { model?.step(name, draft: old) }
    }
    public func discard() { put(nil, "Discard") }
    func bringBack(_ d: Draft) { end(); draft = d; trouble = nil; change = ""; asksAgain = false }
    /// Writes the description again, with the words it began with.
    public func askAnew() { wish = draft?.turns.first?.wish ?? ""; trouble = nil; asksAgain = true }
    public func keepDraft() { asksAgain = false; trouble = nil }
    /// Begins with some words, never over a draft without a way back to it.
    public func begin(_ words: String) { guard !isBusy else { return }; wish = words; trouble = nil; asksAgain = draft != nil }
    /// Opens a saved playlist to change it in words. It only changes once that's saved.
    public func change(_ p: SavedPlaylist) {
        var d = Draft(); d.name = p.name; d.songIDs = p.songIDs; d.isNamed = true; d.list = p.id
        put(d, "Open Another Playlist")
    }

    /// The playlist it went into.
    @discardableResult public func saveDraft() -> String? {
        guard let d = draft, !d.songIDs.isEmpty, !isBusy, let model else { return nil }
        let id: String, isOn = model.queue.source?.id == Draft.id
        var name = d.title
        if let l = d.list, let p = model.playlists.first(where: { $0.id == l }), !p.isReadOnly {
            id = l; model.changePlaylist(l) { $0.name = name; $0.songIDs = d.songIDs }
        } else {
            let taken = Set(model.playlists.map(\.name)); var n = 2
            while taken.contains(name) { name = "\(d.title) \(n)"; n += 1 }
            id = model.makePlaylist(name, d.songIDs.compactMap { model.catalogue.song($0) }).id
        }
        following?.cancel()
        if isOn { let s = QueueSource(.playlist, id: id, title: name); Task { await model.follow(d.songIDs, as: s) } }
        put(nil, ""); wish = ""
        // What was a draft is a playlist now. Taking back the last change to it would bring back both.
        model.steps.removeAll { $0.isDraft }
        return id
    }

    /// It can be put on from its first song, and then what comes next is whatever is in the list by then.
    private func follow() {
        following?.cancel()
        guard let d = draft, !d.songIDs.isEmpty, model?.queue.source?.id == Draft.id else { return }
        following = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let now = self?.draft, let model = self?.model, model.queue.source?.id == Draft.id else { return }
            await model.follow(now.songIDs, as: now.source)
        }
    }
}
