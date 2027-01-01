import Foundation

/// What needle's server and the plugin in Navidrome do for sharing, in small. Whoever is signed in is `demo`.
struct MockShares: Sendable {
    struct Member: Sendable { var user: String, role: String, seen: [String] }
    struct Share: Sendable { var playlist: String, owner: String, with: [Member], added: [(song: String, by: String)] = [] }
    /// Small names and how people are called.
    var people: [(user: String, name: String)], all: [Share] = [], isAway = false

    func name(_ u: String) -> String { people.first { $0.user == u }?.name ?? u }
}

extension MockNavidrome {
    /// A server where playlists can be shared with these people. Nil is one that knows nothing about it.
    public func setSharing(with people: [String]?) { state.with { $0.shares = people.map { p in MockShares(people: p.map { ($0.lowercased(), $0) }) } } }
    /// The plugin doesn't answer.
    public func setSharingAway(_ on: Bool) { state.with { $0.shares?.isAway = on } }
    /// Somebody else's playlist, shared with whoever is signed in. They've seen it, except for what comes later.
    @discardableResult public func share(_ name: String, from owner: String, role: String = "add", songs: [String]) -> String {
        let id = MockLibrary.id("playlist:\(name):\(owner)"), now = Date()
        state.with {
            $0.writes.playlists.append(.init(id: id, name: name, comment: "", isPublic: false, songIDs: songs, created: now, changed: now, owner: owner.lowercased()))
            $0.shares?.all.append(.init(playlist: id, owner: owner.lowercased(), with: [.init(user: "demo", role: role, seen: songs)]))
        }
        return id
    }
    /// Somebody else puts songs into a playlist, on their own device.
    public func add(_ songs: [String], to playlist: String, as user: String) {
        state.with { s in
            guard let i = s.writes.playlists.firstIndex(where: { $0.id == playlist }) else { return }
            s.writes.playlists[i].songIDs += songs; s.writes.playlists[i].changed = .now
            guard let k = s.shares?.all.firstIndex(where: { $0.playlist == playlist }), s.writes.playlists[i].owner != user.lowercased() else { return }
            s.shares?.all[k].added += songs.map { ($0, user.lowercased()) }
        }
    }
    /// The owner doesn't share it any longer.
    public func stopSharing(_ playlist: String) { state.with { $0.shares?.all.removeAll { $0.playlist == playlist } } }
    /// Who may do what: "ben add".
    public func sharing(_ playlist: String) -> [String] { state.with { $0.shares?.all.first { $0.playlist == playlist }?.with.map { "\($0.user) \($0.role)" } ?? [] } }

    func shares(_ q: HTTPRequest) -> HTTPResponse? {
        guard q.path.hasSuffix("/shares"), state.with({ $0.shares != nil }) else { return nil }
        guard q.headers["x-needle"] != nil else { return HTTPResponse(status: 403) }
        return state.with { s in
            guard var x = s.shares, !x.isAway else { return HTTPResponse(status: 503) }
            defer { s.shares = x }
            if q.method == "POST" {
                guard let w = (try? JSONSerialization.jsonObject(with: q.body)) as? [String: Any], let what = w["do"] as? String, let id = w["playlist"] as? String, let p = s.writes.playlists.firstIndex(where: { $0.id == id }) else { return HTTPResponse(status: 404) }
                let code = Self.carryOut(what, w, &x, &s.writes.playlists[p])
                guard code == 200 else { return HTTPResponse(status: code) }
            }
            return HTTPResponse(type: "application/json", body: (try? JSONSerialization.data(withJSONObject: Self.shown(x, s.writes.playlists))) ?? Data())
        }
    }

