//
//  musicfindUITests.swift
//  musicfindUITests
//
//  Created by 项程锦 on 2026/6/30.
//

import XCTest

final class musicfindUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testMistButton() {
        let app = XCUIApplication()
        app.launchArguments = ["--card-surge-test", "--wave-preview", "--garden-fixture", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        let effects = app.buttons["player-effects-button"]
        XCTAssertTrue(effects.waitForExistence(timeout: 10))
        effects.tap()
        let mist = app.buttons["player-mist"]
        let garden = app.buttons["player-garden"]
        XCTAssertTrue(mist.waitForExistence(timeout: 5))
        app.buttons["player-default"].tap()
        garden.tap()
        XCTAssertTrue(garden.isSelected)
        mist.tap()
        XCTAssertTrue(mist.isSelected)
        XCTAssertTrue(garden.isSelected)
        let ripples = app.buttons["player-ripples"]
        XCTAssertFalse(ripples.isEnabled)
        garden.tap()
        ripples.tap()
        XCTAssertTrue(ripples.isSelected)
        XCTAssertTrue(mist.isSelected)
        XCTAssertTrue(app.buttons["wave-palette"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "PlaybackEffects"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["player-default"].tap()
        XCTAssertFalse(mist.isSelected)
        XCTAssertFalse(garden.isSelected)
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // XCUIAutomation Documentation
        // https://developer.apple.com/documentation/xcuiautomation
    }

    @MainActor
    func testHomeColumnsKeepMovingAfterScrollAndPlayerDismissal() async throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let pill = app.descendants(matching: .any)["bottom-player-song"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["正在加载曲库"].waitForNonExistence(timeout: 20))

        func verifyMotion() async throws {
            let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "home-cover-"))
            let tile = try XCTUnwrap(tiles.allElementsBoundByIndex.first {
                app.frame.midY - 140 < $0.frame.midY && $0.frame.midY < app.frame.midY + 140
            })
            let tracked = app.buttons[tile.identifier]
            var positions = [tracked.frame.midY]
            for _ in 0..<3 {
                try await Task.sleep(for: .seconds(2))
                positions.append(tracked.frame.midY)
            }
            XCTAssertGreaterThan(positions.max()! - positions.min()!, 2, "首页封面位置停住：\(positions)")
        }

        try await Task.sleep(for: .seconds(24))
        try await verifyMotion()
        app.scrollViews.firstMatch.swipeUp()
        try await Task.sleep(for: .seconds(5))
        try await verifyMotion()
        let start = pill.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 4, dy: 0)))
        let close = app.buttons["关闭播放器"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        try await Task.sleep(for: .seconds(5))
        try await verifyMotion()
    }

    @MainActor
    func testPlayerCardOpensAndDismisses() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["FLIPMUSIC_SPATIAL_TEST_VECTOR"] = "0.65,-0.2"
        app.launch()

        let pill = app.descendants(matching: .any)["bottom-player-song"].firstMatch
        let close = app.buttons["关闭播放器"]
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["正在加载曲库"].waitForNonExistence(timeout: 20))

        func openCard() {
            // The pill recognizes taps through its drag gesture.
            let start = pill.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 4, dy: 0)))
        }

        openCard()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["fluid-player-song-title"].firstMatch.exists)
        let cardScreenshot = XCTAttachment(screenshot: app.screenshot())
        cardScreenshot.name = "Player card with simulated tilt"
        cardScreenshot.lifetime = .keepAlways
        add(cardScreenshot)
        let snowMenu = app.buttons["雪景效果"]
        for style in ["下雪", "水晶球"] {
            snowMenu.tap()
            let option = app.buttons[style].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 3))
            option.tap()
            XCTAssertEqual(snowMenu.value as? String, style)
        }
        close.tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 5))

        openCard()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.43))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.76)))
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        XCTAssertFalse(close.exists)
    }

    @MainActor
    func testPlayerCardLiquidAtRest() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["FLIPMUSIC_SPATIAL_TEST_VECTOR"] = "0,0"
        app.launch()
        let pill = app.descendants(matching: .any)["bottom-player-song"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["正在加载曲库"].waitForNonExistence(timeout: 20))
        let start = pill.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 4, dy: 0)))
        XCTAssertTrue(app.buttons["关闭播放器"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Player card liquid at rest"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testLibraryCoverHandoffRecording() throws {
        guard ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == nil else {
            throw XCTSkip("Requires a device music library")
        }
        let app = XCUIApplication()
        app.launch()
        let pill = app.descendants(matching: .any)["bottom-player-song"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["正在加载曲库"].waitForNonExistence(timeout: 20))
        let start = pill.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 4, dy: 0)))
        XCTAssertTrue(app.buttons["关闭播放器"].waitForExistence(timeout: 5))
        let title = app.descendants(matching: .any)["fluid-player-song-title"].firstMatch
        let original = title.value as? String
        app.swipeLeft()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", original ?? ""), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 6), .completed)
        Thread.sleep(forTimeInterval: 2)
        app.swipeRight()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(title.value as? String, original)
    }

    @MainActor
    func testPlayerCardSwipesToNextAndPreviousSong() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--card-surge-test", "--card-surge-economy"]
        app.launch()

        let track = app.descendants(matching: .any)["fluid-player-song-title"].firstMatch
        XCTAssertTrue(track.waitForExistence(timeout: 10))
        XCTAssertEqual(track.value as? String, "1")

        app.swipeLeft(velocity: .slow)
        let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "2"), object: track)
        XCTAssertEqual(XCTWaiter.wait(for: [next], timeout: 5), .completed)

        app.swipeRight(velocity: .fast)
        let previous = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: track)
        XCTAssertEqual(XCTWaiter.wait(for: [previous], timeout: 5), .completed)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
