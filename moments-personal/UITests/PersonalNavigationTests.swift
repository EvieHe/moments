import XCTest

final class PersonalNavigationTests: XCTestCase {
    private func app(run: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"] = run
        app.launch()
        return app
    }

    @MainActor
    func testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart() {
        let run = UUID().uuidString
        let first = app(run: run)
        XCTAssertTrue(first.buttons["write-today"].waitForExistence(timeout: 5))
        first.buttons["write-today"].tap()
        let field = first.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("A quiet afternoon")
        first.buttons["journal-done"].tap()
        XCTAssertTrue(first.staticTexts["A quiet afternoon"].firstMatch.exists)
        first.terminate()

        let reopened = app(run: run)
        let calendarEntry = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ENDSWITH %@",
            "day-", ", journal")).firstMatch
        XCTAssertTrue(calendarEntry.waitForExistence(timeout: 5))
        calendarEntry.tap()
        XCTAssertTrue(reopened.staticTexts["A quiet afternoon"].firstMatch.exists)
        reopened.buttons["Back"].tap()

        reopened.buttons["tab-Journals"].tap()
        let cover = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        cover.tap()
        XCTAssertTrue(reopened.staticTexts["A quiet afternoon"].firstMatch.exists)
        reopened.buttons["Back"].tap()
        reopened.buttons["tab-Time"].tap()
        reopened.buttons["Timeline"].tap()
        let timeline = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "timeline-")).firstMatch
        XCTAssertTrue(timeline.waitForExistence(timeout: 5))
        timeline.tap()
        XCTAssertTrue(reopened.staticTexts["A quiet afternoon"].firstMatch.exists)
    }

    @MainActor
    func testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone() {
        let app = app(run: UUID().uuidString)
        XCTAssertTrue(app.buttons["tab-Time"].waitForExistence(timeout: 5))
        app.buttons["tab-Stickers"].tap()
        XCTAssertTrue(app.staticTexts["No stickers yet"].exists)
        app.buttons["write-today"].tap()
        app.buttons["journal-done"].tap()
        app.buttons["tab-Journals"].tap()
        XCTAssertTrue(app.staticTexts["No journals yet"].exists)
    }
}
