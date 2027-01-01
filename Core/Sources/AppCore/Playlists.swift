import Foundation
import OpenSubsonic

/// A playlist as this device has it. It lives on the server; changes made here are shown at once and sent when the
/// server can be reached.
public struct SavedPlaylist: Codable, Sendable, Identifiable, Hashable {
    /// Stays the same on this device, also when a playlist made here gets its place on the server.
    public let id: String
    public var name: String, songIDs: [String]
    /// A sentence about it, which the server keeps with it.
    public var comment: String?
    /// One the server fills by rules, or doesn't let this account change.
    public internal(set) var isReadOnly = false
    /// What the server had when it was last asked. Nothing for one that isn't there yet.
    var server: Version?
    /// It was sent once without an answer, so it may be on the server already.
    var wasSent = false
    var isDeleted = false
    /// What was sent last without an answer. If the server has exactly this, it's our own change and nobody else's.
    var sent: Version?

    /// Whose it is, for one that somebody shares with this account.
    public internal(set) var from: From?

    struct Version: Codable, Sendable, Hashable { var id: String, name: String, songIDs: [String], comment: String?, changed: Date? }

    /// Has changes the server doesn't know yet.
    public var isWaiting: Bool { server.map { $0.name != name || $0.songIDs != songIDs || $0.comment != comment } ?? true || isDeleted }

    /// When it was changed last, here or anywhere else. What the server doesn't know yet is the newest.
    public var changed: Date { isWaiting ? .distantFuture : server?.changed ?? .distantPast }

    /// The comment, unless it only says which file a playlist came from.
    public var sentence: String? { comment.flatMap { $0.lowercased().hasPrefix("auto-imported") ? nil : $0 } }

    /// Takes over what the server has now and keeps what was changed here since `old`.
    mutating func settle(on new: Version, since old: (name: String, songIDs: [String], comment: String?)) {
        comment = comment == old.comment ? new.comment : comment
        name = name == old.name ? new.name : name
        songIDs = Self.merge(base: old.songIDs, mine: songIDs, theirs: new.songIDs)
        server = new
    }

    static func moved(_ songs: [String], _ places: IndexSet, to index: Int) -> [String] {
        let all = Array(songs.enumerated())
        return (all.filter { $0.offset < index && !places.contains($0.offset) } + all.filter { places.contains($0.offset) } + all.filter { $0.offset >= index && !places.contains($0.offset) }).map(\.element)
    }

    /// Two devices changed the same playlist. The order is ours; songs they added come in behind the song they put them
    /// behind, songs they removed go.
    static func merge(base: [String], mine: [String], theirs: [String]) -> [String] {
        if mine == base || mine == theirs { return theirs }
        if theirs == base { return mine }
        var out = mine
        var extra = theirs.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        for s in base { extra[s, default: 0] -= 1 }
        for (s, n) in extra where n < 0 { for _ in 0..<(-n) { if let i = out.lastIndex(of: s) { out.remove(at: i) } } }
        // Added on both devices: once is enough.
        for (s, n) in extra where n > 0 { extra[s] = max(0, n - max(0, mine.count { $0 == s } - base.count { $0 == s })) }
        // From the back, because of a song that's in there twice the later one is usually the new one.
        var new: [Int] = []
        for i in theirs.indices.reversed() where extra[theirs[i], default: 0] > 0 { extra[theirs[i]]! -= 1; new.insert(i, at: 0) }
        for i in new {
            let at = i == 0 ? 0 : out.lastIndex(of: theirs[i - 1]).map { $0 + 1 } ?? out.count
            out.insert(theirs[i], at: at)
        }
        return out
    }
}

extension AppModel {
    /// Playlists by name order of the server, new ones first.
    public var playlists: [SavedPlaylist] { allPlaylists.filter { !$0.isDeleted } }
    public func songs(_ p: SavedPlaylist) -> [Song] { p.songIDs.compactMap { catalogue.song($0) } }

