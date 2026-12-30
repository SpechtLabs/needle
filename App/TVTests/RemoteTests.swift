import XCTest

/// Walks through needle with the remote only, on invented music.
@MainActor final class RemoteTests: XCTestCase {
    private var app: XCUIApplication!
    private let remote = XCUIRemote.shared

    override func setUp() async throws { continueAfterFailure = false }
    private func launch(_ a: String...) { app = XCUIApplication(); app.launchArguments = ["-demo", "YES"] + a; app.launch() }
    private func picture(_ name: String) {
        if let folder = ProcessInfo.processInfo.environment["PICTURES"] { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: folder).appending(path: "tv-\(name).png")) }
    }
    private var title: String { app.staticTexts["title"].firstMatch.label }
    private func see(_ t: String, _ line: UInt = #line) {
        let e = app.staticTexts["title"].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 30), "no player", line: line)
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

    func testPlaylists() {
        launch(); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 5)); sleep(1); picture("lists")
        XCTAssertTrue(text("Press to play it from the start").exists)
        remote.press(.down); XCTAssertTrue(text("Press to play it. Hold").waitForExistence(timeout: 3)); picture("lists-other")
        remote.press(.select); see("Dimanche"); XCTAssertTrue(gone("Search"))
        XCTAssertTrue(text("Playing from").waitForExistence(timeout: 5))
    }

    func testMenu() {
        launch(); see("Salt Year")
        remote.press(.select, forDuration: 1); XCTAssertTrue(text("Shuffle the Rest").waitForExistence(timeout: 5)); picture("menu")
        remote.press(.menu); XCTAssertTrue(gone("Shuffle the Rest")); see("Salt Year")
        remote.press(.select, forDuration: 1); XCTAssertTrue(text("Remove from Favorites").waitForExistence(timeout: 5)); sleep(1)
        remote.press(.select); XCTAssertTrue(text("Removed from Favorites").waitForExistence(timeout: 5))
        remote.press(.right); see("赤いポスト")
    }

    func testBackLeavesFromThePlayer() {
        launch(); see("Salt Year")
        remote.press(.menu)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 8) || app.state == .runningBackgroundSuspended)
    }

    func testSearch() {
        launch(); see("Salt Year")
        remote.press(.up); XCTAssertTrue(text("Search").waitForExistence(timeout: 5)); sleep(1)
        for _ in 0..<5 { remote.press(.up) }
        // Up at the very top changes nothing.
        XCTAssertTrue(text("Search").exists); remote.press(.select); sleep(2); picture("search")
        app.typeText("canal"); sleep(1); picture("search-found")
        XCTAssertTrue(text("Canal Lights").waitForExistence(timeout: 5))
    }

    func testPictures() {
        launch("-theme", "light"); see("Salt Year"); picture("player-light")
        remote.press(.up); sleep(2); picture("lists-light"); remote.press(.menu); see("Salt Year"); remote.press(.down); sleep(2); picture("next-light")
        launch("-buttons", "YES"); see("Salt Year"); picture("buttons")
        launch("-resting", "YES"); sleep(6); picture("resting")
        app = XCUIApplication(); app.launchArguments = []; app.launch(); sleep(3); picture("signin")
    }
}
