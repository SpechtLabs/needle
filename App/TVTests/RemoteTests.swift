import XCTest

/// Walks through needle with the remote only, on invented music.
@MainActor final class RemoteTests: XCTestCase {
    private var app: XCUIApplication!
    /// A press in the first moment after the start gets lost, because the player isn't listening yet.
    private var isFresh = false
    private let remote = XCUIRemote.shared

    override func setUp() async throws { continueAfterFailure = false }
    private func launch(_ a: String...) { app = XCUIApplication(); app.launchArguments = ["-demo", "YES"] + a; app.launch(); isFresh = true }
    private func picture(_ name: String) {
        if let folder = ProcessInfo.processInfo.environment["PICTURES"] { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: folder).appending(path: "tv-\(name).png")) }
    }
    private var title: String { app.staticTexts["title"].firstMatch.label }
    private func see(_ t: String, _ line: UInt = #line) {
        let e = app.staticTexts["title"].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 30), "no player", line: line)
        if isFresh { sleep(1); isFresh = false }
        let p = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", t), object: e)
        XCTAssertEqual(XCTWaiter.wait(for: [p], timeout: 6), .completed, "“\(title)” plays, not “\(t)”", line: line)
    }
    private func text(_ start: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    private func gone(_ start: String) -> Bool { text(start).waitForNonExistence(timeout: 5) }

    func testRing() {
        launch(); see("Salt Year"); picture("player")
        // The added songs come first, and left within three seconds goes back.
        remote.press(.right); see("赤いポスト"); picture("japanese")
        remote.press(.left); see("Salt Year")
        remote.press(.select); XCTAssertTrue(text("Playing from").waitForExistence(timeout: 5))
        remote.press(.playPause); XCTAssertTrue(text("Paused in").waitForExistence(timeout: 5))
    }

    func testHoldingWindsAndDoesntSkip() {
        launch(); see("Salt Year")
        let place = app.descendants(matching: .any)["Position"].firstMatch
        let before = place.value as? String ?? ""
        remote.press(.right, forDuration: 2)
        see("Salt Year"); XCTAssertTrue(before.hasPrefix("1:12"), before)
        let after = place.value as? String ?? ""
        XCTAssertFalse(after.hasPrefix("1:1") || after.hasPrefix("0:"), after)
    }

    func testNextAndBack() {
        launch(); see("Salt Year")
        remote.press(.down); XCTAssertTrue(text("Rest of Drive").waitForExistence(timeout: 5)); picture("next")
        remote.press(.down); picture("next-second")
        remote.press(.menu); see("Salt Year")
        // Up from the first song leads back as well.
        remote.press(.down); XCTAssertTrue(text("Rest of Drive").waitForExistence(timeout: 5)); sleep(1)
        remote.press(.up); XCTAssertTrue(gone("Rest of Drive")); see("Salt Year")
        remote.press(.down); XCTAssertTrue(text("Rest of Drive").waitForExistence(timeout: 5)); sleep(1)
        remote.press(.down); remote.press(.select); see("Canal Lights")
    }

    func testBackLeavesTheRestingPictureFirst() {
        launch("-resting", "YES"); sleep(6)
        XCTAssertFalse(app.staticTexts["title"].exists, "not resting")
        remote.press(.menu); see("Salt Year"); XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(text("Paused in").exists)
        // The player is the top of needle, so from there it's the Home Screen.
        remote.press(.menu); XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
    }

    func testPlaylists() {
        launch(); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 5)); sleep(1); picture("lists")
        XCTAssertTrue(text("Press to play it from the start").exists)
        remote.press(.down); XCTAssertTrue(text("Press to play it. Hold").waitForExistence(timeout: 3)); picture("lists-other")
        remote.press(.select); see("Dimanche"); XCTAssertTrue(gone("Search"))
        XCTAssertTrue(text("Playing from").waitForExistence(timeout: 5))
    }

    func testShared() {
        launch("-situation", "shared"); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 5))
        for _ in 0..<8 where !text("From Ben").exists { remote.press(.down); usleep(400_000) }
        XCTAssertTrue(text("From Ben").waitForExistence(timeout: 3))
        for _ in 0..<2 { remote.press(.down); usleep(400_000) }
        sleep(1); picture("lists-shared")
    }

    /// Going to the first or last row stays on the page; only another press from there leaves it.
    func testEveryRowCanBeReached() {
        launch(); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 5)); sleep(1)
        var steps = 0
        while steps < 20, !app.buttons.allElementsBoundByIndex.last!.hasFocus { remote.press(.down); sleep(1); steps += 1; XCTAssertTrue(text("Search").exists || text("Press to play it").exists, "the page closed after \(steps) presses") }
        XCTAssertGreaterThan(steps, 1); picture("lists-last")
        remote.press(.down); XCTAssertTrue(gone("Press to play it")); see("Salt Year")
        remote.press(.down); XCTAssertTrue(text("Rest of Drive").waitForExistence(timeout: 5)); sleep(1)
        remote.press(.down); sleep(1); remote.press(.up); sleep(1)
        XCTAssertTrue(text("Rest of Drive").exists, "going up to the first song closed the page")
        remote.press(.up); XCTAssertTrue(gone("Rest of Drive")); see("Salt Year")
    }

    func testMenu() {
        launch(); see("Salt Year")
        remote.press(.select, forDuration: 1); XCTAssertTrue(text("Shuffle the Rest").waitForExistence(timeout: 5)); picture("menu")
        remote.press(.menu); XCTAssertTrue(gone("Shuffle the Rest")); see("Salt Year")
        remote.press(.select, forDuration: 1); XCTAssertTrue(text("Remove from Favorites").waitForExistence(timeout: 5)); sleep(1)
        remote.press(.select); XCTAssertTrue(text("Removed from Favorites").waitForExistence(timeout: 5))
        remote.press(.right); see("赤いポスト")
    }

    func testSteering() {
        launch(); see("Salt Year")
        remote.press(.select, forDuration: 1); XCTAssertTrue(text("Suggest More or Less").waitForExistence(timeout: 5)); sleep(1)
        remote.press(.down); remote.press(.down); remote.press(.select)
        XCTAssertTrue(text("Less Often").waitForExistence(timeout: 5)); sleep(1); picture("steer")
        remote.press(.down); remote.press(.select); XCTAssertTrue(text("Suggested less often").waitForExistence(timeout: 5))
    }

    /// Letting go of the centre must not press the first entry of the menu it opened.
    func testLettingGoPressesNothing() {
        continueAfterFailure = true
        launch(); see("Salt Year")
        for time in [0.5, 0.6, 0.8, 1.2] {
            remote.press(.select, forDuration: time); sleep(1); picture("hold-\(time)")
            XCTAssertTrue(text("Shuffle the Rest").exists, "no menu after \(time) seconds")
            XCTAssertTrue(text("Remove from Favorites").exists, "the heart changed after \(time) seconds")
            remote.press(.menu); XCTAssertTrue(gone("Shuffle the Rest"))
        }
    }

    func testBackLeavesFromThePlayer() {
        launch(); see("Salt Year")
        remote.press(.menu)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 8) || app.state == .runningBackgroundSuspended)
    }

    /// The remote can't talk here, so the words come from the keyboard of the same text entry.
    func testDescribe() {
        launch(); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Describe a Playlist").waitForExistence(timeout: 8)); sleep(1)
        for _ in 0..<8 where !text("Describe a Playlist").hasFocus { remote.press(.up); sleep(1) }
        XCTAssertTrue(text("For instance").waitForExistence(timeout: 3)); picture("describe")
        remote.press(.select); sleep(2); picture("describe-talk")
        app.typeText("Slow, with a harp"); sleep(1); picture("describe-said")
        press("Done"); XCTAssertTrue(text("Slow Afternoon").waitForExistence(timeout: 10)); picture("describe-writing")
        XCTAssertTrue(text("Not saved yet").waitForExistence(timeout: 15)); sleep(1); picture("describe-done")
        // Back, and it's the row with the focus above the playlists.
        remote.press(.menu); XCTAssertTrue(text("Press to open it").waitForExistence(timeout: 5)); sleep(1); picture("describe-kept")
        remote.press(.select); XCTAssertTrue(text("Save").waitForExistence(timeout: 5)); sleep(1)
        // Change it in words, then save it.
        remote.press(.right); remote.press(.right); sleep(1); picture("describe-change"); remote.press(.select); sleep(2)
        app.typeText("less loud"); sleep(1); press("Done")
        XCTAssertTrue(text("Not saved yet · 4").waitForExistence(timeout: 15)); picture("describe-changed")
        sleep(1); remote.press(.right); sleep(1); remote.press(.select)
        XCTAssertTrue(text("Press to play it").waitForExistence(timeout: 8)); XCTAssertFalse(text("Not saved yet").exists); picture("describe-saved")
    }
    /// Walks down to a button of the system's keyboard and presses it.
    private func press(_ name: String) {
        let b = app.buttons[name].firstMatch
        for _ in 0..<8 where !(b.exists && b.hasFocus) { remote.press(.down); usleep(600_000) }
        remote.press(.select)
    }

    func testNoModelNoDescribing() {
        launch("-model", "off"); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 8)); sleep(2)
        XCTAssertFalse(text("Describe a Playlist").exists)
    }

    func testSearch() {
        launch(); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 5)); sleep(1)
        for _ in 0..<5 { remote.press(.up) }
        // Up at the very top changes nothing.
        XCTAssertTrue(text("For instance").exists); remote.press(.down); sleep(1); remote.press(.select); sleep(2); picture("search")
        app.typeText("canal"); sleep(1); picture("search-found")
        XCTAssertTrue(text("Canal Lights").waitForExistence(timeout: 5))
    }

    /// The pictures above the apps on the Home Screen, and the button under them. The simulator has needle in the top row.
    func testHomeScreen() {
        launch(); see("Salt Year"); sleep(12)
        remote.press(.home); sleep(2)
        for _ in 0..<2 { remote.press(.right); sleep(2) }
        sleep(2); picture("shelf-home")
        remote.press(.up); sleep(3); picture("shelf-full")
        remote.press(.right); sleep(3); picture("shelf-favorites")
        remote.press(.right); sleep(3); picture("shelf-list")
        remote.press(.select); sleep(4); picture("shelf-played")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8)); XCTAssertTrue(text("Playing from").waitForExistence(timeout: 8))
    }

    /// The buttons on the Home Screen while needle isn't running yet.
    func testLinksStartNeedle() {
        app = XCUIApplication(); app.launchArguments = ["-demo", "YES"]; app.terminate()
        app.open(URL(string: "needle://list?id=favorites")!)
        XCTAssertTrue(text("Press to play it. Hold").waitForExistence(timeout: 30)); sleep(1); picture("link-list")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Favorites'")).firstMatch.hasFocus)
        app.terminate(); app.open(URL(string: "needle://play?id=favorites")!)
        XCTAssertTrue(text("Playing from").waitForExistence(timeout: 30)); XCTAssertTrue(text("Favorites").exists); picture("link-play")
        app.terminate(); app.open(URL(string: "needle://play")!)
        XCTAssertTrue(text("Playing from").waitForExistence(timeout: 30)); see("Salt Year")
    }

    func testPictures() {
        launch("-theme", "light"); see("Salt Year"); picture("player-light")
        remote.press(.up); sleep(2); picture("lists-light"); remote.press(.menu); see("Salt Year"); remote.press(.down); sleep(2); picture("next-light")
        launch("-buttons", "YES"); see("Salt Year"); picture("buttons")
        launch("-resting", "YES"); sleep(6); picture("resting")
        // The resting picture never takes the buttons away from somebody who needs them.
        launch("-buttons", "YES", "-resting", "YES"); see("Salt Year"); XCTAssertTrue(app.buttons["Next Song"].exists)
        app = XCUIApplication(); app.launchArguments = []; app.launch(); sleep(3); picture("signin")
    }
}
