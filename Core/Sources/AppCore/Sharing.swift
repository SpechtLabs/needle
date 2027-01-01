import Foundation
import OpenSubsonic

/// Somebody with an account on the same server. `user` is the account's name in small letters, `name` is how people call them.
public struct Person: Codable, Sendable, Hashable, Identifiable {
    public var user: String, name: String
    public var id: String { user }
    public init(user: String, name: String) { self.user = user; self.name = name }
}

/// Who shares which playlist with whom, as needle's server said it last. Navidrome can't share with one person and lets
/// nobody but the owner change a playlist, so needle's server remembers this and a plugin in Navidrome does the changes.
public struct Shares: Codable, Sendable, Equatable {
    public enum Role: String, Codable, Sendable, CaseIterable { case listen, add }
    public struct Member: Codable, Sendable, Hashable, Identifiable {
        public var user: String, name: String, role: Role
        /// How many songs they have put in.
        public var added: Int
        public var id: String { user }
        public var person: Person { Person(user: user, name: name) }
    }
    struct Addition: Codable, Sendable, Equatable { var song: String, by: String }
    struct Mine: Codable, Sendable, Equatable { var playlist: String, with: [Member], by: [Addition] }
    struct Theirs: Codable, Sendable, Equatable {
        var playlist: String, owner: Person, role: Role, name: String, comment: String, songs: [String]
        /// Who put each song in. An empty name is the owner.
        var by: [String]
        /// Places of songs that came in since this account looked.
        var fresh: [Int]
    }
    /// Whether this account may share its own playlists.
    var canShare = false
    public internal(set) var people: [Person] = []
    var mine: [Mine] = [], theirs: [Theirs] = []

    /// What ended, while the server can't say how things are.
    func without(_ w: Wish) -> Shares {
        var s = self
        if w.do == .leave { s.theirs.removeAll { $0.playlist == w.playlist } }
        if w.do == .stop { for i in s.mine.indices where s.mine[i].playlist == w.playlist { s.mine[i].with.removeAll { $0.user == w.with } }; s.mine.removeAll { $0.with.isEmpty } }
        return s
    }

    /// Something somebody wants from needle's server.
    struct Wish: Encodable, Sendable {
        enum What: String, Encodable, Sendable { case share, stop, leave, add, remove, seen }
        var `do`: What, playlist: String, with: String?, role: Role?, songs: [String]?, index: Int?
        init(_ what: What, _ playlist: String, with: String? = nil, role: Role? = nil, songs: [String]? = nil, index: Int? = nil) { self.do = what; self.playlist = playlist; self.with = with; self.role = role; self.songs = songs; self.index = index }
    }
}

extension SavedPlaylist {
    /// Where a playlist comes from that somebody else shares with this account.
    public struct From: Codable, Sendable, Hashable {
        public var owner: Person, role: Shares.Role
        var by: [String]
        public internal(set) var fresh: [Int]
    }
    init(_ t: Shares.Theirs) {
        let comment = t.comment.isEmpty ? nil : t.comment
        self.init(id: t.playlist, name: t.name, songIDs: t.songs, comment: comment, isReadOnly: true, server: .init(id: t.playlist, name: t.name, songIDs: t.songs, comment: comment, changed: nil), from: From(owner: t.owner, role: t.role, by: t.by, fresh: t.fresh))
    }
    /// Whether this account may put songs in: its own, and one that's shared for that.
    public var takesSongs: Bool { !isReadOnly || from?.role == .add }
}

extension AppModel {
    /// A playlist of this account, or one that somebody shares with it.
    public func list(_ id: String) -> SavedPlaylist? { playlists.first { $0.id == id } ?? theirs.first { $0.id == id } }
    /// The playlists a song can go into.
    public var addable: [SavedPlaylist] { (playlists + theirs).filter(\.takesSongs) }

    public func sharedWith(_ p: SavedPlaylist) -> [Shares.Member] { mine(p)?.with ?? [] }
    /// One that isn't on the server yet can't be shared.
    public func canShare(_ p: SavedPlaylist) -> Bool { shares.canShare && p.from == nil && !p.isReadOnly && p.server != nil }
    /// Everybody this account could share with.
    public var people: [Person] { shares.people }
    private func mine(_ p: SavedPlaylist) -> Shares.Mine? { p.from == nil ? p.server.flatMap { s in shares.mine.first { $0.playlist == s.id } } : nil }
    private var me: String { String((account ?? settings.server?.user ?? "").map { $0.isASCII ? Character($0.lowercased()) : $0 }) }

