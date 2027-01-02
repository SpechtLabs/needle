import XCTest

/// Real touches on a simulator, in the demo with invented music. With PICTURES set to a folder, each step leaves one there.
@MainActor final class TouchTests: XCTestCase {
    private var app: XCUIApplication!
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The player shows the queue itself: on an iPad, and on an iPhone Duo that's open.
    private var hasQueue: Bool { app.windows.firstMatch.frame.width >= 740 }
    /// The outer screen of an iPhone Duo is too short for the line with the next song. A button leads to the queue instead.
    private var isShort: Bool { !hasQueue && app.windows.firstMatch.frame.height < 700 }
    private func openQueue() { app.buttons.matching(NSPredicate(format: isShort ? "label == 'Queue'" : "label BEGINSWITH 'Next: '")).firstMatch.tap() }

    override func setUp() async throws { continueAfterFailure = false; XCUIDevice.shared.orientation = .portrait }
    override func tearDown() async throws { picture("last-" + (name.split(separator: " ").last ?? "").dropLast()); app?.terminate(); XCUIDevice.shared.orientation = .portrait }

    private func launch(_ arguments: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-demo", "YES"] + arguments
        let staged = XCTDarwinNotificationExpectation(notificationName: "de.specht-labs.needle.staged")
        app.launch()
        XCTAssertEqual(XCTWaiter.wait(for: [staged], timeout: 40), .completed, "the demo isn't ready")
    }
    private func picture(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        if let folder = ProcessInfo.processInfo.environment["PICTURES"] { try? shot.pngRepresentation.write(to: URL(filePath: folder).appending(path: "\(isPad ? "pad" : "phone")-\(name).png")) }
    }
    private func text(_ start: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    private func see(_ start: String, _ seconds: Double = 8, line: UInt = #line) { XCTAssertTrue(text(start).waitForExistence(timeout: seconds), "no “\(start)”", line: line) }
    private func tap(_ button: String, line: UInt = #line) {
        let b = app.buttons[button].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 8), "no button “\(button)”", line: line); (["Next Song", "Play", "Pause"].contains(button) ? top(button) : b).tap()
    }
    /// The player lies over a bar that has the same buttons, and the tree lists that one first.
    private func top(_ button: String) -> XCUIElement { let q = app.buttons.matching(identifier: button), n = q.count; return n > 1 && app.buttons["Close"].exists ? q.element(boundBy: n - 1) : q.firstMatch }
    /// The simulator explains its keyboard once.
    private func keyboard() { let b = app.buttons["Continue"]; if b.waitForExistence(timeout: 1.5) { b.tap() } }
    private func startTyping() {
        // On a phone the line lies below the last song; the button in the bar goes there too.
        let field = app.textFields["line"], button = app.buttons[isPad ? "Add a song" : "Add Songs"]
        XCTAssertTrue(field.waitForExistence(timeout: 8) || button.waitForExistence(timeout: 3))
        // The search page takes the keyboard by itself. A tap while it slides in would hit a key.
        if field.exists { if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { field.tap() } } else { button.tap(); XCTAssertTrue(field.waitForExistence(timeout: 4)) }
        keyboard()
    }