    @discardableResult public func makePlaylist(_ name: String, _ songs: [Song] = [], comment: String? = nil) -> SavedPlaylist {
        let p = SavedPlaylist(id: "new-" + UUID().uuidString, name: name, songIDs: songs.map(\.id), comment: comment)
        allPlaylists.insert(p, at: 0); playlistsChanged(); return p
    }
    /// Changes the name, the songs or their order. Does nothing to playlists that are read only.
    public func changePlaylist(_ id: String, _ name: String? = "Change", _ body: (inout SavedPlaylist) -> Void) {
        guard let i = allPlaylists.firstIndex(where: { $0.id == id && !$0.isReadOnly && !$0.isDeleted }) else { return }
        let before = Step.Songs(name: allPlaylists[i].name, ids: allPlaylists[i].songIDs, comment: allPlaylists[i].comment)
        body(&allPlaylists[i]); playlistsChanged()
        let after = Step.Songs(name: allPlaylists[i].name, ids: allPlaylists[i].songIDs, comment: allPlaylists[i].comment)
        if let name, before != after { steps.append(Step(name: name, what: .playlist(id, before: before, after: after))); if steps.count > 50 { steps.removeFirst() } }
        if isKept(QueueSource(.playlist, id: id, title: "")) { Task { await loadByItself() } }
    }
    /// At the end, or in front of the song at `index`.
    public func add(_ songs: [Song], to id: String, at index: Int? = nil) {
        if theirs.contains(where: { $0.id == id && $0.takesSongs }) {
            guard !songs.isEmpty else { return }
            add(songs.map(\.id), toTheirs: id); return step("Add", .theirs(id, added: songs.map(\.id), removed: []))
        }
        changePlaylist(id, "Add") { $0.songIDs.insert(contentsOf: songs.map(\.id), at: min(index ?? $0.songIDs.count, $0.songIDs.count)) }
    }
    /// By place, because a song can be in a playlist twice.
    public func removeSongs(at places: IndexSet, from id: String) {
        if let p = theirs.first(where: { $0.id == id }) {
            let gone = remove(places, fromTheirs: p)
            return gone.isEmpty ? () : step("Remove", .theirs(id, added: [], removed: gone))
        }
        changePlaylist(id, "Remove") { p in p.songIDs = p.songIDs.enumerated().filter { !places.contains($0.offset) }.map(\.element) }
    }
    private func step(_ name: String, _ what: Step.What) { steps.append(Step(name: name, what: what)); if steps.count > 50 { steps.removeFirst() } }
    /// Moves songs in front of the one at `index`, counted before the move.
    public func moveSongs(at places: IndexSet, to index: Int, in id: String) {
        changePlaylist(id, "Move") { p in
            p.songIDs = SavedPlaylist.moved(p.songIDs, places, to: index)
        }
    }
    /// The song that plays and the ones added by hand, in that order.
    @discardableResult public func saveQueue(as name: String) -> SavedPlaylist {
        makePlaylist(name, ((queue.current.map { [$0] } ?? []) + queue.added).compactMap { catalogue.song($0.songID) })
    }
    /// What another device changed in the meantime stays.
    func restore(_ id: String, _ before: Step.Songs, _ after: Step.Songs) {
        changePlaylist(id, nil) {
            if $0.name == after.name { $0.name = before.name }
            if $0.comment == after.comment { $0.comment = before.comment }
            $0.songIDs = SavedPlaylist.merge(base: after.ids, mine: before.ids, theirs: $0.songIDs)
        }
    }
    public func deletePlaylist(_ id: String) async {
        guard let p = allPlaylists.first(where: { $0.id == id && !$0.isReadOnly }) else { return }
        await release(QueueSource(.playlist, id: id, title: p.name))
        changePlaylist(id, nil) { $0.isDeleted = true }
        steps.removeAll { if case .playlist(id, _, _) = $0.what { true } else { false } }
        forget(id)
    }

    private func playlistsChanged() {
        savePlaylists()
        // A moment later, so that adding ten songs in a row is one change for the server.
        sending?.cancel()
        sending = Task {
            try? await Task.sleep(for: .milliseconds(500))
            // In a task of its own: the next change may cancel the waiting, but never a transfer.
            if !Task.isCancelled, connection == .connected { Task { await syncPlaylists() } }
        }
    }
    private func savePlaylists() { Task { await playlistsFile.save(allPlaylists) } }

    // MARK: With the server

    /// Sends what changed here and fetches what changed there. One run at a time: whoever asks in the middle gets another
    /// round and waits for it, so what was there when they asked is sent when this returns.
    func syncPlaylists() async {
        if let syncing { syncsAgain = true; await syncing.value; return }
        let run = Task { await syncRounds() }
        syncing = run
        await run.value
    }

    private func syncRounds() async {
        defer { syncing = nil }
        // The limit is for a server that never gives back what it was given.
        for _ in 0..<5 {
            syncsAgain = false
            guard let client, !prefersOffline, !Task.isCancelled else { return }
            let before = allPlaylists
            defer { if before != allPlaylists { savePlaylists() } }
            do { try await exchange(client) } catch { return }
            if !syncsAgain { return }
        }
    }

    private func edit(_ id: String, _ body: (inout SavedPlaylist) -> Void) { if let i = allPlaylists.firstIndex(where: { $0.id == id }) { body(&allPlaylists[i]) } }
    private static func version(_ p: Playlist) -> SavedPlaylist.Version { .init(id: p.id, name: p.name, songIDs: p.songs.map(\.id), comment: p.comment.flatMap { $0.isEmpty ? nil : $0 }, changed: p.changed) }

