import Foundation
import Library
import Observation
import OpenSubsonic
import Suggestions

/// A playlist that's being written from a description. It's on this device only until somebody saves it.
public struct Draft: Codable, Sendable, Equatable, Identifiable {
    /// One thing somebody asked for, and what came of it. `understood` and `lacks` are the model's words about a change.
    public struct Turn: Codable, Sendable, Equatable {
        public var wish: String, added: [String] = [], gone: [String] = [], isStopped = false, understood = "", lacks = ""
        /// The songs that stayed stand in another order.
        public var isMoved: Bool?
        var size: Int { added.count + gone.count }
        /// "4 added, 6 taken out, in another order", and the numbers stay with their words where the line breaks.
        public var sentence: String { added.isEmpty && gone.isEmpty && isMoved == true ? "The same songs in another order" : [added.isEmpty ? nil : "\(added.count)\u{A0}added", gone.isEmpty ? nil : "\(gone.count)\u{A0}taken\u{A0}out", isMoved == true ? "in another order" : nil].compactMap(\.self).joined(separator: ", ") }
    }
    /// Why the last wish came to nothing, or to less. `did` says whether songs came or went before that: then they're kept.
    public struct Trouble: Codable, Sendable, Equatable { public var kind: ComposeEvent.Trouble, wish: String, lacks = "", did = false }
    /// How long it should be, if somebody said so.
    public struct Goal: Codable, Sendable, Equatable { public var minutes: Int?, songs: Int? }

    public let id: String
    public internal(set) var name = "", understood = "", lacks = "", songIDs: [String] = [], turns: [Turn] = []
    /// What's typed for the next change.
    public internal(set) var typed = ""
    public internal(set) var goal: Goal?, trouble: Trouble?
    /// It's being written. When that's still there after a start, it broke off.
    var isOpen = false
    /// A description that waits until the one before it is written.
    public internal(set) var waits: String?
    /// Somebody has seen how the last wish ended.
    public internal(set) var isSeen: Bool?
    /// Named by hand, so the model doesn't do it again.
    var isNamed = false
    /// A saved playlist that's being changed.
    public internal(set) var list: String?
    init() { id = UUID().uuidString }

    public var title: String { name.isEmpty ? "New playlist" : name }
    /// What tells it apart in a list, also before it has a name.
    public var label: String { [name, waits ?? "", turns.first?.wish ?? "", typed].first { !$0.isEmpty } ?? title }
    /// Nothing has come of it yet.
    public var isBlank: Bool { turns.isEmpty && list == nil }
    /// What the queue and a dragged song call it.
    public var sourceID: String { Self.mark + id }
    static let mark = "draft-"
    /// The draft behind a source, if it's one.
    public static func id(of source: String) -> String? { source.hasPrefix(mark) ? String(source.dropFirst(mark.count)) : nil }
    public var source: QueueSource { QueueSource(.songs, id: sourceID, title: title) }
    /// It was changed in words. For a saved playlist every wish is a change.
    public var isChanged: Bool { turns.count > 1 || (list != nil && !turns.isEmpty) }
    /// What the last change brought, until the next one.
    public var brought: Set<String> { isChanged ? Set(turns.last?.added ?? []) : [] }

    /// Nothing came of the last wish, so the words go back where they were typed.
    func takenBack(_ t: Trouble?) -> Draft { var d = self; if let w = d.turns.popLast()?.wish { d.typed = w }; d.trouble = t; d.isOpen = false; return d }
    /// After a start: what was being written broke off.
    var woken: Draft {
        guard isOpen, let t = turns.last else { var d = self; d.isOpen = false; d.isSeen = true; return d }
        let why = Trouble(kind: .cut, wish: t.wish, did: t.size > 0)
        guard why.did else { return takenBack(why) }
        var d = self; d.trouble = why; d.isOpen = false; return d
    }
}

