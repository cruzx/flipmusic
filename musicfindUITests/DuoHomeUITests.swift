import XCTest

final class DuoHomeUITests: XCTestCase {
    @MainActor
    func testBrowseLibraryPlaylistRecords() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
#if targetEnvironment(simulator)
        app.launchArguments = ["--record-rack-preview"]
        app.launch()
#else
        app.launch()
        let playlists = app.buttons["选择播放列表"]
        try XCTSkipUnless(playlists.waitForExistence(timeout: 20), "需要有歌单的 Apple Music 曲库")
        playlists.tap()
#endif
        let confirm = app.buttons["确认"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let rack = app.descendants(matching: .any)["playlist-record-rack"].firstMatch
        let initial = rack.value as? String
#if targetEnvironment(simulator)
        let start = rack.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -14)))
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 3))
        XCTAssertEqual(rack.value as? String, initial)
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -40)))
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 3))
        XCTAssertTrue((rack.value as? String)?.contains("Daylight") == true)
#endif
        rack.swipeUp(velocity: .fast)
        rack.swipeUp(velocity: .fast)
        if rack.value as? String == initial { rack.swipeDown(velocity: .fast) }
        XCTAssertNotEqual(rack.value as? String, initial)
        rack.swipeDown(velocity: .fast)
        XCTAssertTrue(confirm.exists)
        app.buttons["关闭播放列表"].tap()
        XCTAssertTrue(confirm.wait(for: \.isHittable, toEqual: false, timeout: 3))
    }

#if targetEnvironment(simulator)
    @MainActor
    func testConfirmPlaylistFinishesTransition() {
        let app = XCUIApplication()
        app.launchArguments = ["--record-rack-preview"]
        app.launch()
        let confirm = app.buttons["确认"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(confirm.wait(for: \.isHittable, toEqual: false, timeout: 3))
        XCTAssertEqual(app.state, .runningForeground)
    }
#endif

    @MainActor
    func testOpenSettingsFromHome() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        let settings = app.buttons["open-my-music"]
        let duoSettings = app.buttons["duo-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20) || duoSettings.exists)
        (settings.exists ? settings : duoSettings).tap()
        XCTAssertTrue(app.buttons["关闭设置"].waitForExistence(timeout: 2))
        let title = app.staticTexts["设置"]
        XCTAssertTrue(title.exists)
        let initialY = title.frame.minY
        title.swipeDown()
        XCTAssertTrue(title.exists)
        XCTAssertEqual(title.frame.minY, initialY, accuracy: 2)
        app.buttons["关闭设置"].tap()
        XCTAssertFalse(title.exists)
    }

    @MainActor
    func testHomeEasterEggSettingPersists() {
        let app = XCUIApplication()
        func openSetting() -> XCUIElement {
            app.launch()
            let entry = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["open-my-music", "duo-settings"])).firstMatch
            XCTAssertTrue(entry.waitForExistence(timeout: 15))
            entry.tap()
            let toggle = app.switches["home-easter-egg-toggle"].firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 4))
            if !toggle.isHittable { app.swipeUp() }
            return toggle
        }
        let toggle = openSetting()
        let original = toggle.value as? String
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        let changed = toggle.value as? String
        XCTAssertNotEqual(original, changed)
        app.terminate()
        let restored = openSetting()
        XCTAssertEqual(restored.value as? String, changed)
        restored.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
    }

    @MainActor
    func testQueueSettingsAndDisablingDuoLayout() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--duo-home"]
        app.launch()
        let queue = app.buttons["duo-queue"]
        XCTAssertTrue(queue.waitForExistence(timeout: 30))
        queue.tap()
        let done = app.buttons["完成"]
        if !done.waitForExistence(timeout: 3) { queue.tap() }
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["播放队列"].exists)
        done.tap()
        app.buttons["duo-settings"].tap()
        let toggle = app.switches["duo-layout-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        if !toggle.isHittable { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        app.buttons["关闭设置"].tap()
        XCTAssertTrue(app.buttons["open-my-music"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["duo-settings"].exists)
    }
}
