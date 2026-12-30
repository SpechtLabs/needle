import Foundation
import Testing
@testable import MockServer
@testable import OpenSubsonic

@Suite struct WriteTests {
    @Test func personalAccessIsForWhatSomebodyDoesInTheApp() async throws {
        let (mock, client) = try await setUp(access: .personal)
        let p = try await client.createPlaylist(name: "Mine", songIDs: [])
        #expect(mock.playlists.contains { $0.id == p.id })
        let song = try await client.song(on: "Slack Water")
        try await client.star(songs: [song.id]); #expect(mock.stars.contains(song.id))
        try await client.unstar(songs: [song.id]); #expect(!mock.stars.contains(song.id))
        #expect(await failure { try await client.star(albums: [song.albumID!]) } == .readOnly)
        try await client.setRating(id: song.id, rating: 3); #expect(mock.ratings[song.id] == 3)
        try await client.scrobble([.init(songID: song.id)]); #expect(mock.scrobbles.count == 1)
        #expect(await failure { try await client.reportPlayback(songID: song.id, state: .playing, position: 1) } == .readOnly)
        #expect(await failure { try await client.savePlayQueue(songIDs: [song.id]) } == .readOnly)
    }

    @Test func readOnlySendsNothing() async throws {
        let (mock, client) = try await setUp()
        #expect(client.access == .readOnly)
        let many = (0..<500).map { "song\($0)" }
        let writes: [@Sendable () async throws -> Void] = [
            { try await client.scrobble([Play(songID: "a")]) },
            { try await client.scrobble([]) },
            { try await client.reportPlayback(songID: "a", state: .playing, position: 1) },
            { try await client.star(songs: ["a"]) },
            { try await client.unstar(albums: ["a"]) },
            { try await client.star() },
            { try await client.setRating(id: "a", rating: 3) },
            { _ = try await client.createPlaylist(name: "n", songIDs: many) },
            { try await client.updatePlaylist(id: "a", name: "n") },
            { try await client.deletePlaylist(id: "a") },
            { try await client.savePlayQueue(songIDs: many) },
            { try await client.savePlayQueue(songIDs: []) },
        ]
        for write in writes {
            #expect(await failure { try await write() } == .readOnly)
        }
        #expect(mock.requests.isEmpty)
    }

    @Test func starsRatingsAndPlays() async throws {
        let (mock, client) = try await setUp(access: .readWrite)
        let song = try await client.song(on: "Slack Water")
        try await client.star(songs: [song.id], albums: [song.albumID!], artists: [song.artistID!])
        #expect(mock.stars.isSuperset(of: [song.id, song.albumID!, song.artistID!]))
        #expect(try await client.song(id: song.id).starred != nil)
        try await client.unstar(songs: [song.id])
        #expect(!mock.stars.contains(song.id))
        try await client.setRating(id: song.id, rating: 4)
        #expect(mock.ratings[song.id] == 4)
        #expect(try await client.song(id: song.id).userRating == 4)

        let when = Date(timeIntervalSince1970: 1_700_000_000)
        try await client.scrobble([Play(songID: song.id, date: when), Play(songID: song.id)])
        try await client.scrobble([Play(songID: song.id)], submission: false)
        #expect(mock.scrobbles.map(\.submission) == [true, true, false])
        #expect(mock.scrobbles[0].time == 1_700_000_000_000 && mock.scrobbles[1].time != nil && mock.scrobbles[2].time == nil)
        #expect(try await client.song(id: song.id).playCount == (song.playCount ?? 0) + 2)

        try await client.reportPlayback(songID: song.id, state: .paused, position: 1.25, ignoreScrobble: true)
        #expect(mock.playbackReports == [.init(songID: song.id, state: "paused", positionMs: 1250, rate: 1, ignoreScrobble: true)])
        #expect(await failure { try await client.star(songs: ["nope"]) } == .notFound)
    }

    @Test func playlistsAndQueue() async throws {
        let (mock, client) = try await setUp(access: .readWrite)
        let ids = try await client.search("Salt Year", songCount: 4).songs.map(\.id)
        let made = try await client.createPlaylist(name: "New", songIDs: Array(ids.prefix(3)))
        try await client.updatePlaylist(id: made.id, name: "Renamed", comment: "c", isPublic: true, add: [ids[3]], removeIndexes: [0, 2])
        let now = try await client.playlist(id: made.id)
        #expect(now.name == "Renamed" && now.comment == "c" && now.isPublic && now.songs.map(\.id) == [ids[1], ids[3]])
        try await client.deletePlaylist(id: made.id)
        #expect(!mock.playlists.contains { $0.id == made.id })

        try await client.savePlayQueue(songIDs: [ids[0], ids[1], ids[0]], currentIndex: 2, position: 3.5)
        let queue = try await client.playQueue()
        #expect(queue.songs.map(\.id) == [ids[0], ids[1], ids[0]] && queue.currentIndex == 2 && queue.position == 3.5)
        #expect(queue.changedBy == "needle" && queue.changed != nil)
        try await client.savePlayQueue(songIDs: [])
        #expect(mock.playQueue == nil)
        #expect(try await client.playQueue().songs.isEmpty)
    }
}