    /// On a phone the head takes the upper half; this brings the first songs up.
    private func showSongs() {
        if isPad { return }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    func testAddAndTakeBack() {
        launch("-open", "playlist:Sunday")
        see("8 songs"); picture("playlist")
        startTyping()
        app.textFields["line"].typeText("salt bin")
        tap("Add Salt Bin")
        see("Added as number 9"); picture("typing")
        tap("Undo")
        see("Undone: add")
        tap("Done"); see("8 songs")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Shuffle"].waitForExistence(timeout: 4), "the head should be back")
    }

    func testRemoveBySwipe() {
        launch("-open", "playlist:Sunday")
        see("8 songs"); showSongs()
        text("4, Sem pressa").swipeLeft()
        tap("Remove")
        see("Removed 1 song"); see("7 songs")
    }

    func testMoveInPlaylist() {
        launch("-open", "playlist:Sunday")
        see("8 songs")
        tap("More")
        let entry = app.buttons["Edit Songs"]
        XCTAssertTrue(entry.waitForExistence(timeout: 4)); entry.tap()
        let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        XCTAssertTrue(handles.firstMatch.waitForExistence(timeout: 4)); picture("moving")
        drag(handles, 2, to: 0)
        see("Moved 1 song"); see("1, The Milking Bell"); picture("moved")
        XCTAssertTrue(wait { self.text("2, Dimanche").exists && self.text("3, Glasshouse Weather").exists })
        // Once more, downwards and without a pause.
        drag(handles, 0, to: 3)
        see("4, The Milking Bell"); see("1, Dimanche")
        XCTAssertTrue(wait { self.text("1, Dimanche").frame.minY < self.text("4, The Milking Bell").frame.minY && self.text("4, The Milking Bell").frame.minY < self.text("5, Blue Hour").frame.minY })
    }

    /// Without the handles: picked up by a long press, as for dragging it into another list.
    func testMoveByLongPress() {
        launch("-open", "playlist:Sunday")
        see("8 songs"); showSongs()
        let end = text("1, Dimanche").coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.1))
        text("3, The Milking Bell").coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).press(forDuration: isPad ? 0.9 : 0.6, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        see("Moved 1 song"); see("1, The Milking Bell")
    }

    func testQueue() {
        launch("-open", "queue")
        see("Rest of Drive"); picture("queue")
        let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        XCTAssertTrue(handles.firstMatch.waitForExistence(timeout: 4))
        // Third queued song to the top, then the first one of the rest into the queue.
        drag(handles, 2, to: 0)
        sleep(1)
        XCTAssertTrue(wait { self.text("Voicemail From a Tunnel").frame.minY < self.text("Canal Lights").frame.minY })
        drag(handles, 3, to: 1)
        see("4 songs"); picture("queue-moved")
    }

    /// A finger that slides over a song must never play it.
    func testSwipeInQueue() {
        launch("-open", "queue")
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Canal Lights'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 8))
        func swipe(_ by: Double) { let f = rows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)); f.press(forDuration: 0.02, thenDragTo: f.withOffset(CGVector(dx: by, dy: 0)), withVelocity: 500, thenHoldForDuration: 0.1) }
        swipe(60); swipe(-40); sleep(1)
        XCTAssertTrue(rows.firstMatch.exists); XCTAssertFalse(text("Removed 1 song").exists); XCTAssertTrue(text("Voicemail").exists)
        swipe(-150); see("Removed 1 song"); XCTAssertTrue(wait { !rows.firstMatch.exists }); picture("queue-swiped")
        tap("Undo"); XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 4)); see("Salt Year")
    }

    func testPlayer() {
        launch("-open", "playlist:Sunday")
        see("8 songs"); see("Salt Year")
        app.buttons.matching(NSPredicate(format: "label == 'Now Playing' OR label BEGINSWITH 'Salt Year, Vesper'")).firstMatch.tap()
        see("Playing from"); if !isShort { see(hasQueue ? "Rest of Drive" : "Next: 赤いポスト") }; picture("player")
        tap("Next Song")
        if isShort { see("赤いポスト") } else { see(hasQueue ? "2 songs" : "Next: Canal Lights") }; picture("player-next")
        text("FLAC").tap(); see("In your library"); picture("player-sound")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        tap("Close")
        XCTAssertTrue(text("Playing from").waitForNonExistence(timeout: 4))
    }

    /// Scrolling down folds the tabs and the bar into one row, and a list gets the room.
    func testBarFolds() throws {
        if isPad { throw XCTSkip("an iPad has no tabs") }
        launch("-open", "playlist:Drive"); let bar = app.buttons["mini"].firstMatch
        if isShort { sleep(2); picture("bar-beside"); throw XCTSkip("the tabs stand at the side") }
        XCTAssertTrue(bar.waitForExistence(timeout: 8)); sleep(1); let high = bar.frame; picture("bar-open")
        app.swipeUp(velocity: .slow)
        XCTAssertTrue(wait { bar.frame.minY > high.minY + 30 }, "it stays above the tabs"); sleep(1); picture("bar-folded")
        // iOS 27 keeps the folded tabs out of the tree.
        if app.buttons["Search"].firstMatch.exists {
            let home = app.buttons["Home"].firstMatch.frame, search = app.buttons["Search"].firstMatch.frame
            XCTAssertGreaterThanOrEqual(bar.frame.minX, home.maxX)
            XCTAssertLessThanOrEqual(app.buttons["Play"].firstMatch.frame.maxX, search.minX)
            XCTAssertEqual(bar.frame.midY, home.midY, accuracy: 3)
        }
        tap("Play"); XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 5)); tap("Pause")
        bar.tap(); see("Playing from"); sleep(1); tap("Close"); XCTAssertTrue(text("Playing from").waitForNonExistence(timeout: 4))
        for _ in 0..<12 { app.swipeUp(velocity: .fast) }
        sleep(1); picture("bar-end"); let last = text("Add a song").frame; XCTAssertLessThan(last.maxY, high.minY + 4, "the end lies under the bar")
        for _ in 0..<14 { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(wait { abs(bar.frame.minY - high.minY) < 3 }, "it doesn't come back up"); picture("bar-back")
    }

    /// A paused song can be put away. Home keeps it, and playing brings the bar back.
    func testBarGoesWhenPaused() {
        launch("-open", isPad ? "playlist:Drive" : "playlist:Sunday")
        let wide = isPad && app.windows.firstMatch.frame.width > 1080
        let bar = isPad ? app.buttons["Now Playing"].firstMatch : app.buttons["mini"].firstMatch; XCTAssertTrue(bar.waitForExistence(timeout: 8)); if wide { return }
        func pull() { let f = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4)); f.press(forDuration: 0.03, thenDragTo: f.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: 500, thenHoldForDuration: 0) }
        sleep(1); let was = bar.frame; pull(); see("Put away, and kept on Home"); XCTAssertTrue(bar.waitForNonExistence(timeout: 3)); picture("bar-away")
        tap("Undo"); XCTAssertTrue(bar.waitForExistence(timeout: 3)); sleep(1); XCTAssertEqual(bar.frame.minY, was.minY, accuracy: 2, "it comes back where it was")
        pull(); XCTAssertTrue(bar.waitForNonExistence(timeout: 3))
        if isPad { app.staticTexts["Home"].firstMatch.tap() } else { app.buttons["Home"].firstMatch.tap(); if !app.descendants(matching: .any)["put-away"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Home"].firstMatch.tap() } }
        XCTAssertTrue(app.descendants(matching: .any)["put-away"].firstMatch.waitForExistence(timeout: 5)); sleep(1); picture("bar-on-home")
        tap("Go On"); XCTAssertTrue(bar.waitForExistence(timeout: 5)); XCTAssertTrue(app.descendants(matching: .any)["put-away"].firstMatch.waitForNonExistence(timeout: 3)); sleep(1)
        // While it plays it gives a little and stays.
        pull(); see("It stays while music plays"); XCTAssertTrue(bar.exists); picture("bar-stays")
    }

    /// The queue lies over the player, and closing it leads back to the player and from there to the page before.
    func testQueueOverPlayer() throws {
        launch("-open", "home")
        if hasQueue { throw XCTSkip("the player shows the queue itself") }
        see("Picked for today"); app.buttons["mini"].firstMatch.tap(); see("Playing from")
        openQueue()
        see("Added by you")
        // It used to close with the player and come up again from the page below.
        for _ in 0..<10 { XCTAssertTrue(text("Added by you").exists); RunLoop.current.run(until: .now + 0.1) }
        picture("queue-over-player")
        // The player under it has a button of the same name.
        let close = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.last { $0.isHittable }; XCTAssertNotNil(close); close?.tap()
        XCTAssertTrue(text("Added by you").waitForNonExistence(timeout: 4)); sleep(1)
        XCTAssertTrue(text("Playing from").isHittable, "the player is gone"); picture("queue-closed")
        // The queue also leads to a page, and then both make room.
        // A tap while the queue still slides in is lost. The queue has a field of its own, so the alert is asked for its one.
        openQueue(); see("Added by you"); sleep(1)
        tap("Save as Playlist"); let f = app.alerts.textFields.firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 4)); keyboard(); f.typeText("Over the Player"); tap("Save")
        see("4 songs"); XCTAssertTrue(text("Playing from").waitForNonExistence(timeout: 4)); picture("queue-saved")
    }

    /// An artist or album opened from the player leads back to the player, and that to the page it was opened on.
    func testPlayerLeadsBack() {
        launch("-open", "playlist:Sunday")
        see("8 songs"); if isPad { tap("Now Playing") } else { app.buttons["mini"].firstMatch.tap() }
        see("Playing from"); let back = app.buttons[isPad ? "Back" : "BackButton"].firstMatch
        for (name, there) in [("Vesper Lanes", "2 albums"), ("Playing from", "66 songs")] {
            sleep(1); app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.tap()
            see(there); sleep(1); picture("from-player-\(there.prefix(2))")
            XCTAssertTrue(back.waitForExistence(timeout: 4), "no way back"); back.tap(); see("Playing from")
        }
        sleep(1); XCTAssertTrue(text("Playing from").isHittable)
        if !isPad {
            // Two pages deep, one swipe at a time, and straight back by the bar that says what plays.
            app.buttons["Vesper Lanes"].firstMatch.tap(); see("2 albums"); sleep(1)
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Salt Year, 2'")).firstMatch.tap(); XCTAssertTrue(app.buttons["Download"].firstMatch.waitForExistence(timeout: 5)); sleep(1); picture("from-player-album")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
            see("2 albums"); sleep(1); let bars = app.buttons.matching(identifier: "mini"); bars.element(boundBy: bars.count - 1).tap(); see("Playing from"); sleep(1)
        }
        tap("Close"); XCTAssertTrue(text("Playing from").waitForNonExistence(timeout: 4)); see("8 songs"); picture("from-player-closed")
    }

    /// What's downloaded has a page: whole playlists and albums, and songs by themselves.
    func testDownloadedPage() {
        launch("-open", "library", "-situation", "downloads")
        if isPad { XCTAssertTrue(text("Downloaded").waitForExistence(timeout: 30)); text("Downloaded").tap() } else { tap("Downloaded") }
        see("Single songs"); see("Sunday Morning"); see("Fog Signal"); picture("downloaded")
        text("Sunday Morning, Slowly").tap(); see("8 songs")
        app.buttons[isPad ? "Back" : "BackButton"].firstMatch.tap(); see("Single songs")
    }

    /// An Apple TV plays. It's taken over, told what to play, and left alone again.
    func testOtherDevice() {
        launch("-open", "playlist:Sunday", "-elsewhere", "Living Room")
        see("Control Living Room"); picture("device-elsewhere")
        text("Control Living Room").tap()
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Control Living Room"].exists)
        tap("Next Song"); tap("Pause")
        XCTAssertTrue(app.buttons["Play"].firstMatch.waitForExistence(timeout: 4))
        if isPad { app.buttons["Now Playing"].firstMatch.tap() } else { app.buttons["mini"].tap() }
        XCTAssertEqual(app.staticTexts["title"].firstMatch.label, "Glasshouse Weather")
        tap("Plays on Living Room"); picture("device-menu")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'This i'")).firstMatch.tap()
        // What was on here waits where it was.
        let back = app.staticTexts.matching(NSPredicate(format: "identifier == 'title' AND label == 'Salt Year'")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5)); picture("device-back")
    }

    /// Describes a playlist, plays it, changes it in words, takes that back and saves it.
    func testDescribe() {
        launch("-open", "describe")
        let field = app.descendants(matching: .any)["describe"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8)); keyboard()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { field.tap() }
        // Return sends.
        field.typeText("Slow, with a harp\n"); picture("describe-waiting")
        see("Slow Afternoon"); see("18 songs", 12); picture("describe-done")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard covers the songs")
        app.buttons["play-all"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 5))
        if !isPad { XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'mini' AND label CONTAINS 'Sharpening'")).firstMatch.waitForExistence(timeout: 5), "the draft should play") }
        let line = app.descendants(matching: .any)["change"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 8)); line.tap(); keyboard()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4)); picture("describe-line")
        line.typeText("less loud"); tap("Change")
        see("Swaps the loud ones", 12); picture("describe-changed")
        tap("Undo"); see("Undone: change")
        tap("Save"); see("Saved to your playlists"); see("Slow Afternoon"); picture("describe-saved")
        XCTAssertFalse(text("Not saved").exists)
        // The sentence about it went along.
        see("Warm, unhurried songs")
    }

    /// One that broke off says so, and goes on where it was. Another one can be begun beside it.
    func testDescribeGoesOn() {
        launch("-open", "describe", "-do", "break:9;compose:Something slow;written")
        see("It broke off at", 12); picture("describe-broke"); tap("Go On")
        see("Done", 12); see("18 songs"); picture("describe-went-on")
        app.buttons["Back"].firstMatch.exists ? app.buttons["Back"].firstMatch.tap() : app.navigationBars.buttons.firstMatch.tap()
        see("Slow Afternoon"); picture("describe-home")
    }

    /// One that isn't saved is on Home, with the playlists and under the field, and says so where it isn't.
    func testPlaylistsPage() {
        launch("-open", "playlists", "-situation", "many"); see("Played lately")
        // The one in the middle goes to the top when it's put on.
        let shift = app.buttons["Play Night Shift"].firstMatch
        if !isPad { XCTAssertGreaterThan(shift.frame.midX, app.frame.width, "the second pair is a swipe away"); XCTAssertLessThan(text("Night Shift").frame.minX, app.frame.width, "and its beginning shows"); app.staticTexts["Played lately"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 2.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.3))) }
        shift.tap()
        XCTAssertTrue(app.buttons["Pause Night Shift"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertLessThan(app.buttons["Pause Night Shift"].firstMatch.frame.minY, app.buttons["Play Drive to the Coast"].firstMatch.frame.minY + 1)
        XCTAssertTrue(app.buttons["Play Favorites"].firstMatch.exists)
        func tile(_ n: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", n + ",")).firstMatch }
        for _ in 0..<5 where !app.buttons["Sort by"].firstMatch.isHittable { app.swipeUp(velocity: .slow) }
        app.buttons["Sort by"].firstMatch.tap(); app.buttons["Last changed"].firstMatch.tap()
        let a = tile("Long Way Home"), b = tile("First Warm Day")
        XCTAssertTrue(a.waitForExistence(timeout: 5)); XCTAssertTrue(b.exists); picture("playlists-sorted")
    }

    /// Gives a playlist to Ben, changes what Ben can do, and ends it.
    func testShare() {
        launch("-open", "playlist:Drive", "-situation", "shared")
        tap("Share"); see("Share “Drive to the Coast”"); tap("Ben"); see("What Ben can do"); picture("share"); tap("Share with Ben")
        see("Shared with Ben"); tap("Sharing"); see("Can add songs"); tap("Change what Ben can do"); picture("share-change")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Listen,'")).firstMatch.tap(); see("Listens")
        tap("Stop Sharing with Ben"); see("No longer shared with Ben"); XCTAssertTrue(app.buttons["Share"].firstMatch.waitForExistence(timeout: 5))
    }

    /// Opens what Ben shares, adds a song to it, and lets go of it with a copy.
    func testGiven() {
        launch("-open", "playlists", "-situation", "shared")
        see("Shared with you"); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '2 new songs'")).firstMatch.waitForExistence(timeout: 5)); picture("given-page")
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kitchen, Loud'")).firstMatch
        for _ in 0..<3 where !card.isHittable { app.swipeUp(velocity: .slow) }
        card.tap(); see("11 songs"); picture("given")
        startTyping(); app.textFields["line"].typeText("canal lights")
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Canal Lights'")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5)); found.tap(); see("Added"); tap("Done"); picture("given-added")
        // Under the bar at the top it counts as there, and a tap gets lost.
        for _ in 0..<3 { app.swipeDown() }
        see("12 songs")
        tap("Shared by Ben"); see("“Kitchen, Loud” is Ben's"); tap("Remove from My Playlists"); see("Remove “Kitchen, Loud”?"); picture("given-leave")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Keep a Copy of My Own'")).firstMatch.tap(); see("This one is yours"); see("12 songs")
        XCTAssertFalse(app.buttons["Shared by Ben"].exists); picture("given-copy")
    }

    /// The large button that put a playlist on pauses it, and goes on.
    func testLargeButtonPauses() {
        launch("-open", "playlist:Sunday"); let b = app.buttons[isPad ? "Play" : "play-all"].firstMatch
        let all = app.buttons["play-all"].firstMatch, button = all.waitForExistence(timeout: 4) ? all : b
        button.tap(); wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Pause'"), object: button)], timeout: 6); picture("large-pause")
        button.tap(); wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Play'"), object: button)], timeout: 6)
    }

    func testSidebarOpensPlaylists() throws {
        launch("-open", "home"); if !isPad { throw XCTSkip("a phone has a tab for them") }
        see("Picked for today"); tap("Playlists"); see("Played lately"); picture("playlists-page")
    }

    func testUnsavedStaysInSight() {
        launch("-open", "describe", "-do", "compose:Something slow;written;field;compose:Something for cooking;written;go")
        see("Not saved, kept in Playlists", 30); picture("unsaved-left")
        // The tab still has the list open, and a second tap leads to its front.
        if isPad { app.staticTexts["Home"].firstMatch.tap() } else { app.buttons["Home"].firstMatch.tap(); see("Warm, unhurried songs"); app.buttons["Home"].firstMatch.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["unsaved-card"].firstMatch.waitForExistence(timeout: 5)); see("Not saved yet"); picture("unsaved-home")
        tap("1 more not saved")
        see("More playlists"); picture("unsaved-playlists")
        let rows = app.buttons.matching(identifier: "unsaved"); XCTAssertEqual(rows.count, 2)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save Slow'")).firstMatch.tap(); see("Saved to your playlists"); picture("unsaved-saved")
        XCTAssertEqual(rows.count, 1)
        rows.firstMatch.tap(); see("Warm, unhurried songs")
    }

    /// A second description waits for the first one and starts by itself.
    func testDescribeWaits() {
        launch("-open", "describe", "-do", "long;compose:Something slow, 3 hours;wait:2;field;wish:Something for cooking")
        tap("Make It Next"); see("Starts by itself after"); see("“Something for cooking”"); picture("describe-next")
        tap("Take Back"); tap("Make It Next"); see("Starts by itself after")
        see("Done", 45); picture("describe-next-done")
    }

    /// A server without a model offers nothing of it.
    func testNoModelNoDescribing() {
        launch("-open", "home", "-model", "off")
        see("Picked for today")
        XCTAssertFalse(app.descendants(matching: .any)["describe-line"].exists)
        if isPad { XCTAssertFalse(text("Describe a Playlist").exists) } else { app.buttons["Playlists"].firstMatch.tap(); app.buttons["New Playlist"].firstMatch.tap(); XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 4)); XCTAssertFalse(app.buttons["Or Describe It"].exists) }
    }

    func testSearchPlaysNext() {
        launch("-open", "search")
        startTyping(); app.textFields["line"].typeText("okafor")
        tap("Play next")
        see("Plays next"); picture("search")
        tap("Add to Queue"); tap("Add to queue")
        see("Queued after 4 songs")
    }

    func testSearchFindsArtists() {
        launch("-open", "search")
        startTyping(); app.textFields["line"].typeText("kiln")
        see("11 songs")
        let artist = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kiln & Tide' AND label CONTAINS 'Artist'")).firstMatch
        XCTAssertTrue(artist.waitForExistence(timeout: 4) && artist.isHittable, "the artist should be there without scrolling"); picture("search-artist")
        artist.tap(); see("1 album"); see("Mooring, Kiln"); picture("artist")
    }

    /// The field keeps the keyboard when the page makes room for the results.
    func testTypeIntoQueue() throws {
        launch("-open", "queue")
        see("Rest of Drive")
        if isPad, app.windows.firstMatch.frame.width > 1080 { throw XCTSkip("the results have a column") }
        app.textFields["line"].firstMatch.tap(); keyboard()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4)); sleep(1)
        app.textFields["line"].firstMatch.typeText("salt bin")
        tap("Add to queue"); see("Queued after"); picture("queue-typing")
    }

    func testDownload() {
        launch("-open", "playlist:Sunday")
        see("8 songs"); picture("download-before"); tap("Download")
        XCTAssertTrue(app.buttons["Downloaded"].firstMatch.waitForExistence(timeout: 30)); picture("download-done")
        // It asks before it takes the download away.
        tap("Downloaded"); XCTAssertTrue(app.buttons["Remove Download"].waitForExistence(timeout: 4)); picture("download-asks"); tap("Remove Download")
        XCTAssertTrue(app.buttons["Download"].firstMatch.waitForExistence(timeout: 5)); see("Download removed")
    }

    func testRating() {
        launch("-open", "player")
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rating'")).firstMatch
        tap("More"); XCTAssertTrue(item.waitForExistence(timeout: 5)); item.tap()
        XCTAssertTrue(app.buttons["4 Stars"].waitForExistence(timeout: 5)); picture("rating-open"); tap("4 Stars")
        XCTAssertTrue(app.buttons["4 Stars"].waitForNonExistence(timeout: 5))
        tap("More"); see("Rating: 4 Stars"); picture("rating-given"); tap("Rating: 4 Stars"); tap("None")
        XCTAssertTrue(app.buttons["None"].waitForNonExistence(timeout: 5))
        tap("More"); XCTAssertTrue(app.buttons["Rating"].waitForExistence(timeout: 5))
    }

    func testSteering() throws {
        launch("-open", "player")
        tap("More"); tap("Suggest"); XCTAssertTrue(app.buttons["Less Often"].firstMatch.waitForExistence(timeout: 5)); picture("steer-open")
        // The first one is about the song.
        app.buttons["Less Often"].firstMatch.tap(); see("Suggested less often"); picture("steer-said")
        tap("More"); tap("Suggest"); see("This song: less often"); app.buttons["Never"].firstMatch.tap()
        tap("More"); tap("Suggest"); see("This song: never"); XCTAssertTrue(app.buttons["Suggest Again"].firstMatch.exists)
        // It's in the settings, with the way back.
        launch("-open", "home"); see("Picked for today")
        // What's picked changes with the day, so it's whichever stands first.
        let under = app.staticTexts["Picked for today"].firstMatch.frame.maxY
        let label = try XCTUnwrap(app.buttons.allElementsBoundByIndex.first { $0.frame.minY > under && $0.frame.minX < 20 && $0.label.contains(", ") }?.label), title = String(label.prefix { $0 != "," })
        let first = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 8)); first.press(forDuration: 1.2)
        tap("Suggest"); app.buttons["Never"].firstMatch.tap(); XCTAssertTrue(first.waitForNonExistence(timeout: 8)); picture("steer-home")
        tap("Settings"); let back = app.buttons["Suggest \(title) again"]
        for _ in 0..<6 where !(back.exists && back.isHittable) { app.swipeUp() }
        picture("steer-settings"); back.tap(); XCTAssertTrue(back.waitForNonExistence(timeout: 5))
    }

    func testRemoveFromMenus() {
        launch("-open", "queue")
        tap("More for Canal Lights"); tap("Remove from Queue")
        see("2 songs"); XCTAssertTrue(text("Canal Lights").waitForNonExistence(timeout: 4)); picture("queue-removed")
    }

    func testNewPlaylist() throws {
        launch("-open", "home")
        if isPad { throw XCTSkip("the iPad names it on a page of its own") }
        see("Picked for today"); tap("Playlists"); see("Played lately"); see("Favorites"); see("Sunday Morning"); picture("playlists")
        // The plus offers both ways to begin one.
        tap("New Playlist"); XCTAssertTrue(app.buttons["Describe a Playlist"].waitForExistence(timeout: 4)); app.collectionViews.buttons["New Playlist"].firstMatch.tap()
        let f = app.textFields["Name this playlist"]; XCTAssertTrue(f.waitForExistence(timeout: 5)); keyboard(); f.typeText("Rainy Trams"); tap("Make Playlist")
        XCTAssertTrue(app.textFields["line"].waitForExistence(timeout: 5))
        app.textFields["line"].typeText("dimanche"); tap("Add Dimanche")
        see("Added as number 1"); picture("new")
        tap("Done"); tap("Library"); see("New in your library"); picture("library")
        let back = app.buttons["BackButton"].firstMatch
        tap("Songs"); see("A Flask and Two Cups"); picture("songs"); back.tap()
        tap("Artists"); see("Aster Quillfeather"); back.tap()
        tap("Albums"); see("Blue Hour Ledger"); picture("albums")
        text("Blue Hour Ledger").tap(); see("Mirelle Ostrander Quartet"); picture("album")
        tap("Shuffle"); tap("More"); XCTAssertTrue(app.buttons["Play Next"].waitForExistence(timeout: 4)); picture("album-menu")
    }

    /// Command L leads to the line, wherever it has to come from first.
    func testKeyForTheLine() throws {
        guard isPad else { throw XCTSkip("for keyboards") }
        launch("-open", "playlist:Sunday"); see("Add a song")
        app.typeKey("l", modifierFlags: .command)
        XCTAssertTrue(app.textFields["line"].waitForExistence(timeout: 6)); picture("key-line")
    }

    /// The song somebody wants to add is the first one of the playlist they make for it.
    func testNewPlaylistForASong() {
        launch("-open", "player")
        tap("More"); tap("Add to Playlist"); tap("New Playlist")
        let f = app.textFields["Name this playlist"]; XCTAssertTrue(f.waitForExistence(timeout: 8)); keyboard(); f.typeText("Rainy Trams\n")
        see("Starts with 1 song"); see("Salt Year"); picture("new-for-song")
    }

    /// Every page of the iPad on its side. Only worth it when somebody wants the pictures.
    func testHome() {
        launch("-open", "home")
        see("Picked for today")
        sleep(1); picture("home")
        // The whole mix is what goes on playing.
        tap("Play Picked for today"); see("Pause")
        if isPad { tap("Now Playing") } else { app.buttons["mini"].firstMatch.tap() }
        see("Playing from"); see("Picked for today"); picture("home-player")
        if app.buttons["Remove from Favorites"].firstMatch.exists { tap("Remove from Favorites") }
        tap("Add to Favorites"); see("Remove from Favorites")
        let title = app.staticTexts["title"].firstMatch.label
        tap("Close")
        for _ in 0..<6 where !app.buttons["Favorites"].firstMatch.isHittable { app.swipeUp(velocity: .slow) }
        picture("home-lower"); tap("Favorites"); see("4 songs"); see(title); picture("favorites")
    }

    /// The two screens of an iPhone Duo, as sizes on an iPad.
    func testOpensLikeABook() throws {
        guard isPad else { throw XCTSkip("the stage needs an iPad's room") }
        launch("-duo", "closed", "-open", "playlist:Sunday", "-do", "wait:4;unfold;wait:14;fold")
        see("8 songs"); XCTAssertTrue(app.buttons["mini"].waitForExistence(timeout: 4), "closed, the small player is there")
        see("Clear", 10); see("8 songs")
        XCTAssertFalse(app.buttons["mini"].exists, "open, what plays has its own page")
        let title = text("Sunday Morning, Slowly").frame, queue = app.buttons["Clear"].firstMatch.frame, window = app.windows.firstMatch.frame
        XCTAssertLessThan(title.maxX, window.midX); XCTAssertGreaterThan(queue.minX, window.midX); picture("duo-open")
        app.buttons["Add Songs"].firstMatch.tap(); XCTAssertTrue(app.textFields["line"].waitForExistence(timeout: 4)); keyboard()
        XCTAssertGreaterThan(app.textFields["line"].frame.minX, window.midX, "the results take the right page"); tap("Done")
        XCTAssertTrue(app.buttons["mini"].waitForExistence(timeout: 20), "closed again"); see("8 songs"); picture("duo-closed")
    }

    func testPagesAcross() throws {
        if !isPad || ProcessInfo.processInfo.environment["PICTURES"] == nil { throw XCTSkip("makes pictures of the iPad") }
        XCUIDevice.shared.orientation = .landscapeLeft
        for page in ["home", "playlist:Sunday", "songs", "albums", "artists", "album:Glasshouse", "queue", "search", "artist:Odile Marrow", "player", "new", "settings"] {
            app?.terminate(); launch("-open", page); sleep(2); picture("side-" + page.prefix { $0 != ":" })
        }
    }

    func testAcross() throws {
        guard isPad else { throw XCTSkip("the iPad turns, the phone's player does in its own picture") }
        XCUIDevice.shared.orientation = .landscapeLeft
        launch("-open", "playlist:Sunday")
        see("8 songs"); picture("across")
        let before = text("5, Blue Hour").frame.minX
        startTyping()
        app.textFields["line"].typeText("salt")
        tap("Add Salt Bin"); see("Added as number 9"); picture("across-typing")
        XCTAssertEqual(text("7, Symphony").frame.minX, before, "the playlist stays where it is")
        tap("Done")
        XCTAssertTrue(app.textFields["line"].waitForNonExistence(timeout: 4), "Done should close the results")
        see("Queue"); picture("across-sidebar")
        text("Now Playing").tap(); see("Playing from"); picture("across-player")
    }

    /// Puts both widgets on the simulator's home screen and presses play in one.
    func testWidgets() throws {
        launch("-open", "playlist:Sunday"); see("8 songs"); sleep(2)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard"), isDuo = isShort
        XCUIDevice.shared.press(.home); sleep(1)
        // On an iPhone Duo with iOS 27.3 the simulated button does nothing.
        if app.state == .runningForeground { home.activate(); sleep(2) }
        func button(_ names: String...) -> XCUIElement { home.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch }
        for (page, name) in ["Now Playing", "Playlists"].enumerated() {
            let shown = home.descendants(matching: .any).matching(NSPredicate(format: "label == %@", page == 0 ? "Next Song" : "Play Drive to the Coast")).firstMatch
            if shown.waitForExistence(timeout: isDuo ? 6 : 2) { continue }
            // After a start, the simulated iPhone Duo (iOS 27.3) shows the widgets but doesn't tell tests what's in them.
            let there = home.icons.matching(NSPredicate(format: "label == 'needle' AND value CONTAINS 'Widget'")).count
            if isDuo, there > 1 { picture("widgets"); throw XCTSkip("the simulator doesn't tell what's in the widgets") }
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 1.6)
            let edit = button("Edit"); XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
            let add = button("Add Widget"); XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
            let field = home.searchFields.firstMatch; XCTAssertTrue(field.waitForExistence(timeout: 8)); field.tap(); field.typeText("needle"); sleep(2)
            picture("widget-search")
            let app = home.cells.matching(NSPredicate(format: "label CONTAINS[c] 'needle'")).firstMatch
            if app.waitForExistence(timeout: 4) { app.tap() } else { home.staticTexts["needle"].firstMatch.tap() }
            sleep(2)
            // Now Playing small, medium; Playlists medium, large.
            for _ in 0..<(page == 0 ? 1 : 2) { home.swipeLeft(); sleep(1) }
            picture("widget-pick-\(page)")
            let put = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
            XCTAssertTrue(put.waitForExistence(timeout: 5), "no button for \(name)"); put.tap(); sleep(1)
            let done = button("Done"); if done.waitForExistence(timeout: 3) { done.tap() }
            sleep(2)
        }
        picture("widgets")
        // In a widget on an iPhone Duo (iOS 27.3) a tap on the element lands beside it, so there it goes to the place on the screen.
        let play = home.buttons["Play"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 6)); sleep(1)
        func press(_ b: XCUIElement) { if isDuo { home.coordinate(withNormalizedOffset: CGVector(dx: 0.43, dy: 0.565)).tap() } else { b.tap() } }
        press(play)
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: 10), "the widget still says play")
        picture("widgets-playing")
        press(home.buttons["Pause"].firstMatch)
    }

    func testLargeText() {
        launch("-open", "playlist:Sunday", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL")
        see("8 songs"); picture("large")
        app.terminate(); launch("-open", "player", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL", "-theme", "dark")
        see("Playing from"); sleep(1); picture("large-player")
        XCTAssertTrue(top("Next Song").isHittable)
    }

    /// Lets go past the middle of the other row; on the middle, above and below are equally right. Rests there first, as a finger
    /// does: the list follows a little later.
    private func drag(_ handles: XCUIElementQuery, _ from: Int, to: Int) {
        let end = handles.element(boundBy: to).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from > to ? 0.1 : 0.9))
        handles.element(boundBy: from).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.2, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.3)
    }
    private func wait(_ what: @escaping () -> Bool) -> Bool {
        let end = Date.now + 5
        while Date.now < end { if what() { return true }; RunLoop.current.run(until: .now + 0.1) }
        return what()
    }
}
