import Foundation
import Library
import MockServer
import OpenSubsonic
import Storage
import Testing

private func fetched() async throws -> (MockNavidrome, Client, CatalogueStore, Catalogue) {
    let mock = MockNavidrome(signIn: .password(user: "demo", password: "demo"))
    let client = Client(server: try await mock.start(), credentials: .password(user: "demo", password: "demo"))
    let store = try CatalogueStore(folder: FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)"))
    let c = try #require(try await store.refresh(from: client, current: Catalogue()))
    return (mock, client, store, c)
}

@Suite struct LibraryTests {
    @Test func theWholeLibraryIsThereWithoutAServer() async throws {
        let (mock, client, store, c) = try await fetched()
        #expect(c.albums.count >= 28 && c.songCount > 200)
        #expect(c.albums.allSatisfy { !$0.songs.isEmpty })
        // Nothing changed, so nothing is fetched again.
        #expect(try await store.refresh(from: client, current: c) == nil)
        mock.setReachable(false)
        let again = await store.load()
        #expect(again.albums == c.albums && again.scanned == c.scanned)
        await #expect(throws: ClientError.self) { try await store.refresh(from: client, current: again) }
    }

    @Test func twoEditionsKeepTheirOrder() async throws {
        let (_, _, _, c) = try await fetched()
        let names = c.albums.map { ($0.artist ?? "") + $0.name + String($0.year ?? 0) }
        #expect(Set(names).count < names.count, "the invented library has no two editions left")
        for _ in 0..<20 {
            let again = Catalogue(albums: c.albums.shuffled())
            #expect(again.albums.map(\.id) == c.albums.map(\.id))
            #expect(again.artists.map(\.id) == c.artists.map(\.id))
        }
    }

    @Test func searchFindsByBeginningsInAnyOrder() async throws {
        let (_, _, _, c) = try await fetched()
        func names(_ q: String) -> [String] { c.search(q).compactMap { if case .album(let id) = $0 { c.album(id)?.name } else { nil } } }
        #expect(names("mar gl") == ["Glasshouse Weather"])
        #expect(names("LOW sun") == ["Low Sun Motel"])
        #expect(names("mares pequenas") == ["Marés Pequenas"])
        #expect(names("snolykta") == ["Snölykta"])
        #expect(names("切手") == ["夜明けの切手"])
        #expect(names("asshouse").isEmpty)
        #expect(c.search("  ").isEmpty)
        guard case .artist = try #require(c.search("vesper").first) else { Issue.record("The artist should come first"); return }
    }

    @Test func songsWithTheTitleComeFirst() async throws {
        let (_, _, _, c) = try await fetched()
        let salt = c.songs(matching: "salt")
        #expect(salt.first?.title.hasPrefix("Salt") == true && salt.contains { $0.artist == "Saltmarsh Cartographers" })
        #expect(salt.lastIndex { $0.title.hasPrefix("Salt") }! < salt.firstIndex { !$0.title.contains("Salt") }!)
        #expect(c.songs(matching: "weather odile").allSatisfy { $0.artist == "Odile Marrow" } && c.songs(matching: " ").isEmpty)
    }

    @Test func artistsAreSortedAndHoldTheirAlbums() async throws {
        let (_, _, _, c) = try await fetched()
        #expect(c.artists.map(\.sortName) == c.artists.map(\.sortName).sorted())
        #expect(c.artists.reduce(0) { $0 + $1.albumIDs.count } == c.albums.count)
        let paper = try #require(c.artists.first { $0.name == "The Paper Meridians" })
        #expect(c.albums(by: paper).map(\.name) == ["Low Sun Motel", "The Long Way Round the Reservoir"])
    }

    @Test func thePileHasTheLastAlbumOnTop() {
        var h = History(); let t = Date(timeIntervalSince1970: 1_000_000)
        for (i, a) in ["a", "a", "b", "c", "a"].enumerated() { h.add(.init(songID: "\(i)", albumID: a, at: t + Double(i), isWhole: true)) }
        #expect(h.recentAlbums() == ["a", "c", "b"])
        #expect(h.neglected(["a", "b", "c", "d"]) == ["d", "b", "c", "a"])
        #expect(h.neglected(["a", "b", "d"], known: ["d": t + 100]) == ["b", "a", "d"])
    }

    @Test func whatIsLoadedByItself() async throws {
        let (_, _, _, c) = try await fetched()
        let kept = c.albums[0].songs, recent = c.albums[1].songs, older = c.albums[2].songs
        func size(_ s: [Song]) -> Int { s.reduce(0) { $0 + $1.ref.estimatedSize(of: .original) } }
        let opus = Rendition.transcoded(.opus, kbps: 192)
        let p = LoadPlan(kept: kept + kept.prefix(2), keepAs: opus, recent: [recent, older], here: [:], room: size(recent) + size([older[0]]))
        // Each song once, kept ones first, then what was put on last as far as there's room.
        #expect(p.songs.filter(\.isKept).map(\.song.id) == kept.map(\.id))
        #expect(p.songs.filter { !$0.isKept }.map(\.song.id) == recent.map(\.id) + [older[0].id])
        let here = Dictionary(uniqueKeysWithValues: recent.map { ($0.id, Rendition.original) })
        #expect(LoadPlan(kept: [], keepAs: opus, recent: [recent], here: here, room: .max).songs.isEmpty)
    }

    @Test func coversComeFromDiskWhenTheServerIsGone() async throws {
        let (mock, client, _, c) = try await fetched()
        let covers = try CoverStore(folder: FileManager.default.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)"))
        let ids = c.albums.prefix(5).compactMap(\.coverArt)
        await covers.fill(ids, from: client)
        mock.setReachable(false)
        for id in ids { #expect(await covers.cover(id, .small, from: client) != nil) }
        // The full size isn't here, so the small one stands in.
        #expect(await covers.cover(ids[0], .full, from: client) == covers.onDisk(ids[0], .small))
    }
}
