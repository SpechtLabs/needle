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
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        let id = try #require(c.compose("Something slow for a Sunday with tea and harps"))
        #expect(c.phase == .reading && c.draft(id)?.title == "New playlist")
        #expect(await soon { !c.isBusy })
        let first = try #require(c.draft(id))
        #expect(first.name == "Slow Afternoon" && first.songIDs.count > 5 && Set(first.songIDs).count == first.songIDs.count && first.brought.isEmpty && c.wish.isEmpty && first.lacks.contains("harp"))
        #expect(m.playlists.allSatisfy { $0.name != "Slow Afternoon" })

        c.change(id, "less loud"); #expect(await soon { !c.isBusy })
        let second = try #require(c.draft(id))
        #expect(second.turns.last?.added.count == second.turns.last?.gone.count && !second.brought.isEmpty && second.songIDs.count == first.songIDs.count)
        #expect(second.turns.last?.sentence == "\(second.brought.count)\u{A0}added, \(second.brought.count)\u{A0}taken\u{A0}out")
        // The sentence about the list stays, and the one about the change stands with the change.
        #expect(second.understood == first.understood && second.lacks == first.lacks && second.turns.last?.understood == "Swaps the loud ones for quieter songs.")
        await m.undo(); #expect(c.draft(id) == first)

        c.rename(id, "Tea"); c.move([0], to: 3, in: id); c.remove(at: [1], from: id)
        #expect(c.draft(id)?.songIDs.count == first.songIDs.count - 1)
        await m.undo(); await m.undo(); #expect(c.draft(id)?.songIDs == first.songIDs && c.draft(id)?.name == "Tea")
        let list = try #require(c.saveDraft(id)), p = try #require(m.playlists.first { $0.id == list })
        #expect(p.name == "Tea" && p.songIDs == first.songIDs && p.comment == first.understood && c.drafts.isEmpty)
        // The sentence becomes the playlist's comment on the server.
        #expect(await soon { b.mock.playlists.contains { $0.name == "Tea" && $0.comment == first.understood } })
        #expect(await soon { m.playlists.first { $0.id == list }?.isWaiting == false })
    }

    /// Nothing about the person goes along, and nothing somebody never wants to hear.
    @Test func sendsTheLibraryAndNothingElse() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop() }
        let bad = m.catalogue.albums[0].songs[0]
        m.rate([bad], 1)
        let list = m.makePlaylist("Kitchen, loud", Array(m.catalogue.albums[1].songs.prefix(2)))
        c.compose("a similar vibe to kitchen loud"); #expect(await soon { !c.isBusy })
        let sent = try #require(b.mock.questions.first.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(Set(sent.keys) == ["mode", "wish", "before", "name", "list", "count", "lists", "albums", "goesOn"])
        let songs = (sent["albums"] as? [[String: Any]] ?? []).flatMap { $0["songs"] as? [[String: Any]] ?? [] }
        #expect(songs.count == m.catalogue.songCount - 1 && !songs.contains { $0["id"] as? String == bad.id } && Set(songs.flatMap(\.keys)) == ["id", "title", "artist", "seconds"])
        #expect((sent["lists"] as? [[String: Any]])?.first?["songs"] as? [String] == list.songIDs)
    }

    @Test func wordsSurviveWhateverGoesWrong() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        for (code, kind) in [("budget", ComposeEvent.Trouble.budget), ("refused", .refused), ("what", .failed)] {
            b.mock.setModelTrouble(code); c.wish = "slow"; c.compose(c.wish); #expect(await soon { !c.isBusy })
            #expect(c.trouble?.kind == kind && c.drafts.isEmpty && c.wish == "slow")
        }
        b.mock.setModelTrouble(nil)
        c.wish = "nothing at all"; c.compose(c.wish); #expect(await soon { !c.isBusy }); #expect(c.trouble?.kind == .nothing && c.drafts.isEmpty)
        let id = try #require(c.compose("slow")); #expect(await soon { !c.isBusy })
        let d = try #require(c.draft(id))
        b.mock.setModelTrouble("failed"); c.change(id, "warmer"); #expect(await soon { !c.isBusy })
        let now = try #require(c.draft(id))
        #expect(now.songIDs == d.songIDs && now.turns == d.turns && now.typed == "warmer" && now.trouble == .init(kind: .failed, wish: "warmer"))
    }

    @Test func goesOnWhereItBrokeOff() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        b.mock.breakModel(after: 7); let id = try #require(c.compose("slow, 3 hours")); #expect(await soon { !c.isBusy })
        let d = try #require(c.draft(id)), n = d.songIDs.count
        #expect(n == 4 && d.trouble?.kind == .offline && d.trouble?.did == true && d.goal?.minutes == 180)
        c.goOn(id); #expect(await soon { !c.isBusy })
        let now = try #require(c.draft(id))
        #expect(now.songIDs.count == 18 && Array(now.songIDs.prefix(n)) == d.songIDs && now.trouble == nil && now.turns.count == 1 && !now.isChanged)
        #expect(now.name == "Slow Afternoon" && now.understood == d.understood)
        await m.undo(); #expect(c.draft(id)?.songIDs == d.songIDs)
    }

    /// The app was closed in the middle: what's there says so, and nothing looks finished that isn't.
    @Test func aRunThatWasCutSaysSo() async throws {
        let (b, m, c) = try await begin(pause: 0.2); defer { b.mock.stop(); m.stop() }
        let id = try #require(c.compose("slow")); #expect(await soon { (c.draft(id)?.songIDs.count ?? 0) >= 2 })
        await c.flush(); let again = Composer(folder: b.folder)
        #expect(again.draft(id)?.trouble?.kind == .cut && again.draft(id)?.trouble?.did == true && again.draft(id)?.isOpen == false)
        c.stop()
        // A change that hadn't begun to change anything goes back into the line, and a first wish into the field.
        b.mock.setModel(true, wait: 5); c.change(id, "warmer"); await c.flush()
        let third = Composer(folder: b.folder); #expect(third.draft(id)?.typed == "warmer" && third.draft(id)?.turns.count == 1 && third.draft(id)?.trouble?.did == false)
        c.stop(); c.compose("something else"); await c.flush()
        let fourth = Composer(folder: b.folder); #expect(fourth.wish == "something else" && fourth.drafts.count == 1 && fourth.trouble?.kind == .cut)
    }

    /// Nothing comes and nothing goes, and it's a change all the same.
    @Test func anotherOrderIsAChange() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        let id = try #require(c.compose("slow")); #expect(await soon { !c.isBusy }); let old = try #require(c.draft(id)).songIDs
        c.change(id, "mix it up"); #expect(await soon { !c.isBusy })
        let d = try #require(c.draft(id))
        #expect(d.songIDs == old.reversed() && d.trouble == nil && d.turns.last?.sentence == "The same songs in another order" && d.brought.isEmpty)
        #expect(d.understood.hasPrefix("Warm"), "the head still says what the list is about")
        await m.undo(); #expect(c.draft(id)?.songIDs == old)
    }

    @Test func draftsStandSideBySide() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        var ends: [Composer.Ending] = []; c.onEnd = { ends.append($0) }
        let one = try #require(c.compose("slow")); #expect(c.writing == one)
        // The second one waits, starts by itself, and can be taken back before that.
        let gone = try #require(c.compose("a third")); #expect(c.draft(gone)?.waits == "a third" && c.saveDraft(gone) == nil); c.takeBack(gone); #expect(c.draft(gone) == nil && c.wish == "a third"); c.wish = ""
        let two = try #require(c.compose("another")); #expect(c.draft(two)?.waits == "another" && c.draft(two)?.label == "another")
        #expect(await soon { ends.count == 2 && !c.isBusy }); #expect(c.draft(two)?.waits == nil && c.draft(two)?.songIDs.isEmpty == false && c.took.count == 2)
        c.type("half a wi", in: one)
        #expect(c.drafts.map(\.id) == [two, one] && ends.count == 2 && ends[0].draft?.id == one && !ends[0].isChange)
        c.discard(two); #expect(c.drafts.map(\.id) == [one]); await m.undo(); #expect(Set(c.drafts.map(\.id)) == [one, two])
        // One that was only looked at leaves nothing, and one with words in it stays.
        let p = m.makePlaylist("Mine", m.catalogue.albums[0].songs), three = c.change(p)
        let looked = try #require(c.draft(three)); #expect(c.change(p) == three && c.isUntouched(looked)); c.leave(three); #expect(c.draft(three) == nil)
        let four = c.change(p); c.type("louder", in: four); c.leave(four); #expect(c.draft(four)?.typed == "louder")
        await c.flush(); let again = Composer(folder: b.folder).drafts; #expect(again.map(\.songIDs) == c.drafts.map(\.songIDs) && again.map(\.typed) == c.drafts.map(\.typed))
    }

    /// What nobody saved stays in sight, also after a restart, and what broke off can go on from there.
    @Test func unsavedStaysInSight() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        let one = try #require(c.compose("slow")); #expect(c.unsaved.map(\.id) == [one] && !c.canSave(c.draft(one)!))
        #expect(await soon { !c.isBusy }); #expect(c.canSave(c.draft(one)!) && c.rest(of: c.draft(one)!) == nil)
        // A playlist that was only opened for a change isn't among them, and one with words in it is.
        let p = m.makePlaylist("Mine", m.catalogue.albums[0].songs), two = c.change(p); #expect(c.drafts.count == 2 && c.unsaved.map(\.id) == [one])
        c.type("louder", in: two); #expect(c.unsaved.map(\.id) == [two, one]); c.discard(two)
        b.mock.breakModel(after: 6); let three = try #require(c.compose("another")); #expect(await soon { !c.isBusy })
        let broke = try #require(c.draft(three)), n = broke.songIDs.count; #expect(c.rest(of: broke) == .goOn && n > 0 && c.canSave(broke))
        await c.flush(); #expect(Composer(folder: b.folder).unsaved.map(\.id) == [three, one])
        c.finishRest(of: broke); #expect(c.rest(of: c.draft(three)!) == nil, "one at a time"); #expect(await soon { !c.isBusy }); #expect((c.draft(three)?.songIDs.count ?? 0) > n)
        #expect(c.saveDraft(one) != nil && c.unsaved.map(\.id) == [three])
    }

    @Test func stopsWhereItIs() async throws {
        let (b, m, c) = try await begin(wait: 0.3, pause: 0.2); defer { b.mock.stop(); m.stop() }
        c.compose("slow"); c.stop()
        #expect(!c.isBusy && c.drafts.isEmpty && c.wish == "slow" && c.trouble == nil)
        let id = try #require(c.compose("slow")); #expect(await soon { (c.draft(id)?.songIDs.count ?? 0) >= 3 }, "\(c.phase) \(String(describing: c.trouble))"); c.stop()
        let n = c.draft(id)?.songIDs.count
        #expect(c.draft(id)?.turns.last?.isStopped == true && !c.isBusy)
        try await Task.sleep(for: .milliseconds(200)); #expect(c.draft(id)?.songIDs.count == n)
        c.pace.patience = .milliseconds(50); c.change(id, "warmer"); #expect(await soon { !c.isBusy }); #expect(c.draft(id)?.trouble?.kind == .slow && c.draft(id)?.typed == "warmer")
    }

    @Test func playsWhileItsWrittenAndAfterwards() async throws {
        let (b, m, c) = try await begin(pause: 0.03); defer { b.mock.stop(); m.stop() }
        let id = try #require(c.compose("slow")); #expect(await soon { (c.draft(id)?.songIDs.count ?? 0) >= 2 })
        let d = try #require(c.draft(id)); await m.play(d.source, d.songIDs.compactMap { m.catalogue.song($0) })
        #expect(await soon { !c.isBusy }); let all = try #require(c.draft(id)).songIDs
        #expect(await soon { [m.queue.current?.songID].compactMap(\.self) + m.queue.rest.map(\.songID) == all })
        let list = c.saveDraft(id)
        #expect(await soon { m.queue.source?.id == list && m.queue.source?.kind == .playlist })
    }

    @Test func aSavedListCanBeChanged() async throws {
        let (b, m, c) = try await begin(); defer { b.mock.stop(); m.stop() }
        let p = m.makePlaylist("Mine", m.catalogue.albums[0].songs, comment: "Coffee first."), id = c.change(p)
        c.change(id, "less loud"); #expect(await soon { !c.isBusy })
        #expect(m.playlists.first { $0.id == p.id }?.songIDs == p.songIDs && c.draft(id)?.name == "Mine" && c.draft(id)?.understood == "Coffee first.")
        let new = c.draft(id)?.songIDs; #expect(c.saveDraft(id) == p.id && m.playlists.first { $0.id == p.id }?.songIDs == new && m.playlists.first { $0.id == p.id }?.comment == "Coffee first.")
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