    private static func carryOut(_ what: String, _ w: [String: Any], _ x: inout MockShares, _ p: inout Playlist) -> Int {
        let songs = w["songs"] as? [String] ?? [], with = w["with"] as? String ?? "", role = w["role"] as? String ?? ""
        let i = x.all.firstIndex { $0.playlist == p.id }
        if what == "share" {
            guard p.owner == "demo", x.people.contains(where: { $0.user == with }) else { return 403 }
            let k = i ?? x.all.count
            if i == nil { x.all.append(.init(playlist: p.id, owner: "demo", with: [])) }
            if let m = x.all[k].with.firstIndex(where: { $0.user == with }) { x.all[k].with[m].role = role } else { x.all[k].with.append(.init(user: with, role: role, seen: p.songIDs)) }
            return 200
        }
        guard let i else { return 404 }
        if what == "stop" {
            guard x.all[i].owner == "demo" else { return 403 }
            x.all[i].with.removeAll { $0.user == with }; if x.all[i].with.isEmpty { x.all.remove(at: i) }
            return 200
        }
        guard let m = x.all[i].with.firstIndex(where: { $0.user == "demo" }) else { return 404 }
        switch what {
        case "leave": x.all.remove(at: i)
        case "seen": x.all[i].with[m].seen = p.songIDs
        case "add":
            guard x.all[i].with[m].role == "add" else { return 403 }
            p.songIDs += songs; p.changed = .now; x.all[i].added += songs.map { ($0, "demo") }
        case "remove":
            let by = Self.by(x.all[i], p.songIDs), at = w["index"] as? Int ?? -1
            guard let song = songs.first, let n = by.indices.contains(at) && p.songIDs[at] == song && by[at] == "demo" ? at : by.indices.last(where: { p.songIDs[$0] == song && by[$0] == "demo" }) else { return 403 }
            p.songIDs.remove(at: n); p.changed = .now
            if let a = x.all[i].added.lastIndex(where: { $0.song == song && $0.by == "demo" }) { x.all[i].added.remove(at: a) }
        default: return 400
        }
        return 200
    }
    private static func by(_ s: MockShares.Share, _ songs: [String]) -> [String] {
        var left = s.added, out = songs.map { _ in "" }
        for i in songs.indices.reversed() { if let k = left.lastIndex(where: { $0.song == songs[i] }) { out[i] = left.remove(at: k).by } }
        return out
    }
    private static func shown(_ x: MockShares, _ lists: [Playlist]) -> [String: Any] {
        func person(_ u: String) -> [String: Any] { ["user": u, "name": x.name(u)] }
        var mine: [[String: Any]] = [], theirs: [[String: Any]] = []
        for s in x.all {
            guard let p = lists.first(where: { $0.id == s.playlist }) else { continue }
            if s.owner == "demo" {
                mine.append(["playlist": p.id, "with": s.with.map { m in person(m.user).merging(["role": m.role, "added": s.added.count { $0.by == m.user }]) { $1 } }, "by": s.added.map { ["song": $0.song, "by": $0.by] }])
            } else if let m = s.with.first(where: { $0.user == "demo" }) {
                let by = by(s, p.songIDs); var known = m.seen.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }, fresh: [Int] = []
                for (i, id) in p.songIDs.enumerated() { known[id, default: 0] -= 1; if known[id]! < 0, by[i] != "demo" { fresh.append(i) } }
                theirs.append(["playlist": p.id, "owner": person(s.owner), "role": m.role, "name": p.name, "comment": p.comment, "changed": "", "songs": p.songIDs, "by": by, "fresh": fresh])
            }
        }
        return ["canShare": true, "people": x.people.map { person($0.user) }, "mine": mine, "theirs": theirs]
    }
}

extension MockNavidrome {
    /// Ids of some songs, each by somebody else if possible.
    public func songs(_ n: Int) -> [String] {
        var seen = Set<String>(), out: [String] = []
        for s in library.songs where out.count < n && seen.insert(s.artists.first ?? "").inserted { out.append(s.id) }
        return out + library.songs.lazy.map(\.id).filter { !out.contains($0) }.prefix(n - out.count)
    }
}
