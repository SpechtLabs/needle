@testable import AppCore
import Foundation
import MockServer
import OpenSubsonic
import Playback
import Suggestions
import Testing

/// Playlists from a description, with a server that only pretends to have a model.
@MainActor @Suite struct ComposerTests {
    private func begin(wait: Double = 0, pause: Double = 0) async throws -> (Bench, AppModel, Composer) {
        let b = try await Bench(); b.mock.setModel(true, wait: wait, pause: pause)
        let m = try await b.signedIn(speed: 1), c = m.composer
        c.pace = (.milliseconds(1), .milliseconds(1), .seconds(20))
        #expect(await soon { c.isPossible })
        return (b, m, c)
    }

    @Test func writesChangesAndSaves() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop() }
        c.compose("Something slow for a Sunday with tea")
        #expect(c.phase == .reading && c.draft?.title == "New playlist")
        #expect(await soon { !c.isBusy })
        let first = try #require(c.draft)
        #expect(first.name == "Slow Afternoon" && first.songIDs.count > 5 && Set(first.songIDs).count == first.songIDs.count && first.brought.isEmpty && c.wish.isEmpty)
        #expect(m.playlists.allSatisfy { $0.name != "Slow Afternoon" })

        c.compose("less loud"); #expect(await soon { !c.isBusy })
        let second = try #require(c.draft)
        #expect(second.turns.last?.added.count == second.turns.last?.gone.count && !second.brought.isEmpty && second.songIDs.count == first.songIDs.count)
        #expect(second.turns.last?.sentence == "\(second.brought.count) added, \(second.brought.count) taken out")
        await m.undo(); #expect(c.draft == first)

        c.rename("Tea"); c.move([0], to: 3); c.remove(at: [1])
        #expect(c.draft?.songIDs.count == first.songIDs.count - 1)
        await m.undo(); await m.undo(); #expect(c.draft?.songIDs == first.songIDs && c.draft?.name == "Tea")
        let id = try #require(c.saveDraft()), p = try #require(m.playlists.first { $0.id == id })
        #expect(p.name == "Tea" && p.songIDs == first.songIDs && c.draft == nil)
        #expect(await soon { b.mock.playlists.contains { $0.name == "Tea" } })
    }

    /// Nothing about the person goes along, and nothing somebody never wants to hear.
    @Test func sendsTheLibraryAndNothingElse() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop() }
        let bad = m.catalogue.albums[0].songs[0]
        m.rate([bad], 1)
        let list = m.makePlaylist("Kitchen, loud", Array(m.catalogue.albums[1].songs.prefix(2)))
        c.compose("a similar vibe to kitchen loud"); #expect(await soon { !c.isBusy })
        let sent = try #require(b.mock.questions.first.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(Set(sent.keys) == ["mode", "wish", "before", "name", "list", "count", "lists", "albums"])
        let songs = (sent["albums"] as? [[String: Any]] ?? []).flatMap { $0["songs"] as? [[String: Any]] ?? [] }
        #expect(songs.count == m.catalogue.songCount - 1 && !songs.contains { $0["id"] as? String == bad.id } && Set(songs.flatMap(\.keys)) == ["id", "title", "artist", "seconds"])
        #expect((sent["lists"] as? [[String: Any]])?.first?["songs"] as? [String] == list.songIDs)
    }

    @Test func wordsSurviveWhateverGoesWrong() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        for (code, kind) in [("budget", ComposeEvent.Trouble.budget), ("refused", .refused), ("what", .failed)] {
            b.mock.setModelTrouble(code); c.wish = "slow"; c.compose(c.wish); #expect(await soon { !c.isBusy })
            #expect(c.trouble?.kind == kind && c.draft == nil && c.wish == "slow")
        }
        b.mock.setModelTrouble(nil)
        c.compose("nothing at all"); #expect(await soon { !c.isBusy }); #expect(c.trouble?.kind == .nothing && c.draft == nil)
        c.compose("slow"); #expect(await soon { !c.isBusy })
        let d = c.draft
        b.mock.setModelTrouble("failed"); c.compose("warmer"); #expect(await soon { !c.isBusy })
        #expect(c.draft == d && c.change == "warmer" && c.trouble?.kind == .failed)
    }

    @Test func stopsWhereItIs() async throws {
        let (b, m, c) = try await begin(wait: 0.3, pause: 0.05); defer { b.mock.stop(); m.stop() }
        c.compose("slow"); c.stop()
        #expect(!c.isBusy && c.draft == nil && c.wish == "slow" && c.trouble == nil)
        c.compose("slow"); #expect(await soon(3) { (c.draft?.songIDs.count ?? 0) >= 3 }, "\(c.phase) \(String(describing: c.trouble))"); c.stop()
        let n = c.draft?.songIDs.count
        #expect(c.draft?.turns.last?.isStopped == true && !c.isBusy)
        try await Task.sleep(for: .milliseconds(200)); #expect(c.draft?.songIDs.count == n)
        c.pace.patience = .milliseconds(50); c.compose("warmer"); #expect(await soon { !c.isBusy }); #expect(c.trouble?.kind == .slow && c.change == "warmer")
    }

    @Test func playsWhileItsWrittenAndAfterwards() async throws {
        let (b, m, c) = try await begin(pause: 0.03); defer { b.mock.stop() }
        c.compose("slow"); #expect(await soon { (c.draft?.songIDs.count ?? 0) >= 2 })
        let d = try #require(c.draft); await m.play(d.source, d.songIDs.compactMap { m.catalogue.song($0) })
        #expect(await soon { !c.isBusy }); let all = try #require(c.draft).songIDs
        #expect(await soon { [m.queue.current?.songID].compactMap(\.self) + m.queue.rest.map(\.songID) == all })
        let id = c.saveDraft()
        #expect(await soon { m.queue.source?.id == id && m.queue.source?.kind == .playlist })
    }

    @Test func aDraftSurvivesARestartAndASavedListCanBeChanged() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop() }
        let p = m.makePlaylist("Mine", m.catalogue.albums[0].songs)
        c.change(p); c.compose("less loud"); #expect(await soon { !c.isBusy })
        #expect(m.playlists.first { $0.id == p.id }?.songIDs == p.songIDs && c.draft?.name == "Mine")
        await c.flush()
        #expect(Composer(folder: b.folder).draft == c.draft)
        let new = c.draft?.songIDs; #expect(c.saveDraft() == p.id && m.playlists.first { $0.id == p.id }?.songIDs == new)
        await m.undo(); #expect(m.playlists.first { $0.id == p.id }?.songIDs == p.songIDs)
    }

    /// The suggestions come from the same place, and only when the server can.
    @Test func suggestsThroughTheServer() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop() }
        let p = m.makePlaylist("Mine", Array(m.catalogue.albums[0].songs.prefix(2)))
        #expect(m.canSuggest); await m.suggest(for: p.id)
        guard case .found(let s) = m.suggesting else { Issue.record("\(String(describing: m.suggesting))"); return }
        #expect(s.count == 10 && s.allSatisfy { $0.reason == "the same quiet room" && !p.songIDs.contains($0.song.id) })
        b.mock.setModel(false); await c.look(); #expect(!c.isPossible && !m.canSuggest)
    }
}
