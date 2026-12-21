//
//  APODUITests.swift
//  SwiftData-SampleUITests
//
//  End-to-end checks of the grid and detail screens. The app is launched with
//  `-UITestStubNetwork`, so `UITestStubURLProtocol` (Debug builds only) answers every
//  request with 100 canned APODs, "Stub APOD 1" … "Stub APOD 100", newest first, dated
//  back from 2026-12-21. Some have special content:
//    #1 "Stub Galaxy" (HTML credit and explanation), #2 "Stub Video File" (.mp4),
//    #3 "Stub YouTube Video", #4 "Stub Unplayable Video", #5 a labelled credit,
//    #6 an image that answers 404.
//

import XCTest

final class APODUITests: XCTestCase {

    /// Must match `UITestStubURLProtocol.launchArgument` (UI tests can't import the app).
    private static let stubNetworkArgument = "-UITestStubNetwork"
    /// Must match `UITestStubURLProtocol.feedFailureArgument`.
    private static let feedFailureArgument = "-UITestStubFeedFailure"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Grid

    @MainActor
    func testGridShowsTheNewestAPODsWithCredits() throws {
        let app = launchApp()

        let first = card(app, date: "2026-12-21")
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        XCTAssertTrue(app.navigationBars["APODS"].exists)
        XCTAssertTrue(first.label.contains("Stub Galaxy"), first.label)
        XCTAssertTrue(first.label.contains("Credit: Jane Doe"), first.label)
        XCTAssertTrue(card(app, date: "2026-12-20").label.contains("Video"), "video cards carry a badge")
        XCTAssertTrue(card(app, date: "2026-12-17").label.contains("Image Credit & Copyright: Old Style Name"))
    }

    @MainActor
    func testGridScrollsToTheOldestOfTheHundred() throws {
        let app = launchApp()
        XCTAssertTrue(card(app, date: "2026-12-21").waitForExistence(timeout: 15))

        // Checking the card after every swipe is slow on a 100-card grid, so swipe in batches.
        let last = card(app, date: "2026-09-13")
        for _ in 0..<10 where !last.isHittable {
            for _ in 0..<4 { app.swipeUp(velocity: .fast) }
        }

        XCTAssertTrue(last.isHittable)
        XCTAssertTrue(last.label.contains("Stub APOD 100"), last.label)
    }

    @MainActor
    func testFeedFailureShowsAnErrorWithRetry() throws {
        let app = launchApp(extraArguments: [Self.feedFailureArgument])

        XCTAssertTrue(app.staticTexts["Couldn't load APODs"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["We're facing some issues!"].exists)
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.exists)

        retry.tap()

        // The stub still fails, so the error comes back after the retry.
        XCTAssertTrue(app.buttons["Retry"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Couldn't load APODs"].exists)
    }

    // MARK: - Detail

    @MainActor
    func testDetailShowsTheWholeEntry() throws {
        let app = launchApp()
        openCard(app, date: "2026-12-21")

        XCTAssertTrue(app.staticTexts["Stub Galaxy"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Credit: Jane Doe"].exists)
        XCTAssertTrue(app.staticTexts["A stub’s explanation & more."].exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '2026'")).firstMatch.exists)
        XCTAssertTrue(app.links["View on NASA"].exists || app.buttons["View on NASA"].exists)
        XCTAssertFalse(app.buttons["Play video"].exists)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(card(app, date: "2026-12-21").waitForExistence(timeout: 10))
    }

    @MainActor
    func testVideoFilePlaysInPlace() throws {
        let app = launchApp()
        openCard(app, date: "2026-12-20")

        let play = app.buttons["Play video"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        play.tap()

        // The still frame and its ▶︎ give way to the player.
        XCTAssertTrue(play.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Stub Video File"].exists)
    }

    @MainActor
    func testYouTubeVideoLinksOutOfTheApp() throws {
        let app = launchApp()
        openCard(app, date: "2026-12-19")

        XCTAssertTrue(app.staticTexts["Stub YouTube Video"].waitForExistence(timeout: 10))
        let watch = app.links["Watch on YouTube"].exists ? app.links["Watch on YouTube"] : app.buttons["Watch on YouTube"]
        XCTAssertTrue(watch.exists)
        XCTAssertFalse(app.buttons["Play video"].exists)
    }

    @MainActor
    func testVideoWithoutASourceHasNoPlayControl() throws {
        let app = launchApp()
        openCard(app, date: "2026-12-18")

        XCTAssertTrue(app.staticTexts["Stub Unplayable Video"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Play video"].exists)
        XCTAssertFalse(app.links["Watch on YouTube"].exists)
        XCTAssertFalse(app.buttons["Watch on YouTube"].exists)
    }

    @MainActor
    func testBrokenImageShowsAPlaceholder() throws {
        let app = launchApp()
        openCard(app, date: "2026-12-16")

        XCTAssertTrue(app.staticTexts["Stub APOD 6"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.images["A stub image, number 6."].exists)
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [Self.stubNetworkArgument] + extraArguments
        app.launch()
        return app
    }

    @MainActor
    private func card(_ app: XCUIApplication, date: String) -> XCUIElement {
        app.descendants(matching: .any)["apod-card-\(date)"].firstMatch
    }

    @MainActor
    private func openCard(_ app: XCUIApplication, date: String) {
        let card = card(app, date: date)
        XCTAssertTrue(card.waitForExistence(timeout: 15), "card \(date) not found")
        card.tap()
    }
}