/// Writes playlists from a description and changes them in words.
@MainActor @Observable public final class Composer {
    /// `reading` the library, `choosing` from it until the first word comes back, `writing` while songs arrive.
    public enum Phase: Sendable { case idle, reading, choosing, writing }
    /// How a run ended, for whoever isn't looking. Without a draft the words are back in the field.
    public struct Ending: Sendable { public let draft: Draft?; public let isChange: Bool, isStopped: Bool; public let trouble: Draft.Trouble? }
    private struct Saved: Codable, Sendable { var drafts: [Draft], wish: String, took: [Int]? }

    /// The server has a model that works right now. Without one nothing about describing playlists shows.
    public internal(set) var isPossible = false
    /// The one begun last comes first.
    public private(set) var drafts: [Draft] = [] { didSet { if drafts != oldValue { save(); follow() } } }
    public private(set) var phase = Phase.idle
    /// The draft that's being written. There's one at a time.
    public private(set) var writing: String?
    /// The list is there, and the server looks for more of it.
    public private(set) var isFilling = false
    /// How many seconds the last descriptions took, the newest first.
    public private(set) var took: [Int] = []
    public private(set) var since = ContinuousClock.now
    /// The description that's typed and not sent yet, and why it came back.
    public var wish = "" { didSet { if wish != oldValue { save(); if !wish.isEmpty, phase == .idle, trouble?.wish != wish { trouble = nil } } } }
    public private(set) var trouble: Draft.Trouble?
    /// The draft whose description is being written again.
    public private(set) var asksAgain: String?
    /// The old songs stay, pale, until the first new one is there.
    public private(set) var isLeaving = false
    /// For people who listen to the screen.
    public private(set) var announcement = ""
    public var isBusy: Bool { phase != .idle }
    public func draft(_ id: String?) -> Draft? { drafts.first { $0.id == id } }
    @ObservationIgnored public var onEnd: ((Ending) -> Void)?

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private let file: Keeper<Saved>
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var current: Run?
    /// What was there when the request went out.
    private struct Run { let id = UUID(); var draft: String, was: Draft?, isNew: Bool, isFirst: Bool, goesOn: Bool, began: Int, lacks = "", isNewList = false }
    /// How long a song waits for the one before it, how long with many of them, and how long the first word may take.
    @ObservationIgnored var pace = (song: Duration.milliseconds(90), rush: Duration.milliseconds(30), patience: Duration.seconds(120))

