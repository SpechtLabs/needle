import Foundation
import Testing
@testable import MockServer
@testable import OpenSubsonic

@Suite struct ReadingTests {
    @Test func serverSaysWhatItIs() async throws {
        let (mock, client) = try await setUp()
        let info = try await client.ping()
        #expect(info.type == "navidrome" && info.isOpenSubsonic && info.apiVersion == "1.16.1")
        let names = try await client.extensions().map(\.name)
        #expect(Set(names).isSuperset(of: ["transcodeOffset", "formPost", "songLyrics", "indexBasedQueue", "transcoding",
                                           "playbackReport", "topSongsByArtistId", "apiKeyAuthentication"]))
        #expect(try await client.musicFolders().map(\.id) == ["1"])
        let scan = try await client.scanStatus()
        #expect(!scan.isScanning && scan.count > 250 && scan.lastScan != nil)
        #expect(mock.requests.first?.value("c") == "needle")
    }

    @Test func albumListsOfEveryType() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        for type in [AlbumListType.random, .newest, .highest, .frequent, .recent, .alphabeticalByName, .alphabeticalByArtist, .starred,
                     .byYear(from: 2000, to: 2010), .byGenre("Folk")] {
            let albums = try await client.albumList(type, size: 500)
            #expect(!albums.isEmpty, "\(type)")
        }
        let backwards = try await client.albumList(.byYear(from: 2010, to: 2000), size: 500).compactMap(\.year)
        #expect(backwards == backwards.sorted(by: >))
        let newest = try await client.albumList(.newest, size: 500).compactMap(\.created)
        #expect(newest == newest.sorted(by: >))
        let first = try await client.albumList(.alphabeticalByName, size: 5)
        let second = try await client.albumList(.alphabeticalByName, size: 5, offset: 5)
        #expect(first.count == 5 && second.count == 5 && Set(first).isDisjoint(with: second))
    }

    @Test func allAlbumsPagesThrough() async throws {
        let (mock, client) = try await setUp()
        var ids: [String] = []
        for try await album in client.allAlbums(pageSize: 7) { ids.append(album.id) }
        #expect(ids.count == 32 && Set(ids).count == 32)
        #expect(mock.requests.filter { $0.endpoint == "getAlbumList2" }.count == 5)
        var random = 0
        for try await _ in client.allAlbums(.random, pageSize: 10) { random += 1 }
        #expect(random == 10)
    }

    @Test func albumWithItsSongs() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let all = try await client.albumList(.alphabeticalByName, size: 500)
        let box = try await client.album(id: try #require(all.first { $0.name.hasPrefix("The Complete Allotment") }).id)
        #expect(box.songs.count == 40 && box.songCount == 40)
        #expect(box.discTitles.map(\.title) == ["Spring Sowing", "High Summer", "Windfalls", "Under Glass"])
        #expect(box.songs.last?.disc == 4 && box.songs.last?.track == 10)
        #expect(box.originalReleaseDate?.year == 2020 && box.originalReleaseDate?.month == 11)
        #expect(box.recordLabels == ["Shed Door Archive"] && box.releaseTypes == ["Album", "Compilation"])

        let japan = try #require(all.first { $0.version == "Japan edition" })
        #expect(japan.songCount == 14 && japan.name == "Salt Year")
        let bare = try #require(all.first { $0.name.hasPrefix("Untitled Demos") })
        #expect(bare.coverArt == nil && bare.genres.isEmpty && bare.originalReleaseDate == nil && bare.recordLabels.isEmpty)
        #expect(all.contains { $0.isCompilation && $0.artist == "Various Artists" })
        #expect(all.contains { $0.explicitStatus == .explicit })
    }

    @Test func songsCarryWhatAPlayerNeeds() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let hires = try await client.song(on: "Small Hours Almanac")
        #expect(hires.samplingRate == 96_000 && hires.bitDepth == 24 && hires.suffix == "flac" && hires.contentType == "audio/flac")
        #expect(hires.channelCount == 2 && (hires.duration ?? 0) >= 5 && (hires.size ?? 0) > 0 && (hires.bitRate ?? 0) > 0)
        #expect(hires.replayGain?.albumGain == -6.5 && hires.coverArt != nil && hires.created != nil && hires.genres.contains("Ambient"))
        let single = try await client.song(id: hires.id)
        #expect(single == hires)
        let lossy = try await client.song(on: "Night Ferry Timetable")
        #expect(lossy.bitDepth == nil && lossy.suffix == "aac" && lossy.contentType == "audio/aac" && lossy.replayGain == nil)
        let classical = try await client.song(on: "Vetterlind: The Estuary & Serenade for Low Strings", track: 2)
        #expect(classical.composer == "Anselm Vetterlind")
        #expect(classical.contributors.map(\.role) == ["composer", "conductor"])
        #expect(classical.movements.first?.number == 2 && classical.movements.first?.count == 4)
        #expect(classical.works.first?.contains("Estuary") == true)
        #expect(classical.artists.map(\.name) == ["Orchestra of the Eastern Locks", "Marta Oyelaran-Busch"])
    }

    @Test func artists() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let index = try await client.artists()
        let all = index.flatMap(\.artists)
        #expect(all.count >= 18 && index.map(\.name) == index.map(\.name).sorted())
        let meridians = try #require(all.first { $0.name == "The Paper Meridians" })
        #expect(index.first { $0.name == "P" }?.artists.contains(meridians) == true)
        let full = try await client.artist(id: meridians.id)
        #expect(full.albums.map(\.year) == [2006, 2011] && full.albumCount == 2 && full.sortName == "paper meridians")
    }

    @Test func searchSurvivesOddCharacters() async throws {
        let (mock, client) = try await setUp()
        for query in ["Kiln & Tide", "a+b=c?#%", "Sweet  Peas", "\"quoted\"", "../..", "🎻"] {
            mock.clearRequests()
            _ = try await client.search(query)
            #expect(mock.requests.last?.value("query") == query)
        }
        #expect(try await client.search("Kiln & Tide").artists.map(\.name) == ["Kiln & Tide"])
        #expect(try await client.search("snolykta").albums.map(\.name) == ["Snölykta"])
        #expect(try await client.search("夜明け").songs.isEmpty == false)
        #expect(try await client.search("no such thing at all") == SearchResult())
        let page = try await client.search("", songCount: 10, songOffset: 10)
        #expect(page.songs.count == 10)
    }

    @Test func playlistsAndStarred() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let lists = try await client.playlists()
        #expect(lists.count == 4 && lists.allSatisfy { $0.songs.isEmpty && $0.songCount > 0 })
        let one = try await client.playlist(id: try #require(lists.first).id)
        #expect(one.songs.count == one.songCount && one.changed != nil)
        let starred = try await client.starred()
        #expect(starred.artists.count == 2 && starred.albums.count == 3 && starred.songs.count == 3)
        #expect(starred.albums.allSatisfy { $0.starred != nil })
    }

    @Test func lyrics() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let synced = try #require(try await client.lyrics(songID: client.song(on: "Low Sun Motel", track: 4).id).first)
        #expect(synced.isSynced && synced.language == "eng" && synced.lines.first?.start == 8)
        #expect(synced.lines.compactMap(\.start) == synced.lines.compactMap(\.start).sorted())
        let plain = try #require(try await client.lyrics(songID: client.song(on: "Hedgerow Hymns").id).first)
        #expect(!plain.isSynced && plain.lines.allSatisfy { $0.start == nil })
        #expect(try await client.lyrics(songID: client.song(on: "Slack Water").id).isEmpty)
    }

    @Test func songPicks() async throws {
        let (mock, client) = try await setUp()
        _ = mock
        let artist = try #require(try await client.search("Vesper Lanes").artists.first)
        #expect(try await client.similarSongs(artistID: artist.id, count: 5).count == 5)
        #expect(try await client.knowsSounds())
        let song = try #require(try await client.randomSongs(size: 1).first), alike = try await client.soundsLike(songID: song.id, count: 6)
        #expect(alike.count == 6 && !alike.contains { $0.song.id == song.id } && alike.map(\.similarity) == alike.map(\.similarity).sorted(by: >))
        #expect(song.bpm ?? 0 > 0 && !song.moods.isEmpty)
        #expect(try await client.soundsLike(songID: "gone").isEmpty)
        let top = try await client.topSongs(artist: "ignored", artistID: artist.id)
        #expect(!top.isEmpty && top.allSatisfy { $0.artists.contains { $0.name == "Vesper Lanes" } })
        #expect(try await client.topSongs(artist: "Vesper Lanes", count: 3).count == 3)
        #expect(try await client.randomSongs(size: 7).count == 7)
        #expect(try await client.randomSongs(genre: "Classical", fromYear: 2008, toYear: 2008).count == 7)
        let genres = try await client.genres()
        #expect(genres.contains { $0.name == "Folk" && $0.songCount > 0 && $0.albumCount > 1 })
        #expect(try await client.playQueue().songs.isEmpty)
    }

    @Test func baseAddressWithAPath() async throws {
        let (mock, client) = try await setUp(path: "music")
        try await client.ping()
        #expect(mock.requests.last?.path == "/music/rest/ping")
        #expect(client.streamURL(songID: "x").path() == "/music/rest/stream")
    }

    @Test func longRequestsGoAsAForm() async throws {
        let (mock, client) = try await setUp(access: .readWrite)
        let ids = try await client.search("", songCount: 200).songs.map(\.id)
        mock.clearRequests()
        let made = try await client.createPlaylist(name: "Long & odd + name", songIDs: ids)
        #expect(made.songs.map(\.id) == ids && made.name == "Long & odd + name")
        #expect(mock.requests.map(\.endpoint) == ["getOpenSubsonicExtensions", "createPlaylist"])
        #expect(mock.requests.last?.method == "POST" && mock.requests.last?.values("songId") == ids)

        mock.setFormPost(false)
        _ = try await client.extensions()
        mock.clearRequests()
        _ = try await client.createPlaylist(name: "Again", songIDs: ids)
        #expect(mock.requests.map(\.method) == ["GET"])
        mock.clearRequests()
        try await client.deletePlaylist(id: made.id)
        #expect(mock.requests.map(\.method) == ["GET"])
    }

    @Test func transcodeDecision() async throws {
        let (mock, client) = try await setUp()
        let song = try await client.song(on: "Small Hours Almanac")
        let capabilities = ClientCapabilities(
            platform: "macOS", directPlayProfiles: [.init(containers: ["flac"], audioCodecs: ["flac"])],
            transcodingProfiles: [.init(container: "ogg", audioCodec: "opus")])
        let direct = try await client.transcodeDecision(songID: song.id, capabilities: capabilities)
        #expect(direct.canDirectPlay && direct.sourceStream?.audioSamplerate == 96_000)
        var small = capabilities
        small.maxAudioBitrate = 128_000
        let converted = try await client.transcodeDecision(songID: song.id, capabilities: small)
        #expect(!converted.canDirectPlay && converted.canTranscode && converted.transcodeStream?.codec == "opus")
        #expect(mock.requests.last?.method == "POST")
        let params = try #require(converted.transcodeParams)
        let (data, response) = try await load(client.transcodeStreamURL(songID: song.id, transcodeParams: params))
        #expect(response.statusCode == 200 && data.prefix(4) == Data("OggS".utf8))
        #expect(await failure { try await client.transcodeDecision(songID: "nope", capabilities: capabilities) } == .notFound)
    }
}
