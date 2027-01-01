@testable import AppCore
import Foundation
import MockServer
import OpenSubsonic
import Playback
import Testing

/// needle on two devices of one account, and a server that passes words between them.
@MainActor @Suite struct DevicesTests {
    /// The second one is the television.
    private func two() async throws -> (Bench, AppModel, AppModel) {
        let b = try await Bench(); b.mock.setLive(true)
        let me = try await b.signedIn(speed: 1), tv = try await b.open(b.folder.appending(path: "tv"), speed: 1)
        #expect(await tv.use(b.server, secret: "demo") == nil)
        me.watch(every: .seconds(60)); tv.watch(every: .seconds(60))
        #expect(await soon { me.devices.count == 1 && tv.devices.count == 1 })
        return (b, me, tv)
    }
    private func same(_ a: AppCore.PlayQueue, _ b: AppCore.PlayQueue) -> Bool { a.wire == b.wire }

    @Test func oneControlsTheOther() async throws {
        let (b0, me, tv) = try await two(); defer { b0.mock.stop() }
        let a = tv.catalogue.albums[0], b = tv.catalogue.albums[1]
        await tv.play(a)
        #expect(await soon { me.elsewhere?.now?.title == a.songs[0].title })
        await me.control(try #require(me.elsewhere))
        #expect(await soon { me.isFarKnown && same(me.queue, tv.ownQueue) && me.isPlaying })
        #expect(me.currentSong?.id == a.songs[0].id && me.ownQueue.isEmpty && me.soundPath == nil)

        await me.pause(); #expect(!me.isPlaying)
        #expect(await soon { !tv.isPlaying })
        await me.next()
        #expect(await soon { tv.currentSong?.id == a.songs[1].id && same(me.queue, tv.ownQueue) })
        await me.play(b, from: b.songs.last)
        #expect(await soon { tv.currentSong?.id == b.songs.last?.id && tv.isPlaying })
        #expect(me.ownQueue.isEmpty && !me.ownIsPlaying && tv.recent.first?.id == b.id)

        await me.setRepeat(.one); await me.addToQueue([a.songs[0]])
        #expect(await soon { tv.now.repeat == .one && tv.queue.added.map(\.songID) == [a.songs[0].id] })
        await me.undo()
        #expect(await soon { tv.queue.added.isEmpty })
        // What's done over there shows here.
        await tv.addToQueue([a.songs[0]]); await tv.pause()
        #expect(await soon { me.queue.added.count == 1 && !me.isPlaying })
        await me.clearQueue()
        #expect(await soon { tv.queue.isEmpty && tv.now.phase == .stopped })
    }

    @Test func theMusicMovesAlongAndBack() async throws {
        let (b0, me, tv) = try await two(); defer { b0.mock.stop() }
        let a = me.catalogue.albums[0]
        await me.play(a)
        #expect(await soon { me.now.phase == .playing })
        await me.pause(); await me.seek(to: 2); await me.resume()
        let mine = me.queue
        #expect(await soon { tv.elsewhere != nil })
        await me.control(try #require(me.devices.first))
        #expect(!me.ownIsPlaying && me.isPlaying)
        #expect(await soon { tv.isPlaying && same(tv.ownQueue, mine) })
        await me.pause()
        #expect(await soon { !tv.isPlaying && me.now.phase == .paused && abs(tv.position() - me.position()) < 0.5 })
        let at = tv.position(); #expect(at >= 2)
        await me.resume(); await me.pause()
        await me.bringHere()
        #expect(me.controlled == nil && same(me.queue, mine))
        #expect(await soon { me.now.phase == .paused && me.position() >= 2 && !tv.isPlaying })
    }

    @Test func aDeviceThatLeavesGivesThisOneBack() async throws {
        let (b0, me, tv) = try await two(); defer { b0.mock.stop() }
        let a = me.catalogue.albums[0]
        await me.addToQueue([a.songs[0]])
        await tv.play(a)
        #expect(await soon { me.elsewhere != nil })
        await me.control(try #require(me.elsewhere))
        #expect(await soon { me.isFarKnown })
        tv.stop()
        #expect(await soon { me.controlled == nil })
        #expect(me.notice?.text.contains("is gone") == true && me.queue.current?.songID == a.songs[0].id && !me.isPlaying)
    }

    @Test func nothingHappensWithoutSuchAServer() async throws {
        let b = try await Bench(), me = try await b.signedIn()
        me.watch(every: .seconds(60))
        #expect(await soon { b.mock.requests.contains { $0.endpoint == "live" } })
        try await Task.sleep(for: .milliseconds(200))
        #expect(!me.isLinked && me.devices.isEmpty && me.elsewhere == nil)
        #expect(b.mock.requests.count { $0.endpoint == "live" } == 1)
    }

    @Test func aWrongPasswordFindsNobody() async throws {
        let b = try await Bench(); b.mock.setLive(true)
        let me = try await b.signedIn()
        let link = Link(Device(id: "stranger-1", name: "Stranger", kind: .phone))
        var news: [String] = []
        link.onNews = { news.append("\($0)") }
        link.use(b.server.address.appending(path: "live"), header: Credentials.password(user: "demo", password: "wrong").header)
        #expect(await soon { !news.isEmpty })
        #expect(news == ["lost(isUnknown: true)"]); link.hangUp(); _ = me
    }

    @Test func theToyDoesAsItsTold() async throws {
        let b = try await Bench(), me = try await b.signedIn(), songs = me.catalogue.albums[0].songs
        b.mock.addDevice(name: "Living Room", songs: songs.map { ($0.id, $0.title, $0.artist ?? "") }, at: 1)
        me.watch(every: .seconds(60))
        #expect(await soon { me.elsewhere?.name == "Living Room" })
        await me.control(try #require(me.elsewhere))
        #expect(await soon { me.isFarKnown && me.queue.upcoming.count == songs.count - 1 && !me.hasVolume })
        await me.next(); await me.pause()
        #expect(await soon { me.devices.first?.now?.title == songs[1].title && me.devices.first?.now?.playing == false })
        #expect(b.mock.wishes == ["next", "pause"])
        b.mock.removeDevice()
        #expect(await soon { me.controlled == nil })
    }

    /// The same words the web player's page sends and expects.
    @Test func theWordsAreTheOnesOfTheWebPlayer() throws {
        let id = "0b5c1d9e-0000-4000-8000-00000000000a"
        let text = #"{"from":"web-page-1","age":1200,"state":{"v":1,"phase":"playing","position":12.5,"repeat":"all","volume":0.5,"done":{"me":3},"queue":{"source":{"kind":"playlist","id":"p1","title":"Sunday"},"shuffled":false,"played":[],"current":[["\#(id)","s1",0,4]],"added":[["\#(id)","s2",1,0]],"rest":[]}}}"#
        let t = try JSONDecoder().decode(Wire.Told.self, from: Data(text.utf8))
        #expect(t.state.queue.current.first?.song == "s1" && t.state.queue.added.first?.isAdded == true && t.state.done["me"] == 3 && t.state.queue.source?.kind == .playlist)
        let q = AppCore.PlayQueue(t.state.queue) { $0 == "s1" ? .unknown($0) : nil }
        #expect(q.current?.id == UUID(uuidString: id) && q.added.isEmpty)
        let again = try JSONEncoder().encode(Wire.Say(now: .some(nil), state: nil, follow: nil, to: "tv", wish: .init(n: 7, do: "arrange", queue: q.wire)))
        let o = try #require(JSONSerialization.jsonObject(with: again) as? [String: Any]), w = try #require(o["do"] as? [String: Any])
        #expect(o["now"] is NSNull && o["state"] == nil && o["to"] as? String == "tv" && w["do"] as? String == "arrange" && w["n"] as? Int == 7 && w["position"] == nil)
        #expect(((w["queue"] as? [String: Any])?["current"] as? [[Any]])?.first?.first as? String == id)
    }
}