    init(folder: URL) {
        file = Keeper(folder.appending(path: "drafts.json"))
        if let s = file.load() { wake(s) }
    }
    private func wake(_ s: Saved) {
        took = s.took ?? []; wish = s.wish; drafts = s.drafts.map(\.woken)
        // One that broke off before its first song goes back into the field.
        if wish.isEmpty, let d = drafts.first(where: { $0.isBlank && $0.waits == nil && $0.trouble != nil }) { drafts.removeAll { $0.id == d.id }; wish = d.typed; trouble = d.trouble }
    }
    private var saved: Saved { Saved(drafts: drafts, wish: wish, took: took) }
    private func save() { let s = saved; Task { await file.save(s) } }
    func flush() async { await file.save(saved); await file.flush() }
    /// Somebody else signs in.
    func forget() { end(); drafts = []; wish = ""; trouble = nil; asksAgain = nil; isPossible = false }
    private func edit(_ id: String, _ body: (inout Draft) -> Void) { if let i = drafts.firstIndex(where: { $0.id == id }) { var d = drafts[i]; body(&d); drafts[i] = d } }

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
        if !isBusy, server.address == self.server?.address { isPossible = yes; startNext() }
    }

    /// Writes a new draft and returns its id. With the id of one, its description is written again, and its songs make room.
    /// While another one is being written, it waits for that and starts by itself.
    @discardableResult public func compose(_ text: String, again id: String? = nil) -> String? {
        if isBusy { return wait(text, id) }
        var d = Draft()
        if let old = draft(id) { d = old; d.name = ""; d.understood = ""; d.lacks = ""; d.songIDs = []; d.turns = []; d.isNamed = false; d.goal = nil; d.waits = nil }
        return ask(text, draft(id), d)
    }
    /// Changes a draft in words.
    public func change(_ id: String, _ text: String) { if let d = draft(id) { ask(text, d, d) } }
    /// Goes on with a list that broke off, was stopped or is shorter than asked.
    public func goOn(_ id: String) { if let d = draft(id), let t = d.turns.last { ask(t.wish, d, d, goesOn: true) } }
    public func type(_ text: String, in id: String) { edit(id) { $0.typed = text } }

    private static let unfinished = "This broke off, and the list is how far it got. Finish it: keep the songs that are there, and add what's missing until it's what was asked for, also in length. It was: "

    /// `was` is what's there now, `from` what the model builds on.
    @discardableResult private func ask(_ text: String, _ was: Draft?, _ from: Draft, goesOn: Bool = false) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isBusy, let model, let server else { return nil }
        let isNew = from.turns.isEmpty && from.list == nil, isFirst = isNew || (goesOn && !from.isChanged)
        var d = from; d.typed = ""; d.trouble = nil; d.isOpen = true; d.isSeen = false
        if goesOn { d.turns[d.turns.count - 1].isStopped = false } else { d.turns.append(.init(wish: text)) }
        let r = Run(draft: d.id, was: was, isNew: isNew, isFirst: isFirst, goesOn: goesOn, began: d.turns.last?.size ?? 0), id = r.id
        current = r; trouble = nil; isFilling = false; phase = .reading; writing = d.id; since = .now; asksAgain = nil
        if was == nil { drafts.insert(d, at: 0) } else { edit(d.id) { $0 = d } }
        announcement = isFirst ? "Making a playlist. Reading your library." : "Changing the playlist."
        let albums = model.suggestible, lists = model.playlists.filter { Self.speaks(text, of: $0.name) && !$0.songIDs.isEmpty }.prefix(3).map { Composing.Question.List(name: $0.name, songs: $0.songIDs) }
        let wishes = (goesOn ? from.turns.dropLast() : from.turns[...]).map(\.wish), patience = pace.patience, wish = goesOn ? Self.unfinished + text : text
        run = Task {
            let waiting = Composing.Waiting()
            var failed: ComposeEvent.Trouble?
            let question = await Task.detached {
                var q = Composing.Question(.playlist, wish: wish, before: wishes, name: from.name, list: from.songIDs, lists: Array(lists), albums: albums)
                if goesOn { q.goesOn = true; q.minutes = from.goal?.minutes; q.songs = from.goal?.songs }
                return q
            }.value
            let watch = Task {
                try? await Task.sleep(for: patience)
                guard !Task.isCancelled, current?.id == id, phase != .writing else { return }
                finish(.slow)
            }
            defer { watch.cancel() }
            for await e in server.ask(question, waiting: waiting) {
                waiting.taken()
                guard current?.id == id else { return }
                if case .trouble(let t) = e { failed = t; break }
                take(e, r)
                // The network brings songs in bunches. They go into the list one by one, at an even pace.
                if case .add = e { try? await Task.sleep(for: waiting.count > 12 ? pace.rush : pace.song) }
            }
            if current?.id == id { finish(failed) }
        }
        return d.id
    }

    /// Playlists a wish speaks of, as in "a similar vibe to Kitchen, loud".
    static func speaks(_ text: String, of name: String) -> Bool {
        func plain(_ s: String) -> String { " " + s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " " }
        return name.count > 3 && plain(text).contains(plain(name))
    }

    private func take(_ e: ComposeEvent, _ r: Run) {
        if e == .choosing { phase = .choosing; announcement = "Choosing songs."; return }
        if e == .more { isFilling = true; announcement = "Finding more songs."; return }
        phase = .writing
        if isLeaving { switch e { case .add, .done: isLeaving = false; edit(r.draft) { $0.songIDs = [] }; default: break } }
        guard var d = draft(r.draft), var t = d.turns.popLast() else { return }
        switch e {
        case .understood(let s): if r.isNew { d.understood = s } else if !r.isFirst { t.understood = s }; announcement = "Read as: \(s)"
        case .name(let s): if !d.isNamed, !r.goesOn { d.name = s; announcement = "Called \(s)." }
        case .lacks(let s): d.lacks = s; current?.lacks = s
        case .length(let minutes, let songs): d.goal = .init(minutes: minutes, songs: songs)
        case .clear: isLeaving = true; t.gone = d.songIDs; current?.isNewList = true
        case .remove(let id):
            d.songIDs.removeAll { $0 == id }
            if t.added.contains(id) { t.added.removeAll { $0 == id } } else { t.gone.append(id) }
        case .add(let id, let after, _):
            guard model?.catalogue.song(id) != nil, !d.songIDs.contains(id) else { break }
            d.songIDs.insert(id, at: after.map { a in a.isEmpty ? 0 : d.songIDs.firstIndex(of: a).map { $0 + 1 } ?? d.songIDs.count } ?? d.songIDs.count)
            if t.gone.contains(id) { t.gone.removeAll { $0 == id } } else { t.added.append(id) }
        case .choosing, .more, .done, .trouble: break
        }
        d.turns.append(t); edit(r.draft) { $0 = d }
    }

    private func finish(_ failed: ComposeEvent.Trouble?, isStopped: Bool = false) {
        guard let r = current else { return }
        let wasLeaving = isLeaving
        end()
        if wasLeaving { edit(r.draft) { $0.songIDs = [] } }
        guard let d = draft(r.draft), let t = d.turns.last else { return }
        let isMoved = !r.isFirst && Self.isOther(r.was?.songIDs ?? [], d.songIDs), came = t.size != r.began || isMoved, did = came || (r.goesOn && r.began > 0)
        let why = (failed ?? (came || isStopped || r.goesOn ? nil : .nothing)).map { Draft.Trouble(kind: $0, wish: t.wish, lacks: r.lacks, did: did) }
        if did {
            // Something else altogether, so the old sentence doesn't describe it any more. Another order of it is still the same list.
            if r.isNewList, let was = r.was?.songIDs, was.filter(Set(d.songIDs).contains).count * 2 < was.count { edit(r.draft) { if !t.understood.isEmpty { $0.understood = t.understood }; $0.lacks = r.lacks } }
            edit(r.draft) { $0.isOpen = false; $0.trouble = why; if isMoved { $0.turns[$0.turns.count - 1].isMoved = true }; if isStopped { $0.turns[$0.turns.count - 1].isStopped = true } }
            announcement = isStopped ? "Stopped at \(d.songIDs.count) songs." : why != nil ? "" : r.isFirst ? "Done. \(d.songIDs.count) songs. \(d.lacks)" : [t.understood, (draft(r.draft)?.turns.last?.sentence ?? "") + ".", r.lacks].filter { !$0.isEmpty }.joined(separator: " ")
            if r.isNew, !isStopped, why == nil { took = Array(([Int((ContinuousClock.now - since).components.seconds)] + took).prefix(3)) }
            if let was = r.was, !was.isBlank { model?.step(r.goesOn ? "Going On" : "Change", draft: was) }
            if r.isNew, wish.trimmingCharacters(in: .whitespacesAndNewlines) == t.wish { wish = "" }
        } else {
            // Nothing came of it, so everything is as it was, and the words are back where they were typed.
            announcement = isStopped ? "Stopped. Nothing has changed." : ""
            let typed = wish.trimmingCharacters(in: .whitespacesAndNewlines)
            if r.isNew, typed.isEmpty || typed == t.wish {
                if let was = r.was, !was.isBlank { edit(r.draft) { $0 = was }; asksAgain = was.id } else { drafts.removeAll { $0.id == r.draft } }
                wish = t.wish; trouble = why
            } else if let was = r.was { edit(r.draft) { $0 = was; $0.waits = nil; $0.typed = t.wish; $0.trouble = why } }
        }
        onEnd?(Ending(draft: asksAgain == r.draft ? nil : draft(r.draft), isChange: !r.isFirst, isStopped: isStopped, trouble: why))
        if failed == .away { Task { await look() } } else { Task { startNext() } }
    }

    // MARK: One after the other

    private func wait(_ text: String, _ id: String?) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var d = draft(id) ?? Draft(); d.waits = text
        if draft(d.id) == nil { drafts.insert(d, at: 0) } else { edit(d.id) { $0 = d } }
        wish = ""; trouble = nil; asksAgain = nil
        return d.id
    }
    private func startNext() { if !isBusy, isPossible, let d = drafts.last(where: { $0.waits != nil }) { start(d.id) } }
    public func start(_ id: String) { if !isBusy, let w = draft(id)?.waits { compose(w, again: id) } }
    /// It doesn't wait any longer, and its words go back into the field.
    public func takeBack(_ id: String) {
        guard let d = draft(id), let w = d.waits else { return }
        wish = w
        if d.isBlank { drafts.removeAll { $0.id == id } } else { edit(id) { $0.waits = nil }; asksAgain = id }
    }
    /// Somebody saw how it ended, and scrolls on or leaves.
    public func seen(_ id: String) { if let d = draft(id), d.isSeen != true, !d.isOpen, !d.turns.isEmpty { edit(id) { $0.isSeen = true } } }

    /// The songs in both stand in another order.
    private static func isOther(_ a: [String], _ b: [String]) -> Bool { let inA = Set(a), inB = Set(b); return a.filter(inB.contains) != b.filter(inA.contains) }

    /// Ends it where it is. What has arrived stays.
    public func stop() { finish(nil, isStopped: true) }
    private func end() { current = nil; writing = nil; run?.cancel(); run = nil; phase = .idle; isLeaving = false; isFilling = false }

    // MARK: What's not saved yet

    /// Everything nobody has saved or discarded yet, the newest first. A playlist that was only opened for a change isn't among it.
    public var unsaved: [Draft] { drafts.filter { !$0.typed.isEmpty || $0.trouble != nil || !isUntouched($0) } }
    public func songs(_ d: Draft) -> [Song] { d.songIDs.compactMap { model?.catalogue.song($0) } }
    public func canSave(_ d: Draft) -> Bool { !d.songIDs.isEmpty && writing != d.id && d.waits == nil }
    /// What's left to do with one that came to nothing, or to less.
    public enum Rest: Sendable { case goOn, retry }
    public func rest(of d: Draft) -> Rest? { isBusy || !isPossible || d.waits != nil ? nil : d.trouble?.did == true ? .goOn : d.trouble != nil && !d.typed.isEmpty ? .retry : nil }
    public func finishRest(of d: Draft) {
        switch rest(of: d) { case .goOn: goOn(d.id); case .retry: if d.isBlank { compose(d.typed, again: d.id) } else { change(d.id, d.typed) }; case nil: break }
    }

    // MARK: What hands do to a draft

    private func step(_ id: String, _ name: String, _ body: (inout Draft) -> Void) {
        guard let old = draft(id), writing != id else { return }
        edit(id, body)
        if draft(id) != old { model?.step(name, draft: old) }
    }
    public func rename(_ id: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { step(id, "Rename") { $0.name = n; $0.isNamed = true } }
    }
    public func remove(at places: IndexSet, from id: String) { step(id, "Remove") { d in d.songIDs = d.songIDs.enumerated().filter { !places.contains($0.offset) }.map(\.element) } }
    /// In front of the song at `index`, counted before the move.
    public func move(_ places: IndexSet, to index: Int, in id: String) { step(id, "Move") { $0.songIDs = SavedPlaylist.moved($0.songIDs, places, to: index) } }
    public func insert(_ songs: [Song], at index: Int, in id: String) { step(id, "Add") { d in d.songIDs.insert(contentsOf: songs.map(\.id).filter { !d.songIDs.contains($0) }, at: min(index, d.songIDs.count)) } }

    public func discard(_ id: String) {
        guard var d = draft(id) else { return }
        if writing == id { end(); d.isOpen = false }
        drafts.removeAll { $0.id == id }; if asksAgain == id { asksAgain = nil }
        model?.step("Discard", draft: d); startNext()
    }
    /// Puts one back as it was, also when it's gone by now.
    func bringBack(_ d: Draft) { guard writing != d.id else { return }; if draft(d.id) == nil { drafts.insert(d, at: 0) } else { edit(d.id) { $0 = d } } }
    /// Writes the description again, with the words it began with.
    public func askAnew(_ id: String) { wish = draft(id)?.turns.first?.wish ?? ""; trouble = nil; asksAgain = id }
    public func keepDraft() { asksAgain = nil; trouble = nil }
    /// Words to begin a new one with. Returns the ones that made room.
    public func begin(_ words: String) -> String? {
        asksAgain = nil
        guard words != wish else { return nil }
        let was = wish.trimmingCharacters(in: .whitespacesAndNewlines); wish = words; trouble = nil
        return was.isEmpty ? nil : was
    }
    /// Opens a saved playlist to change it in words. It only changes once that's saved. Returns the draft's id.
    public func change(_ p: SavedPlaylist) -> String {
        if let d = drafts.first(where: { $0.list == p.id }) { return d.id }
        var d = Draft(); d.name = p.name; d.understood = p.sentence ?? ""; d.songIDs = p.songIDs; d.isNamed = true; d.list = p.id
        drafts.insert(d, at: 0); return d.id
    }
    /// A saved playlist that was opened for a change and left as it was.
    public func isUntouched(_ d: Draft) -> Bool { d.turns.isEmpty && model?.playlists.contains { $0.id == d.list && $0.name == d.name && $0.songIDs == d.songIDs } == true }
    /// Somebody left its page. One that was only looked at leaves nothing behind.
    public func leave(_ id: String) { seen(id); if let d = draft(id), d.typed.isEmpty, d.trouble == nil, writing != id, isUntouched(d) { drafts.removeAll { $0.id == id } } }

    /// The playlist it went into.
    @discardableResult public func saveDraft(_ id: String) -> String? {
        guard let d = draft(id), !d.songIDs.isEmpty, writing != id, d.waits == nil, let model else { return nil }
        let list: String, isOn = model.queue.source?.id == d.sourceID, comment = d.understood.isEmpty ? nil : d.understood
        var name = d.title
        if let l = d.list, let p = model.playlists.first(where: { $0.id == l }), !p.isReadOnly {
            list = l; model.changePlaylist(l) { $0.name = name; $0.songIDs = d.songIDs; if let comment { $0.comment = comment } }
        } else {
            let taken = Set(model.playlists.map(\.name)); var n = 2
            while taken.contains(name) { name = "\(d.title) \(n)"; n += 1 }
            list = model.makePlaylist(name, d.songIDs.compactMap { model.catalogue.song($0) }, comment: comment).id
        }
        following?.cancel()
        if isOn { let s = QueueSource(.playlist, id: list, title: name); Task { await model.follow(d.songIDs, as: s) } }
        drafts.removeAll { $0.id == id }
        // What was a draft is a playlist now. Taking back the last change to it would bring back both.
        model.steps.removeAll { $0.draft?.id == id }
        return list
    }

    /// It can be put on from its first song, and then what comes next is whatever is in the list by then.
    private func follow() {
        following?.cancel()
        guard let id = model?.queue.source.flatMap({ Draft.id(of: $0.id) }), draft(id)?.songIDs.isEmpty == false else { return }
        following = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let now = self?.draft(id), !now.songIDs.isEmpty, let model = self?.model, model.queue.source?.id == now.sourceID else { return }
            await model.follow(now.songIDs, as: now.source)
        }
    }
}
