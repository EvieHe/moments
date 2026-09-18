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


    func testSharedSpaceTwoUserRoundTrip() throws {
        let runID = UUID().uuidString.lowercased()
        let deviceA = "ui-shared-a-\(runID)"
        let deviceB = "ui-shared-b-\(runID)"
        let sharedMoment = "Shared UI \(runID.prefix(8))"

        relaunch(deviceID: deviceA)

        let spaceTab = app.tabBars.buttons["Space"]
        XCTAssertTrue(spaceTab.waitForExistence(timeout: 30), "Space tab did not appear for user A")
        spaceTab.tap()

        let before = currentSpaceSelectionIdentifiers()
        let createShared = app.buttons["space.create-shared"]
        XCTAssertTrue(createShared.waitForExistence(timeout: 20))
        createShared.tap()

        let create = app.buttons["space.shared-create"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        waitUntilEnabled(create, timeout: 10)
        create.tap()

        let inviteCode = app.staticTexts["space.invite-code"]
        XCTAssertTrue(inviteCode.waitForExistence(timeout: 30), "User A did not receive an invite code")
        let code = inviteCode.label.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(code.count, 6)

        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()

        guard let sharedSpaceIdentifier = waitForNewSpaceIdentifier(previous: before, timeout: 20) else {
            XCTFail("Could not identify the newly created shared space")
            return
        }

        relaunch(deviceID: deviceB)

        let bSpaceTab = app.tabBars.buttons["Space"]
        XCTAssertTrue(bSpaceTab.waitForExistence(timeout: 30), "Space tab did not appear for user B")
        bSpaceTab.tap()

        let join = app.buttons["space.join"]
        XCTAssertTrue(join.waitForExistence(timeout: 20))
        join.tap()

        let codeField = app.textFields["space.join-code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 10))
        codeField.tap()
        codeField.typeText(code)

        let joinSubmit = app.buttons["space.join-submit"]
        XCTAssertTrue(joinSubmit.waitForExistence(timeout: 10))
        waitUntilEnabled(joinSubmit, timeout: 10)
        joinSubmit.tap()

        let createMoment = app.buttons["create.moment.button"]
        XCTAssertTrue(createMoment.waitForExistence(timeout: 30), "Shared space did not become active for user B")
        waitUntilEnabled(createMoment, timeout: 20)
        createMoment.tap()

        let editor = app.textViews["moment.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText(sharedMoment)

        let save = app.buttons["moment.save"]
        waitUntilEnabled(save, timeout: 10)
        save.tap()

        let timelineTab = app.tabBars.buttons["Timeline"]
        XCTAssertTrue(timelineTab.waitForExistence(timeout: 10))
        timelineTab.tap()
        XCTAssertTrue(
            app.staticTexts[sharedMoment].waitForExistence(timeout: 30),
            "User B could not see the Moment they created in the shared space"
        )

        relaunch(deviceID: deviceA)

        let aSpaceTab = app.tabBars.buttons["Space"]
        XCTAssertTrue(aSpaceTab.waitForExistence(timeout: 30))
        aSpaceTab.tap()

        let sharedSpaceButton = app.buttons[sharedSpaceIdentifier]
        XCTAssertTrue(sharedSpaceButton.waitForExistence(timeout: 30), "Shared space did not reload for user A")
        sharedSpaceButton.tap()

        let aTimelineTab = app.tabBars.buttons["Timeline"]
        aTimelineTab.tap()
        XCTAssertTrue(
            app.staticTexts[sharedMoment].waitForExistence(timeout: 30),
            "User A could not read user B's shared Moment"
        )

        relaunch(deviceID: deviceB)
        let cleanupSpaceTab = app.tabBars.buttons["Space"]
        XCTAssertTrue(cleanupSpaceTab.waitForExistence(timeout: 30))
        cleanupSpaceTab.tap()

        let cleanupSpace = app.buttons[sharedSpaceIdentifier]
        XCTAssertTrue(cleanupSpace.waitForExistence(timeout: 30))
        cleanupSpace.tap()
        app.tabBars.buttons["Timeline"].tap()

        let cleanupMoment = app.staticTexts[sharedMoment]
        XCTAssertTrue(cleanupMoment.waitForExistence(timeout: 30))
        cleanupMoment.press(forDuration: 1.0)
        let deleteAction = app.buttons["Delete Moment"]
        if deleteAction.waitForExistence(timeout: 5) {
            deleteAction.tap()
        }
    }

    private func relaunch(deviceID: String) {
        app.terminate()
        app.launchEnvironment["MOMENTS_TEST_DEVICE_ID"] = deviceID
        app.launch()
    }

    private func currentSpaceSelectionIdentifiers() -> Set<String> {
        let query = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "space.select.")
        )
        return Set((0..<query.count).map { query.element(boundBy: $0).identifier })
    }

    private func waitForNewSpaceIdentifier(previous: Set<String>, timeout: TimeInterval) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let current = currentSpaceSelectionIdentifiers()
            if let created = current.subtracting(previous).first {
                return created
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return nil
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