    /// Who put each song in, if it can have been somebody else. Without a name it was whoever is signed in here.
    public func adders(_ p: SavedPlaylist) -> [Person]? {
        let own = Person(user: me, name: "")
        if let f = p.from {
            let known = Dictionary((shares.people + [f.owner, own]).map { ($0.user, $0) }) { $1 }
            return p.songIDs.indices.map { i in f.by.indices.contains(i) && !f.by[i].isEmpty ? known[f.by[i]] ?? Person(user: f.by[i], name: f.by[i]) : f.owner }
        }
        guard let m = mine(p) else { return nil }
        let known = Dictionary((shares.people + m.with.map(\.person)).map { ($0.user, $0) }) { $1 }
        // If a song is in there twice, the later one came later. So it goes from the back.
        var left = m.by, out = [Person](repeating: own, count: p.songIDs.count)
        for i in p.songIDs.indices.reversed() {
            guard let k = left.lastIndex(where: { $0.song == p.songIDs[i] }) else { continue }
            let by = left.remove(at: k).by; out[i] = known[by] ?? Person(user: by, name: by)
        }
        return out
    }
    /// In a shared playlist everybody takes out only what they put in. Its owner takes out anything.
    public func canRemove(at i: Int, from p: SavedPlaylist) -> Bool { !p.isReadOnly || p.from.map { $0.role == .add && $0.by.indices.contains(i) && $0.by[i] == me && !me.isEmpty } ?? false }

    // MARK: What can be done

    /// False if it didn't work. A notice then says so.
    @discardableResult public func share(_ p: SavedPlaylist, with who: Person, role: Shares.Role) async -> Bool {
        guard let id = p.server?.id else { return false }
        return await wish(.init(.share, id, with: who.user, role: role), or: "It couldn't be shared.")
    }
    @discardableResult public func stopSharing(_ p: SavedPlaylist, with who: Person) async -> Bool {
        guard let id = p.server?.id else { return false }
        return await wish(.init(.stop, id, with: who.user), or: "It's still shared with \(who.name).")
    }
    /// It goes from this account's playlists. The owner keeps it as it is.
    @discardableResult public func leave(_ p: SavedPlaylist) async -> Bool { p.from == nil ? false : await wish(.init(.leave, p.id), or: "It couldn't be removed.") }
    /// Somebody looks at it, so nothing in it is new any longer.
    public func saw(_ p: SavedPlaylist) {
        guard let f = p.from, !f.fresh.isEmpty else { return }
        Task { await wish(.init(.seen, p.id), or: nil) }
    }

    /// Shows it at once, like everything else. If the server won't have it, a notice says so and what's really there comes back.
    func add(_ songs: [String], toTheirs id: String) {
        guard !songs.isEmpty, let t = shares.theirs.firstIndex(where: { $0.playlist == id && $0.role == .add }) else { return }
        let name = shares.theirs[t].name
        shares.theirs[t].songs += songs; shares.theirs[t].by += songs.map { _ in me }
        Task { for part in stride(from: 0, to: songs.count, by: 500) { guard await wish(.init(.add, id, songs: Array(songs[part..<min(part + 500, songs.count)])), or: "Not added to \(name).") else { return } } }
    }
    func remove(_ places: IndexSet, fromTheirs p: SavedPlaylist) -> [String] {
        guard let t = shares.theirs.firstIndex(where: { $0.playlist == p.id }) else { return [] }
        let own = places.filter { p.songIDs.indices.contains($0) && canRemove(at: $0, from: p) }, songs = own.map { p.songIDs[$0] }
        for i in own.reversed() {
            shares.theirs[t].songs.remove(at: i); shares.theirs[t].by.remove(at: i)
            shares.theirs[t].fresh = shares.theirs[t].fresh.compactMap { $0 == i ? nil : $0 > i ? $0 - 1 : $0 }
        }
        Task { for (i, s) in zip(own, songs).reversed() { guard await wish(.init(.remove, p.id, songs: [s], index: i), or: "Not removed from \(p.name).") else { return } } }
        return songs
    }
    /// Takes back what was put in or taken out. The latest one of a song is the one that came last.
    func undoTheirs(_ id: String, added: [String], removed: [String]) {
        add(removed, toTheirs: id)
        guard !added.isEmpty, let p = theirs.first(where: { $0.id == id }) else { return }
        var left = added, places = IndexSet()
        for i in p.songIDs.indices.reversed() where canRemove(at: i, from: p) { if let k = left.lastIndex(of: p.songIDs[i]) { left.remove(at: k); places.insert(i) } }
        _ = remove(places, fromTheirs: p)
    }

