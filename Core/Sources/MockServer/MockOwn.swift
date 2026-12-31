import Foundation

/// The little of Navidrome's own interface that needle reads: plays with their time, and ratings.
extension MockNavidrome {
    func own(_ r: Request, body: Data, knobs: State) -> HTTPResponse {
        func answer(_ status: Int, _ j: Any) -> HTTPResponse { var a = HTTPResponse(status: status, type: "application/json", body: try! JSONSerialization.data(withJSONObject: j)); a.ranges = false; return a }
        guard knobs.own, case .password(let user, let password) = signIn else { return HTTPResponse(status: 404, type: "text/plain", body: Data("404 page not found\n".utf8)) }
        if r.path.hasSuffix("/auth/login") {
            let j = (try? JSONSerialization.jsonObject(with: body)) as? [String: String]
            guard r.method == "POST", !knobs.rejected, j?["username"] == user, j?["password"] == password else { return answer(401, ["error": "Invalid username or password"]) }
            return answer(200, ["token": "mock-token", "username": user])
        }
        guard r.headers.contains(where: { $0.key.lowercased() == "x-nd-authorization" && $0.value == "Bearer mock-token" }) else { return answer(401, ["error": "Not authenticated"]) }
        var rows: [[String: Any]]
        switch r.endpoint {
        case "scrobble":
            rows = knobs.writes.scrobbles.enumerated().filter { $0.element.submission }.map { ["id": $0.offset + 1, "mediaFileId": $0.element.songID, "submissionTime": ($0.element.time ?? 0) / 1000] }
            if r.value("_order") == "DESC" { rows.reverse() }
        case "song": rows = library.songs.filter { knobs.writes.ratings[$0.id] != nil }.map { ["id": $0.id, "title": $0.title, "rating": knobs.writes.ratings[$0.id]!] }.sorted { ($0["id"] as! String) < ($1["id"] as! String) }
        case "artist": rows = library.artists.filter { knobs.writes.ratings[$0.id] != nil }.map { ["id": $0.id, "name": $0.name, "rating": knobs.writes.ratings[$0.id]!] }
        default: return answer(404, ["error": "not found"])
        }
        let start = Int(r.value("_start") ?? "") ?? 0, end = Int(r.value("_end") ?? "") ?? rows.count
        return answer(200, Array(rows.dropFirst(start).prefix(max(0, end - start))))
    }
}