    private func exchange(_ client: Client) async throws {
        let writes = client.access != .readOnly
        // Asked before the playlists: without the name, other people's would come in.
        if account == nil { account = try await client.accountName() ?? "" }
        let user = account ?? "", all = try await client.playlists()
        let listed = all.filter { $0.belongs(to: user) }
        await leave(Set(all.filter { !$0.belongs(to: user) }.map(\.id)))
        let known = Set(allPlaylists.compactMap(\.server?.id))
        for p in allPlaylists {
            do {
                if let s = p.server {
                    guard let there = listed.first(where: { $0.id == s.id }) else { gone(p.id); continue }
                    if p.isDeleted {
                        guard writes else { continue }
                        try await client.deletePlaylist(id: s.id); allPlaylists.removeAll { $0.id == p.id }
                    } else if p.isWaiting || there.changed != s.changed || there.name != s.name || (there.comment ?? "") != (s.comment ?? "") || there.songCount != s.songIDs.count || there.isReadOnly != p.isReadOnly {
                        edit(p.id) { $0.isReadOnly = there.isReadOnly }
                        try await update(p.id, s, client, writes: writes && !there.isReadOnly)
                    }
                } else if writes {
                    if p.isDeleted, !p.wasSent { allPlaylists.removeAll { $0.id == p.id } } else { try await create(p, client, listed.filter { !known.contains($0.id) }) }
                }
            } catch ClientError.notFound { gone(p.id) }
            catch ClientError.notAllowed {
                // Not ours to change, whatever the list said. Back to what the server has.
                edit(p.id) { if let s = $0.server { $0.name = s.name; $0.songIDs = s.songIDs; $0.comment = s.comment; $0.isDeleted = false }; $0.isReadOnly = true }
            }
        }
        let taken = known.union(allPlaylists.compactMap(\.server?.id))
        for l in listed where !taken.contains(l.id) {
            let v = Self.version(try await client.playlist(id: l.id))
            allPlaylists.append(SavedPlaylist(id: l.id, name: v.name, songIDs: v.songIDs, comment: v.comment, isReadOnly: l.isReadOnly, server: v))
        }
    }

    /// Other people's playlists, which earlier versions showed. They only go from this device, with whatever was changed here.
    private func leave(_ others: Set<String>) async {
        for p in allPlaylists where p.server.map({ others.contains($0.id) }) ?? false {
            allPlaylists.removeAll { $0.id == p.id }; forget(p.id)
            steps.removeAll { if case .playlist(p.id, _, _) = $0.what { true } else { false } }
            await release(QueueSource(.playlist, id: p.id, title: p.name))
        }
    }

    private func update(_ id: String, _ old: SavedPlaylist.Version, _ client: Client, writes: Bool) async throws {
        let there = Self.version(try await client.playlist(id: old.id))
        edit(id) {
            let ours = $0.sent
            $0.settle(on: there, since: (ours?.name == there.name ? there.name : old.name, ours?.songIDs == there.songIDs ? there.songIDs : old.songIDs, ours?.comment == there.comment ? there.comment : old.comment)); $0.sent = nil
        }
        guard writes, let sent = allPlaylists.first(where: { $0.id == id }), sent.isWaiting, !sent.isDeleted else { return }
        edit(id) { $0.sent = .init(id: old.id, name: sent.name, songIDs: sent.songIDs, comment: sent.comment, changed: nil) }
        let isLonger = sent.songIDs.starts(with: there.songIDs)
        if sent.name != there.name || sent.comment != there.comment || isLonger || sent.songIDs.isEmpty {
            try await client.updatePlaylist(id: old.id, name: sent.name == there.name ? nil : sent.name, comment: sent.comment == there.comment ? nil : sent.comment ?? "", add: isLonger ? Array(sent.songIDs.dropFirst(there.songIDs.count)) : [],
                                            removeIndexes: sent.songIDs.isEmpty ? Array(there.songIDs.indices) : [])
        }
        if !isLonger, !sent.songIDs.isEmpty { try await client.replacePlaylist(id: old.id, songIDs: sent.songIDs) }
        let now = Self.version(try await client.playlist(id: old.id))
        edit(id) { $0.settle(on: now, since: (sent.name, sent.songIDs, sent.comment)); $0.sent = nil }
    }

    private func create(_ p: SavedPlaylist, _ client: Client, _ unknown: [Playlist]) async throws {
        var found: Playlist?
        if p.wasSent {
            for u in unknown where u.name == p.name && found == nil { let full = try await client.playlist(id: u.id); if p.songIDs.starts(with: full.songs.map(\.id)) { found = full } }
        }
        edit(p.id) { $0.wasSent = true }
        let v: SavedPlaylist.Version
        if let found { v = Self.version(found) } else { v = Self.version(try await client.playlist(id: try await client.createPlaylist(name: p.name, songIDs: p.songIDs).id)) }
        edit(p.id) { $0.settle(on: v, since: found == nil ? (p.name, p.songIDs, v.comment) : (v.name, v.songIDs, v.comment)) }
        if allPlaylists.first(where: { $0.id == p.id })?.isWaiting == true { syncsAgain = true }
    }

    /// Deleted on another device. Changes made here that nobody has seen bring it back as a new one.
    private func gone(_ id: String) {
        guard let p = allPlaylists.first(where: { $0.id == id }) else { return }
        if p.isWaiting, !p.isDeleted, !p.isReadOnly { edit(id) { $0.server = nil; $0.wasSent = false }; syncsAgain = true }
        else { allPlaylists.removeAll { $0.id == id }; forget(id) }
    }
}