    // MARK: With needle's server

    /// One after the other, in the order somebody did them.
    @discardableResult private func wish(_ w: Shares.Wish, or failed: String?) async -> Bool {
        sharesAsked += 1
        let before = sharing, mine = sharesAsked
        let run = Task { () -> Bool in
            _ = await before?.value
            guard let client, client.access != .readOnly else { return false }
            let answer = await ask(w)
            guard client === self.client else { return false }
            // Later wishes show here already and aren't in this answer.
            if case .shares(let s) = answer { if mine == sharesAsked { take(s) }; return true }
            if answer == .did { if mine == sharesAsked { take(shares.without(w)) }; return true }
            if let failed { notice = Notice(text: answer == .away ? "\(failed) The server can't be reached right now." : failed) }
            // What was shown before it was asked has to go again.
            if mine == sharesAsked { if case .shares(let s) = await ask(nil), client === self.client, mine == sharesAsked { take(s) } else if let s = sharesSaid, mine == sharesAsked { take(s) } }
            return false
        }
        sharing = run
        return await run.value
    }

    func syncShares() async {
        guard let client, !prefersOffline else { return }
        let asked = sharesAsked, answer = await ask(nil)
        guard client === self.client, asked == sharesAsked else { return }
        _ = await sharing?.value
        guard asked == sharesAsked else { return }
        switch answer {
        case .shares(let s): take(s)
        // Nobody shares anything on this server, or not any longer.
        case .none: if shares != Shares() { take(Shares()) }
        // While the server or its plugin is away, what was there stays.
        case .away, .refused, .did: break
        }
    }

    /// `did` means it was done and the server can't say right now how things are.
    enum SharesAnswer: Equatable { case shares(Shares), did, none, away, refused }

    private func ask(_ w: Shares.Wish?) async -> SharesAnswer {
        guard let s = settings.server else { return .none }
        var q = URLRequest(url: (settings.relay ?? s.address).appending(path: "shares"))
        q.timeoutInterval = w == nil ? 15 : 45; q.setValue(liveHeader, forHTTPHeaderField: "Authorization"); q.setValue("1", forHTTPHeaderField: "X-Needle")
        if let w { q.httpMethod = "POST"; q.httpBody = try? JSONEncoder().encode(w); q.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        guard let (data, r) = try? await Self.sharesSession.data(for: q), let r = r as? HTTPURLResponse else { return .away }
        switch r.statusCode {
        case 200: return (try? JSONDecoder().decode(Shares.self, from: data)).map { .shares($0) } ?? .away
        case 202: return .did
        case 404: return w == nil ? .none : .refused
        case 502, 503, 504: return .away
        default: return .refused
        }
    }

    private func take(_ s: Shares) {
        sharesSaid = s
        guard s != shares else { return }
        let gone = shares.theirs.filter { t in !s.theirs.contains { $0.playlist == t.playlist } }
        // Downloads go by what's shared, so they're let go of first.
        shares = s
        Task { await sharesFile.save(s) }
        for g in gone {
            forget(g.playlist)
            steps.removeAll { if case .theirs(g.playlist, _, _) = $0.what { true } else { false } }
            Task { await release(QueueSource(.playlist, id: g.playlist, title: g.name)) }
        }
    }
    func forgetShares() async { sharesAsked += 1; sharing = nil; sharesSaid = nil; shares = Shares(); await sharesFile.save(shares) }

    /// Who's asking goes to this address and nowhere else, so nothing is followed somewhere else and nothing is remembered.
    private static let sharesSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.httpCookieStorage = nil; c.urlCache = nil
        return URLSession(configuration: c, delegate: Straight(), delegateQueue: nil)
    }()
    private final class Straight: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? { nil }
    }
}
