import XCTest

final class MomentsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func testOnlineMomentPersistsAcrossRelaunchAndCalendar() throws {
        let uniqueText = "UI smoke \(UUID().uuidString.prefix(8))"

        let createButton = app.buttons["create.moment.button"]
        XCTAssertTrue(createButton.waitForExistence(timeout: 30), "Create button never appeared")
        waitUntilEnabled(createButton, timeout: 30)
        createButton.tap()

        let editor = app.textViews["moment.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Moment text editor did not appear")
        editor.tap()
        editor.typeText(uniqueText)

        let saveButton = app.buttons["moment.save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 10), "Save button did not appear")
        waitUntilEnabled(saveButton, timeout: 10)
        saveButton.tap()

        XCTAssertTrue(
            app.staticTexts[uniqueText].waitForExistence(timeout: 30),
            "Saved Moment did not appear in Timeline"
        )

        app.terminate()
        app.launch()

        XCTAssertTrue(
            app.staticTexts[uniqueText].waitForExistence(timeout: 30),
            "Moment did not persist after relaunch"
        )

        let calendarTab = app.tabBars.buttons["Calendar"]
        XCTAssertTrue(calendarTab.waitForExistence(timeout: 10), "Calendar tab did not appear")
        calendarTab.tap()

        XCTAssertTrue(
            app.scrollViews["calendar.screen"].waitForExistence(timeout: 10),
            "Calendar screen did not appear"
        )

        let today = app.buttons["calendar.day.\(todayKey())"]
        XCTAssertTrue(today.waitForExistence(timeout: 10), "Today cell did not appear")
        XCTAssertEqual(today.value as? String, "has-moment", "Today is not marked as having a Moment")
        today.tap()

        XCTAssertTrue(
            app.staticTexts[uniqueText].waitForExistence(timeout: 10),
            "Saved Moment was not shown for today in Calendar"
        )
    }

    func testCanCreateSharedSpaceAndGenerateInviteCode() throws {
        let spaceTab = app.tabBars.buttons["Space"]
        XCTAssertTrue(spaceTab.waitForExistence(timeout: 30), "Space tab did not appear")
        spaceTab.tap()

        let createSharedButton = app.buttons["space.create-shared"]
        XCTAssertTrue(createSharedButton.waitForExistence(timeout: 30), "Shared-space action did not appear")
        createSharedButton.tap()

        let nameField = app.textFields["space.shared-name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "Shared-space name field did not appear")

        let createButton = app.buttons["space.shared-create"]
        XCTAssertTrue(createButton.waitForExistence(timeout: 10), "Create shared space button did not appear")
        waitUntilEnabled(createButton, timeout: 10)
        createButton.tap()

        let inviteCode = app.staticTexts["space.invite-code"]
        XCTAssertTrue(inviteCode.waitForExistence(timeout: 30), "Invite code did not appear after creating a shared space")

        let code = inviteCode.label.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(code.count, 6, "Invite code should contain six characters")
        XCTAssertTrue(
            code.allSatisfy { $0.isUppercase || $0.isNumber },
            "Invite code should contain uppercase letters and numbers"
        )

        XCTAssertTrue(app.buttons["space.invite-share"].exists, "Share invite action did not appear")
    }

    private func waitUntilEnabled(_ element: XCUIElement, timeout: TimeInterval) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true"),
            object: element
        )
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "Element never became enabled: \(element)")
    }

    private func todayKey() -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(
            format: "%04d-%02d-%02d",
            parts.year ?? 0,
            parts.month ?? 0,
            parts.day ?? 0
        )
    }
}
