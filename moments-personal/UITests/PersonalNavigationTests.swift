import CryptoKit
import UIKit
import XCTest

final class PersonalNavigationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    // Start through the shipping V5 home, then use its real menu to reach
    // the calendar and library exercised by the existing regression suite.
    private func enterOriginalHome(_ app: XCUIApplication) {
        let menu = app.buttons["首页选项"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let original = app.buttons["原首页"].firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        original.tap()
    }

    private func app(run: String, backup: Data? = nil, language: String? = nil,trayDiagnostics:Bool=false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"] = run
        app.launchEnvironment["MOMENTS_UI_BACKUP"] = backup?.base64EncodedString()
        app.launchEnvironment["MOMENTS_UI_LANGUAGE"] = language
        if trayDiagnostics {app.launchEnvironment["MOMENTS_UI_TRAY_DIAGNOSTICS"]="1"}
        app.launch()
        enterOriginalHome(app)
        return app
    }

    @MainActor
    private func assertSinglePickerAction(_ app:XCUIApplication,_ action:String) {
        let button=app.buttons["creation-use-"+action]
        XCTAssertTrue(button.waitForExistence(timeout:8),action)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","creation-use-")).count,1)
        XCTAssertFalse(button.isEnabled,"No image has been selected")
        XCTAssertGreaterThan(button.frame.width,app.frame.width*0.70)
        XCTAssertGreaterThanOrEqual(button.frame.height,44)
        XCTAssertTrue(app.frame.insetBy(dx:-1,dy:-1).contains(button.frame))
        XCTAssertTrue(app.buttons["import-back"].exists)
        XCTAssertTrue(app.buttons["import-camera"].exists)
        XCTAssertFalse(app.buttons["import-close"].exists)
    }

    @MainActor
    func testDailyPickerSingleActionAtAccessibilitySize() {
        let app=XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"]=UUID().uuidString
        app.launchArguments=["-UIPreferredContentSizeCategoryName",UIContentSizeCategory.accessibilityMedium.rawValue]
        app.launch()
        enterOriginalHome(app)
        revealDailyAction(app,"daily-add-empty")
        let daily=app.buttons["creation-daily"]
        XCTAssertTrue(daily.waitForExistence(timeout:8));daily.tap()
        assertSinglePickerAction(app,"daily")
        captureScreenshot(app,name:"Daily-record-accessibility")
        app.buttons["import-back"].tap()
        XCTAssertTrue(daily.waitForExistence(timeout:5))
        app.buttons["import-cancel"].tap()
        XCTAssertTrue(app.buttons["daily-add-empty"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["journal-done"].exists)
    }

    @MainActor
    func testTemplatePhotoPreviewOpensPopulatedEditor() throws {
        let app=app(run:UUID().uuidString)
        let plus=app.buttons["write-today"]
        XCTAssertTrue(plus.waitForExistence(timeout:8));plus.tap()
        let time=app.segmentedControls.buttons["Time"]
        XCTAssertTrue(time.waitForExistence(timeout:8))
        time.tap()
        let template=app.buttons["creation-template-time-nine"]
        XCTAssertTrue(template.waitForExistence(timeout:8));template.tap()
        let fill=app.buttons["creation-fill-photos"]
        XCTAssertTrue(fill.waitForExistence(timeout:8));fill.tap()
        let use=app.buttons["creation-use-template"]
        assertSinglePickerAction(app,"template")
        let grid=app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:10))
        let tile=grid.images.matching(NSPredicate(format:"label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@","Photo,","Image,")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:10))
        let frame=tile.frame,center=CGPoint(x:frame.midX,y:frame.midY)
        guard !frame.isEmpty,!frame.isInfinite,grid.frame.intersection(app.frame).contains(center) else {
            XCTFail("Seeded photo is not visible");return
        }
        if tile.isHittable {tile.tap()}
        else {app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.x-app.frame.minX,dy:center.y-app.frame.minY)).tap()}
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in use.exists && use.isEnabled},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:8),.completed)
        captureScreenshot(app,name:"V4-template-selected-native-photos")
        use.tap()
        let apply=app.buttons["creation-apply-template"]
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:15))
        XCTAssertFalse(apply.exists,"Template fill must not require a second apply confirmation")
        let loaded=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            !apply.exists && self.r4MediaIDs(app,label:"Placed photo").count==1
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[loaded],timeout:10),.completed)
        XCTAssertFalse(app.descendants(matching:.any)["paper-missing-media"].exists)
        captureScreenshot(app,name:"Summer-editor-first-photo")
    }

    @MainActor
    private func revealDailyAction(_ app:XCUIApplication,_ identifier:String) {
        let browse=app.scrollViews["calendar-browse-scroll"].firstMatch
        if identifier == "daily-open-collection",app.buttons["daily-back"].exists {return}
        let button=identifier == "daily-open-collection" ?
            app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","daily-ribbon-record-")).firstMatch :
            app.buttons[identifier]
        XCTAssertTrue(browse.waitForExistence(timeout:5))
        XCTAssertTrue(button.waitForExistence(timeout:5))
        func visible()->Bool {
            let nav=app.buttons["write-today"]
            return button.exists && button.isHittable && !button.frame.isEmpty &&
                browse.frame.insetBy(dx:-1,dy:-1).contains(button.frame) &&
                (!nav.exists || button.frame.maxY<=nav.frame.minY+1)
        }
        for _ in 0..<5 where !visible() {
            let start=browse.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.8))
            start.press(forDuration:0.05,thenDragTo:browse.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.25)))
        }
        XCTAssertTrue(visible(),"Daily action must not be covered by tab bar: "+identifier)
        if visible() {button.tap()}
    }

    @MainActor
    private func openSelectedDailyJournal(_ app:XCUIApplication) {
        XCTAssertFalse(app.buttons["journal-done"].exists,"Selecting a date must not open or create a journal")
        let cards=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","daily-ribbon-record-"))
        if app.buttons["daily-back"].exists || cards.firstMatch.exists {
            revealDailyAction(app,"daily-open-collection")
            app.buttons["daily-collection-options"].tap()
            let action=app.buttons["daily-open-journal"]
            XCTAssertTrue(action.waitForExistence(timeout:5));XCTAssertTrue(action.isHittable);action.tap()
        } else {
            revealDailyAction(app,"daily-add-empty")
            let action=app.buttons["creation-open-journal"]
            XCTAssertTrue(action.waitForExistence(timeout:5));XCTAssertTrue(action.isHittable);action.tap()
        }
    }

    // Text-only creation uses the explicit journal action, not global +.
    @MainActor
    private func tapWriteToday(_ app:XCUIApplication) {
        let tab=app.buttons["tab-Journal"]
        XCTAssertTrue(tab.waitForExistence(timeout:5))
        if !tab.isSelected { tab.tap() }
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.calendar=Calendar(identifier:.gregorian)
        formatter.dateFormat="yyyy-MM-dd"
        let day=app.buttons["day-"+formatter.string(from:.now)]
        let browse=app.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout:5))
        if !day.exists {
            let today=app.buttons["Today"]
            if !today.isHittable { browse.swipeUp() }
            XCTAssertTrue(today.waitForExistence(timeout:5));today.tap()
        }
        for _ in 0..<4 where !day.isHittable { browse.swipeDown() }
        XCTAssertTrue(day.waitForExistence(timeout:5))
        XCTAssertTrue(day.isHittable)
        day.tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:10),"Today did not open the editable journal: "+app.debugDescription)
    }

    @MainActor
    func testNewFixedPaperCanvasShowsPortraitBounds() {
        let app = app(run: UUID().uuidString)
        tapWriteToday(app)
        let paper = app.descendants(matching: .any)["fixed-paper-canvas"].firstMatch
        let viewport = app.scrollViews["paper-viewport"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout: 5))
        XCTAssertTrue(viewport.waitForExistence(timeout: 5))
        let frame = paper.frame
        XCTAssertGreaterThan(frame.width, 0)
        XCTAssertGreaterThan(frame.height, 0)
        XCTAssertEqual(frame.width / max(1, frame.height), 9.0 / 16.0, accuracy: 0.02)
        XCTAssertTrue(viewport.frame.insetBy(dx: -2, dy: -2).contains(frame),
                      "Initial fixed paper must fit inside its viewport")
        XCTAssertFalse(app.descendants(matching: .any)["free-paper-canvas"].firstMatch.exists)
    }

    @MainActor
    func testGlobalCaptureDirectPhotoPickerCancelDoesNotCreateJournal() throws {
        let run=UUID().uuidString
        let app=app(run:run)
        let create=app.buttons["write-today"]
        XCTAssertTrue(create.waitForExistence(timeout:5))
        for _ in 0..<2 {
            create.tap()
            let photos=app.buttons["creation-album"]
            XCTAssertTrue(photos.waitForExistence(timeout:10),"Global + opens the creation sheet")
            XCTAssertTrue(app.buttons["creation-camera"].exists)
            XCTAssertTrue(app.buttons["creation-blank"].exists)
            XCTAssertFalse(app.buttons["creation-journal"].exists)
            XCTAssertTrue(app.buttons["creation-make-sticker"].exists)
            XCTAssertTrue(app.descendants(matching:.any)["creation-center-tabs"].firstMatch.exists)
            captureScreenshot(app,name:"V4-global-center")
            photos.tap()
            let back=app.buttons["import-back"]
            XCTAssertTrue(back.waitForExistence(timeout:8))
            let camera=app.buttons["import-camera"]
            XCTAssertTrue(camera.exists)
            XCTAssertGreaterThanOrEqual(camera.frame.width,44)
            XCTAssertGreaterThanOrEqual(camera.frame.height,44)
            XCTAssertTrue(app.staticTexts["import-selected-count"].exists)
            XCTAssertFalse(app.buttons["creation-source-photos"].exists)
            XCTAssertFalse(app.buttons["creation-source-stickers"].exists)
            for action in ["free","extract"] {
                let button=app.buttons["creation-use-"+action]
                XCTAssertTrue(button.exists)
                XCTAssertFalse(button.isEnabled)
            }
            XCTAssertFalse(app.buttons["import-next"].exists)
            back.tap()
            app.buttons["import-cancel"].tap()
            XCTAssertTrue(create.waitForExistence(timeout:5))
            XCTAssertFalse(app.buttons["journal-done"].exists)
        }
        app.terminate()
        let reopened=self.app(run:run)
        openLibrary(reopened,section:"Journals")
        XCTAssertTrue(reopened.staticTexts["No pages yet"].waitForExistence(timeout:5))
    }

    /// The CI harness seeds a real image into the isolated simulator Photos
    /// library. No app-side route or picker result is injected.
    // r4 replaces independent generation sheets with live fixed-paper Layout,
    // Paper assets and Content. IDs, no-write cancellation and undo remain gates.
    @MainActor
    private func r4MediaIDs(_ app: XCUIApplication, label: String = "Placed sticker") -> Set<String> {
        Set(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
            .allElementsBoundByIndex.map(\.identifier).filter { $0.hasPrefix("paper-object-") })
    }

    @MainActor
    private func r4FitLegacyPaperIfNeeded(_ app: XCUIApplication) {
        if !app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch.exists {
            app.buttons["studio-page-menu"].tap()
            app.buttons["studio-fit-legacy-paper"].tap()
            app.alerts["Adapt legacy paper?"].buttons["Fit to notebook"].tap()
            XCTAssertTrue(app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch.waitForExistence(timeout:5))
        }
    }

    @MainActor
    private func r4OpenLayout(_ app: XCUIApplication) {
        let layout = app.buttons["editor-layout-menu"]
        if app.buttons["Close Layout"].exists { return }
        XCTAssertTrue(layout.waitForExistence(timeout: 8)); layout.tap()
        XCTAssertTrue(app.buttons["Close Layout"].waitForExistence(timeout:8))
    }

    @MainActor
    private func r6ChooseLayoutMedia(_ app:XCUIApplication) {
        let choose=app.buttons["layout-choose-media"]
        XCTAssertTrue(choose.waitForExistence(timeout:5))
        choose.tap()
        let library=app.buttons["Choose from stickers"]
        XCTAssertTrue(library.waitForExistence(timeout:5)); library.tap()
        XCTAssertTrue(app.buttons["tray-add-selected"].waitForExistence(timeout:8))
    }

    @MainActor
    private func r4ConfirmStickers(_ app: XCUIApplication, count: Int) {
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(tiles.count, count)
        let ids = (0..<count).map { tiles.element(boundBy: $0).identifier }
        for id in ids { app.buttons[id].tap() }
        let add = app.buttons["tray-add-selected"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.label, "Add selected (\(count))")
        XCTAssertTrue(add.isEnabled); add.tap()
    }

    // Keep the historical test names for focused CI and migration tracking.
    // MF-20261213-LAYOUT supersedes ordinary layout previews/Apply.
    @MainActor
    private func directLayoutCandidates(_ app:XCUIApplication)->XCUIElementQuery {
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","direct-layout-"))
    }

    @MainActor
    private func openDirectLayoutCandidates(_ app:XCUIApplication) {
        let candidates=directLayoutCandidates(app)
        if !candidates.firstMatch.exists {
            let select=app.buttons["Select page media"]
            XCTAssertTrue(select.waitForExistence(timeout:5));select.tap()
            let all=app.buttons["paper-multi-all"]
            XCTAssertTrue(all.waitForExistence(timeout:5));all.tap()
        }
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout:8))
    }

    @MainActor
    private func r4ApplyLayout(_ app: XCUIApplication) {
        openDirectLayoutCandidates(app)
        let candidates=directLayoutCandidates(app)
        XCTAssertGreaterThanOrEqual(candidates.count,2)
        candidates.firstMatch.tap()
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        let close=app.buttons["Close Layout"]
        if close.exists {close.tap()}
    }

    @MainActor
    private func r4OpenPaper(_ app: XCUIApplication) {
        app.buttons["editor-paper-style"].tap()
        XCTAssertTrue(app.buttons["paper-section-All"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["page-style-Look"].exists)
    }

    @MainActor
    func testCompositionCurrentPagePreviewCancelApplyUndo() throws {

        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap(); openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 8))
        r4FitLegacyPaperIfNeeded(app)
        let stickers = r4MediaIDs(app), photos = r4MediaIDs(app, label: "Placed photo")
        XCTAssertEqual(stickers.count, 2); XCTAssertEqual(photos.count, 1)
        let undoBefore = app.buttons["Undo edit"].isEnabled
        r4OpenLayout(app)
        XCTAssertTrue(app.buttons["Select page media"].waitForExistence(timeout:8))
        app.buttons["Close Layout"].tap()
        XCTAssertEqual(r4MediaIDs(app), stickers); XCTAssertEqual(r4MediaIDs(app, label: "Placed photo"), photos)
        XCTAssertEqual(app.buttons["Undo edit"].isEnabled, undoBefore, "Opening and closing Layout without choosing must not write")
        r4OpenLayout(app); r4ApplyLayout(app)
        XCTAssertEqual(r4MediaIDs(app), stickers); XCTAssertEqual(r4MediaIDs(app, label: "Placed photo"), photos)
        captureScreenshot(app, name: "Composition-fixed-paper-editable")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        XCTAssertEqual(r4MediaIDs(app), stickers)
    }


    @MainActor
    func testGlobalCapturePickerSelectionUsesExistingTodayJournal() throws {
        let fixture=try mixedJournalBackup()
        let run=UUID().uuidString
        let app=app(run:run,backup:fixture.data)
        let plus=app.buttons["write-today"]
        XCTAssertTrue(plus.waitForExistence(timeout:5))
        plus.tap()
        let album=app.buttons["creation-album"]
        XCTAssertTrue(album.waitForExistence(timeout:10));album.tap()
        XCTAssertTrue(app.buttons["import-back"].waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["import-camera"].exists)
        // iOS 26 exposes remote photo tiles as Image nodes with valid frames
        // but no AX activation point. Select the actual visible tile by its
        // frame, never the aggregate grid label or an arbitrary screen point.
        let grid=app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:10))
        let tiles=grid.images.matching(NSPredicate(format:"label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@","Photo,","Image,"))
        let photo=tiles.firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout:10))
        let frame=photo.frame
        let visible=grid.frame.intersection(app.frame)
        let center=CGPoint(x:frame.midX,y:frame.midY)
        guard !frame.isEmpty, !frame.isInfinite, center.x.isFinite, center.y.isFinite,
              visible.contains(center) else {
            captureScreenshot(app,name:"Global-picker-photo-invalid-frame")
            XCTFail("Seeded Photos tile has no visible center: "+app.debugDescription)
            return
        }
        if photo.isHittable {
            photo.tap()
        } else {
            app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.x-app.frame.minX,dy:center.y-app.frame.minY)).tap()
        }
        let add=app.buttons["creation-use-free"]
        let selected=NSPredicate { _,_ in add.exists && add.isEnabled }
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:selected,object:nil)],timeout:8),.completed,"Confirm actual picker selection: "+app.debugDescription)
        XCTAssertGreaterThanOrEqual(add.frame.height,44)
        XCTAssertTrue(app.staticTexts["import-selected-count"].exists)
        captureScreenshot(app,name:"Import-native-selection")
        app.buttons["creation-target"].tap()
        let diary=app.buttons["import-book-diary"]
        XCTAssertTrue(diary.waitForExistence(timeout:8),"The optional target control must show Diary")
        XCTAssertGreaterThanOrEqual(diary.frame.height,44)
        XCTAssertTrue(app.buttons["import-new-book"].exists)
        captureScreenshot(app,name:"Import-notebook-destination")
        XCTAssertFalse(app.buttons["journal-done"].exists)
        app.buttons["import-new-book"].tap()
        XCTAssertTrue(app.textFields["import-notebook-name"].waitForExistence(timeout:5))
        captureScreenshot(app,name:"Import-new-notebook")
        app.buttons["import-back"].tap()
        XCTAssertTrue(diary.waitForExistence(timeout:5))
        app.buttons["import-back"].tap()
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertTrue(add.isEnabled,"Returning from notebook selection must retain the selection")
        XCTAssertFalse(diary.exists)
        add.tap()
        let free=app.buttons["creation-style-free"]
        XCTAssertTrue(free.waitForExistence(timeout:20))
        captureScreenshot(app,name:"V4-native-style-gallery")
        XCTAssertFalse(app.buttons["journal-done"].exists,"Preparing styles is not a save")
        free.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:20),"Free creation opens an independent Diary page directly")
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo")).count,1)
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,0)
        // The old test name is retained for the CI inventory; the approved
        // behavior now creates a separate page and preserves today's legacy journal.
        app.buttons["journal-done"].tap()
        app.terminate()
        let restored=self.app(run:run)
        restored.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(restored)
        XCTAssertTrue(restored.buttons["journal-done"].waitForExistence(timeout:10))
        XCTAssertEqual(restored.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo")).count,1)
        XCTAssertEqual(restored.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,2)
    }

    @MainActor
    func testDailyEmptyCollectionPagingAndEdgeBackDoNotCreateJournal() throws {
        let run=UUID().uuidString
        let fixture=try mixedJournalBackup()
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        let pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        let diary=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let items=try XCTUnwrap(diary["items"] as? [[String:Any]])
        let sticker=try XCTUnwrap(items.first(where:{$0["kind"] as? String=="sticker"})?["sticker"] as? String)
        let photo=try XCTUnwrap(items.first(where:{$0["kind"] as? String=="photo"})?["sticker"] as? String)
        notebook["pages"]=[String:Any]()
        notebook["dailyStickers"]=[["id":UUID().uuidString,"day":fixture.day,"asset":sticker,
                                    "source":photo,"recorded":1000,"metadata":[:]]]
        root["notebook"]=notebook;root["version"]=4
        let app=app(run:run,backup:try JSONSerialization.data(withJSONObject:root))
        app.buttons["day-"+fixture.day].tap()
        revealDailyAction(app,"daily-open-collection")
        let back=app.buttons["daily-back"]
        let count=app.staticTexts["daily-record-count"]
        XCTAssertTrue(back.waitForExistence(timeout:5))
        XCTAssertTrue(count.waitForExistence(timeout:5))
        XCTAssertTrue(count.label.hasSuffix("· 1"))
        let initial=count.label
        let previous=app.buttons["Previous week"]
        XCTAssertTrue(previous.isHittable);previous.tap()
        let changed=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in count.label != initial && count.label.hasSuffix("· 0")},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[changed],timeout:8),.completed)
        XCTAssertFalse(app.buttons["daily-generate"].exists)
        let previousCount=count.label
        let pagerStart=app.coordinate(withNormalizedOffset:CGVector(dx:0.72,dy:0.52))
        pagerStart.press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.24,dy:0.52)))
        let nextDate=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in count.label != previousCount && count.label.hasSuffix("· 0")},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[nextDate],timeout:6),.completed)
        let reverse=app.coordinate(withNormalizedOffset:CGVector(dx:0.24,dy:0.52))
        reverse.press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.72,dy:0.52)))
        let restoredDate=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in count.label == previousCount},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[restoredDate],timeout:6),.completed)
        let frame=app.frame
        let start=app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:2,dy:frame.height*0.5))
        start.press(forDuration:0.05,thenDragTo:start.withOffset(CGVector(dx:frame.width*0.72,dy:0)))
        XCTAssertTrue(app.buttons["daily-add-empty"].waitForExistence(timeout:8))
        XCTAssertFalse(back.exists)
        // Returning from the collection preserves its selected empty day,
        // even though the redundant expand button is no longer present.
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX");formatter.calendar=Calendar(identifier:.gregorian)
        formatter.dateFormat="yyyy-MM-dd"
        let selected=try XCTUnwrap(formatter.calendar.date(byAdding:.day,value:-7,to:try XCTUnwrap(formatter.date(from:fixture.day))))
        XCTAssertTrue(app.scrollViews["daily-ribbon-"+formatter.string(from:selected)].exists)
        XCTAssertFalse(app.buttons["daily-open-collection"].exists)
        app.terminate()
        let restored=self.app(run:run)
        openLibrary(restored,section:"Journals")
        XCTAssertTrue(restored.staticTexts["No pages yet"].waitForExistence(timeout:5))
    }

    @MainActor
    func testSelectedCalendarDayShowsFivePhotosBelowCalendar() throws {
        let fixture=try mixedJournalBackup()
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        let pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        let diary=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let items=try XCTUnwrap(diary["items"] as? [[String:Any]])
        let stickers=items.filter{$0["kind"] as? String=="sticker"}.compactMap{$0["sticker"] as? String}
        XCTAssertGreaterThanOrEqual(stickers.count,2)
        let recordIDs=(0..<5).map{_ in UUID().uuidString}
        var media=try XCTUnwrap(root["media"] as? [String:String])
        // The store rejects duplicate (day, cutout, original) records. Use
        // five actual originals, not five IDs referring to one same record.
        notebook["dailyStickers"]=try recordIDs.enumerated().map { index,id in
            let sourceImage=UIGraphicsImageRenderer(size:CGSize(width:24,height:24)).image { context in
                UIColor(hue:CGFloat(index)/5,saturation:0.72,brightness:0.8,alpha:1).setFill()
                context.cgContext.fill(CGRect(x:0,y:0,width:24,height:24))
            }
            let bytes=try XCTUnwrap(sourceImage.pngData())
            let source=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
            media[source]=bytes.base64EncodedString()
            return ["id":id,"day":fixture.day,"asset":stickers[index%stickers.count],"source":source,
                    "recorded":1000+index,"metadata":[:]] as [String:Any]
        }
        let dayFormatter=DateFormatter()
        dayFormatter.calendar=Calendar(identifier:.gregorian)
        dayFormatter.locale=Locale(identifier:"en_US_POSIX")
        dayFormatter.dateFormat="yyyy-MM-dd"
        let current=try XCTUnwrap(dayFormatter.date(from:fixture.day))
        let prior=try XCTUnwrap(dayFormatter.calendar.date(byAdding:.day,value:-3,to:current))
        let priorKey=dayFormatter.string(from:prior)
        var daily=try XCTUnwrap(notebook["dailyStickers"] as? [[String:Any]])
        // Three distinct older records give the edge lane an actual stack,
        // not just one dimmed poster; use the existing transparent fixtures.
        let olderRecords=daily.prefix(3).map { record -> [String:Any] in
            var older=record
            older["id"]=UUID().uuidString;older["day"]=priorKey
            return older
        }
        daily.append(contentsOf:olderRecords);notebook["dailyStickers"]=daily
        notebook["dailyRepresentatives"]=[:]
        root["notebook"]=notebook;root["media"]=media;root["version"]=4
        let app=app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:root),language:"en")
        let todayCell=app.buttons["day-"+fixture.day]
        XCTAssertTrue(todayCell.waitForExistence(timeout:5))
        XCTAssertTrue(todayCell.label.contains("Daily stickers"),"A populated calendar date must show a daily mark without a manual representative")
        if dayFormatter.calendar.isDate(prior,equalTo:current,toGranularity:.month) {
            XCTAssertTrue(app.buttons["day-"+priorKey].label.contains("Daily stickers"))
        }
        captureScreenshot(app,name:"Home-calendar-multiple-stickers-without-representative")
        todayCell.tap()
        XCTAssertTrue(app.buttons["daily-back"].waitForExistence(timeout:5),"A recorded date opens its daily collection")
        app.buttons["daily-back"].tap()
        let strip=app.scrollViews["daily-ribbon-"+fixture.day].firstMatch
        let browse=app.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout:5))
        func ribbonVisible() -> Bool {
            guard strip.exists, strip.isHittable else { return false }
            let frame=strip.frame
            return !frame.isEmpty && browse.frame.insetBy(dx:-1,dy:-1).contains(frame)
                && frame.maxY <= app.buttons["write-today"].frame.minY
        }
        for _ in 0..<4 where !ribbonVisible() {
            browse.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.75)).press(
                forDuration:0.05,thenDragTo:browse.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)))
        }
        XCTAssertTrue(ribbonVisible(), app.debugDescription)

        let cards = strip.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","daily-ribbon-record-"))
        let first=cards.firstMatch
        XCTAssertTrue(first.exists)
        let newestCentered=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            first.identifier=="daily-ribbon-record-"+recordIDs[4] && abs(first.frame.midX-strip.frame.midX)<=6
        },object:first)
        XCTAssertEqual(XCTWaiter.wait(for:[newestCentered],timeout:5),.completed)
        XCTAssertEqual(first.frame.midX,strip.frame.midX,accuracy:6,"Newest sticker must be centered")
        XCTAssertEqual(first.identifier,"daily-ribbon-record-"+recordIDs[4])
        XCTAssertFalse(app.buttons["daily-open-collection"].exists)
        let central=cards.allElementsBoundByIndex.filter {
            $0.isHittable && $0.frame.minX>=strip.frame.minX && $0.frame.maxX<=strip.frame.maxX
        }.sorted{$0.frame.minX<$1.frame.minX}
        XCTAssertGreaterThanOrEqual(central.count,2)
        for pair in zip(central,central.dropFirst()) {
            XCTAssertGreaterThanOrEqual(pair.1.frame.minX-pair.0.frame.maxX,-1,"Central stickers must never overlap")
        }
        assertDailyRibbonEdgeInk(app,strip:strip,leading:true)
        captureScreenshot(app,name:"Daily-ribbon-natural-leading-edge")
        // Native virtualization can keep offscreen cards out of the accessibility
        // tree. Record accessible IDs reached by actual swipes rather than
        // trusting a counter which could still hide the final two records.
        // A kinetic fling can skip the middle card between accessibility
        // snapshots. Move one measured pitch and settle before lifting.
        let pitch = central[1].frame.midX - central[0].frame.midX
        XCTAssertGreaterThan(pitch, 0)
        let origin = strip.coordinate(withNormalizedOffset:CGVector(dx:0.80,dy:0.45))
        let destination = origin.withOffset(CGVector(dx:-pitch,dy:0))
        var seen = Set<String>()
        for step in 0...6 {
            for card in cards.allElementsBoundByIndex where card.isHittable { seen.insert(card.identifier) }
            if seen.count == recordIDs.count || step == 6 { break }
            origin.press(forDuration:0.05,thenDragTo:destination,
                         withVelocity:XCUIGestureVelocity(rawValue:180),thenHoldForDuration:0.35)
        }
        XCTAssertEqual(seen,Set(recordIDs.map{"daily-ribbon-record-"+$0}))
        XCTAssertTrue(strip.exists,"Same-day scroll must not leave the selected date")
        XCTAssertFalse(app.buttons["daily-open-journal"].exists,"No persistent journal button below the ribbon")
        XCTAssertFalse(app.buttons["daily-banner-options"].exists)
        XCTAssertTrue(app.buttons["journal-settings"].exists)

        let notebooks=app.staticTexts["Notebooks"].firstMatch
        XCTAssertTrue(notebooks.exists)
        let stableY=notebooks.frame.minY
        let olderRibbon=app.scrollViews["daily-ribbon-"+priorKey].firstMatch
        // If all five fit at this density, an outward swipe is already
        // a legitimate cross-day gesture. The long-list case below verifies
        // scrolling from an interior position never changes dates.
        for _ in 0..<8 where strip.exists && !olderRibbon.exists { strip.swipeRight() }
        XCTAssertTrue(olderRibbon.waitForExistence(timeout:5),"A separate outward swipe skips the two empty dates")
        XCTAssertEqual(notebooks.frame.minY,stableY,accuracy:1)
        captureScreenshot(app,name:"Daily-ribbon-sparse-previous-date")
        for _ in 0..<8 where olderRibbon.exists && !strip.exists {olderRibbon.swipeLeft()}
        XCTAssertTrue(strip.waitForExistence(timeout:5),"Returning across empty dates restores the next day's newest sticker")
        XCTAssertEqual(notebooks.frame.minY,stableY,accuracy:1)
        XCTAssertTrue(app.buttons["day-"+fixture.day].isSelected || strip.exists)
        captureScreenshot(app,name:"Daily-ribbon-return-to-leading-edge")
        // Explicitly selecting an empty date still exposes creation; only
        // horizontal browsing skips it. This must not create a journal.
        let empty=try XCTUnwrap(dayFormatter.calendar.date(byAdding:.day,value:-1,to:current))
        app.buttons["day-"+dayFormatter.string(from:empty)].tap()
        XCTAssertTrue(app.buttons["daily-add-empty"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["journal-done"].exists)
        XCTAssertEqual(notebooks.frame.minY,stableY,accuracy:1)
        captureScreenshot(app,name:"Daily-ribbon-explicit-empty-date")
    }

    @MainActor
    private func assertDailyRibbonEdgeInk(_ app:XCUIApplication,strip:XCUIElement,leading:Bool,
                                          file:StaticString=#filePath,line:UInt=#line) {
        // Verify *rendered pixels*, not the existence of a view or its alpha.
        // The outer 32pt contains a faint, non-overlapping neighboring-day
        // preview. Compare it with the page above the sticker.
        guard let image=app.screenshot().image.cgImage else {
            XCTFail("Missing native screenshot",file:file,line:line);return
        }
        let screen=app.frame,frame=strip.frame
        guard screen.width>0,screen.height>0,!frame.isEmpty else {
            XCTFail("Missing ribbon bounds",file:file,line:line);return
        }
        let sx=CGFloat(image.width)/screen.width,sy=CGFloat(image.height)/screen.height
        func rgb(_ x:CGFloat,_ y:CGFloat)->[UInt8]? {
            let px=floor((x-screen.minX)*sx),py=floor((y-screen.minY)*sy)
            guard px>=0,py>=0,px<CGFloat(image.width),py<CGFloat(image.height),
                  let pixel=image.cropping(to:CGRect(x:px,y:py,width:1,height:1)) else{return nil}
            var bytes=[UInt8](repeating:0,count:4)
            return bytes.withUnsafeMutableBytes {buffer -> [UInt8]? in
                guard let context=CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,
                    bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
                context.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1))
                return [buffer[0],buffer[1],buffer[2]]
            }
        }
        var distinct=0
        for distance in stride(from:CGFloat(6),through:32,by:2) {
            let x=leading ? frame.minX+distance:frame.maxX-distance
            guard let paper=rgb(x,frame.minY+frame.height*0.13) else{continue}
            for y in stride(from:frame.midY-12,through:frame.midY+24,by:2) {
                guard let ink=rgb(x,y) else{continue}
                if zip(paper,ink).contains(where:{abs(Int($0.0)-Int($0.1))>=5}) {distinct+=1}
            }
        }
        XCTAssertGreaterThanOrEqual(distinct,4,"The adjacent day must leave a faint visible silhouette without a stack",file:file,line:line)
    }

    @MainActor
    func testDailyRibbonThirtyRecordsPinchAndSettings() throws {
        let fixture=try mixedJournalBackup()
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        let stickers=try XCTUnwrap(notebook["stickers"] as? [String:Any]).keys.sorted()
        XCTAssertGreaterThanOrEqual(stickers.count,2)
        var media=try XCTUnwrap(root["media"] as? [String:String])
        let ids=(0..<30).map{_ in UUID().uuidString}
        notebook["dailyStickers"]=try ids.enumerated().map {index,id in
            let image=UIGraphicsImageRenderer(size:CGSize(width:32,height:32)).image {context in
                UIColor(hue:CGFloat(index)/30,saturation:0.75,brightness:0.82,alpha:1).setFill()
                context.cgContext.fill(CGRect(x:0,y:0,width:32,height:32))
            }
            let bytes=try XCTUnwrap(image.pngData())
            let key=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
            media[key]=bytes.base64EncodedString()
            return ["id":id,"day":fixture.day,"asset":stickers[index%stickers.count],"source":key,
                    "recorded":1000+index,"metadata":[:]] as [String:Any]
        }
        root["notebook"]=notebook;root["media"]=media;root["version"]=4
        let app=app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:root))
        app.buttons["day-"+fixture.day].tap()
        XCTAssertTrue(app.buttons["daily-back"].waitForExistence(timeout:5))
        app.buttons["daily-back"].tap()
        let strip=app.scrollViews["daily-ribbon-"+fixture.day].firstMatch
        let browse=app.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout:5))
        func visible()->Bool {
            strip.exists && strip.isHittable && browse.frame.insetBy(dx:-1,dy:-1).contains(strip.frame)
                && strip.frame.maxY<=app.buttons["write-today"].frame.minY+1
        }
        for _ in 0..<5 where !visible() {browse.swipeUp()}
        XCTAssertTrue(visible(),app.debugDescription)
        for index in 0..<20 {
            strip.pinch(withScale:index.isMultiple(of:2) ? 1.16:0.86,velocity:index.isMultiple(of:2) ? 1:-1)
            XCTAssertTrue(strip.exists,"Pinch changed the selected date at iteration \(index)")
            XCTAssertFalse(app.buttons["daily-back"].exists,"Pinch entered daily collection")
            XCTAssertFalse(app.buttons["journal-done"].exists,"Pinch began a journal placement")
        }
        captureScreenshot(app,name:"Daily-ribbon-after-twenty-pinches")
        // Reset via the existing Settings drawer, not a new homepage control.
        app.buttons["journal-settings"].tap()
        let done=app.navigationBars["Settings"].buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout:8))
        let display=app.buttons["settings-sticker-display"]
        XCTAssertTrue(display.waitForExistence(timeout:5));display.tap()
        let reset=app.buttons["sticker-list-restore-default"]
        for _ in 0..<6 where !reset.isHittable {app.swipeUp()}
        XCTAssertTrue(reset.isHittable);reset.tap()
        captureScreenshot(app,name:"Daily-ribbon-shared-settings")
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(done.waitForExistence(timeout:5));done.tap()
        XCTAssertTrue(strip.waitForExistence(timeout:5))
        // An explicit date choice restarts at the leading edge; inspect all
        // actual visible IDs rather than trusting the stored count.
        for _ in 0..<5 where !app.buttons["day-"+fixture.day].isHittable {browse.swipeDown()}
        app.buttons["day-"+fixture.day].tap()
        XCTAssertTrue(app.buttons["daily-back"].waitForExistence(timeout:5))
        app.buttons["daily-back"].tap()
        for _ in 0..<5 where !visible(){browse.swipeUp()}
        XCTAssertTrue(visible())
        let cards=strip.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","daily-ribbon-record-"))
        var seen=Set<String>()
        for _ in 0..<24 {
            for card in cards.allElementsBoundByIndex where card.isHittable {
                if strip.frame.intersects(card.frame) {seen.insert(card.identifier)}
            }
            if seen.count==ids.count {break}
            strip.coordinate(withNormalizedOffset:CGVector(dx:0.84,dy:0.5)).press(
                forDuration:0.05,thenDragTo:strip.coordinate(withNormalizedOffset:CGVector(dx:0.24,dy:0.5)))
            XCTAssertTrue(strip.exists,"Inertial same-day browsing must not change dates before all records are reached")
        }
        for _ in 0..<30 where seen.count<ids.count {
            strip.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.5)).press(
                forDuration:0.15,thenDragTo:strip.coordinate(withNormalizedOffset:CGVector(dx:0.60,dy:0.5)))
            for card in cards.allElementsBoundByIndex where card.isHittable {
                if strip.frame.intersects(card.frame) {seen.insert(card.identifier)}
            }
            XCTAssertTrue(strip.exists,"No neighboring dates exist in this fixture")
        }
        XCTAssertEqual(seen,Set(ids.map{"daily-ribbon-record-"+$0}))
        captureScreenshot(app,name:"Daily-ribbon-thirty-records-tail")
        // This fixture has no neighboring dates. Repeated outward drags
        // must leave the rail interactive, not trap it in presentation state.
        for _ in 0..<3 {strip.swipeLeft();XCTAssertTrue(strip.exists)}
        strip.swipeRight()
        XCTAssertTrue(strip.exists)
        let last=try XCTUnwrap(cards.allElementsBoundByIndex.last(where:{$0.isHittable && strip.frame.intersects($0.frame)}))
        last.tap()
        XCTAssertTrue(app.buttons["daily-back"].waitForExistence(timeout:5),"A normal tap must work after the pinch sequence")
        XCTAssertFalse(app.buttons["journal-done"].exists)
    }

    @MainActor
    func testDailyOnlyStickerDetailStyleAndExplicitRestore() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup()
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        let pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        let diary=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let items=try XCTUnwrap(diary["items"] as? [[String:Any]])
        let sticker=try XCTUnwrap(items.first(where:{$0["kind"] as? String=="sticker"})?["sticker"] as? String)
        let photo=try XCTUnwrap(items.first(where:{$0["kind"] as? String=="photo"})?["sticker"] as? String)
        var library=try XCTUnwrap(notebook["stickers"] as? [String:[String:Any]])
        var retained=try XCTUnwrap(library.removeValue(forKey:sticker))
        retained["sourcePhoto"]=photo
        let record=UUID()
        notebook["stickers"]=library
        notebook["retainedDailyStickers"]=[sticker:retained]
        notebook["dailyStickers"]=[["id":record.uuidString,"day":fixture.day,"asset":sticker,
                                    "source":photo,"recorded":1000,"metadata":[:]]]
        root["notebook"]=notebook;root["version"]=4
        let app=app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:root))
        app.buttons["day-"+fixture.day].tap()
        revealDailyAction(app,"daily-open-collection")
        let tile=app.buttons["daily-record-"+record.uuidString]
        XCTAssertTrue(tile.waitForExistence(timeout:8));tile.tap()
        let outline=app.buttons["sticker-studio-Outline"]
        XCTAssertTrue(outline.waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["sticker-art-open"].exists)
        outline.tap()
        let dash=app.buttons["sticker-outline-Dash"]
        XCTAssertTrue(dash.waitForExistence(timeout:5));dash.tap()
        XCTAssertTrue(dash.isSelected,"The daily-only sticker must visibly accept the dashed outline")
        app.buttons["sticker-actions"].tap()
        app.buttons["Restore default"].tap()
        XCTAssertTrue(tile.waitForExistence(timeout:5));tile.tap()
        XCTAssertTrue(outline.waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["sticker-art-open"].exists,"Style edits must not restore a daily-only asset")
        app.buttons["sticker-actions"].tap()
        app.buttons["Restore to collection"].tap()
        XCTAssertTrue(app.buttons["sticker-art-open"].waitForExistence(timeout:5),"Art is available after explicit restoration")
    }

    @MainActor
    func testDailyGenerateInNotebookPreservesDiaryAndCancelDoesNotCreatePage() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup()
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        var pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        let diary=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let objects=try XCTUnwrap(diary["items"] as? [[String:Any]])
        let sticker=try XCTUnwrap(objects.first(where:{$0["kind"] as? String=="sticker"})?["sticker"] as? String)
        let photo=try XCTUnwrap(objects.first(where:{$0["kind"] as? String=="photo"})?["sticker"] as? String)
        let book=UUID(),first=UUID(),record=UUID()
        let key="book:"+book.uuidString.lowercased()+":"+first.uuidString.lowercased()
        pages[key]=["items":[],"finish":"Fine paper"]
        notebook["pages"]=pages
        notebook["books"]=[["id":book.uuidString,"name":"Daily works","finish":"Fine paper",
                            "pageOrder":[first.uuidString],"lastPage":first.uuidString,"updated":1000,"archived":false]]
        notebook["dailyStickers"]=[["id":record.uuidString,"day":fixture.day,"asset":sticker,
                                   "source":photo,"recorded":1000,"metadata":[:]]]
        root["notebook"]=notebook;root["version"]=4
        let run=UUID().uuidString
        let app=app(run:run,backup:try JSONSerialization.data(withJSONObject:root))
        app.buttons["day-"+fixture.day].tap()
        revealDailyAction(app,"daily-open-collection")
        let tile=app.buttons["daily-record-"+record.uuidString]
        XCTAssertTrue(tile.waitForExistence(timeout:8))
        let generate=app.buttons["daily-generate"]
        XCTAssertTrue(generate.isEnabled)
        generate.tap()
        let free=app.buttons["creation-style-free"]
        XCTAssertTrue(free.waitForExistence(timeout:8))
        app.buttons["creation-target"].tap()
        let destination=app.buttons["import-book-"+book.uuidString]
        XCTAssertTrue(destination.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["import-book-diary"].exists)
        app.buttons["import-back"].tap()
        XCTAssertTrue(free.waitForExistence(timeout:5))
        app.buttons["import-cancel"].tap()
        XCTAssertTrue(generate.waitForExistence(timeout:5))
        XCTAssertTrue(tile.exists)
        generate.tap()
        XCTAssertTrue(free.waitForExistence(timeout:8))
        app.buttons["creation-target"].tap()
        XCTAssertTrue(destination.waitForExistence(timeout:5));destination.tap()
        XCTAssertTrue(free.waitForExistence(timeout:5));free.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:12))
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,1)
        captureScreenshot(app,name:"Daily-generated-custom-notebook")
        app.buttons["journal-done"].tap()
        let count=app.buttons["notebook-page-jump"]
        XCTAssertTrue(count.waitForExistence(timeout:8))
        XCTAssertEqual(count.label,"2 / 2","Cancelled chooser must not allocate an empty page")
        app.buttons["Back to journal"].tap()
        app.buttons["day-"+fixture.day].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,2)
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo")).count,1)
        app.buttons["journal-back"].tap()
        revealDailyAction(app,"daily-open-collection")
        XCTAssertTrue(tile.waitForExistence(timeout:8))
    }

    @MainActor
    func testStickerTabShowsDefaultAndEmptyCategoryImport() throws {
        let id=UUID()
        let app=app(run:UUID().uuidString,backup:try stickerBackup(collectionID:id))
        openLibrary(app,section:"Stickers")
        let grid=app.scrollViews["sticker-library-grid"]
        XCTAssertTrue(grid.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["library-import-photos"].isHittable)
        let named=app.buttons["library-category-"+id.uuidString]
        let material=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch
        XCTAssertTrue(material.exists)
        app.buttons["library-category-default"].tap()
        XCTAssertTrue(app.buttons["library-import-photos"].isHittable)
        XCTAssertFalse(material.exists)
        XCTAssertFalse(app.buttons["journal-done"].exists)
        named.tap()
        XCTAssertTrue(material.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["library-import-photos"].isHittable)
        app.buttons["library-category-all"].tap()
        XCTAssertTrue(material.exists)
        app.buttons["library-options"].tap()
        app.buttons["Recently used"].tap()
        XCTAssertTrue(app.staticTexts["No matching stickers"].waitForExistence(timeout:5))
        app.buttons["library-options"].tap()
        app.buttons["library-filter-all"].tap()
        XCTAssertTrue(app.buttons["library-import-photos"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["library-import-photos"].isHittable)
        XCTAssertTrue(app.buttons["library-import-photos"].isEnabled)
        XCTAssertTrue(material.exists)
    }

    @MainActor
    func testStickerLibrarySweepAcrossRowAndColumnAndSelectAll() throws {
        let app=app(run:UUID().uuidString,backup:try sweepStickerBackup(count:11))
        openLibrary(app,section:"Stickers")
        app.buttons["library-options"].tap()
        app.buttons["Grid size"].tap();app.buttons["sticker-columns-4"].tap()
        app.buttons["library-options"].tap();app.buttons["Select stickers"].tap()
        let materials=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-"))
        XCTAssertTrue(materials.firstMatch.waitForExistence(timeout:5))
        let visible=materials.allElementsBoundByIndex.filter { $0.isHittable }
        let y=try XCTUnwrap(visible.map(\.frame.minY).min())
        let row=visible.filter { abs($0.frame.minY-y)<3 }.sorted { $0.frame.minX<$1.frame.minX }
        XCTAssertEqual(row.count,3,"The first grid slot is import, not a selectable asset")
        let first=try XCTUnwrap(row.first),last=try XCTUnwrap(row.last)
        let center=CGVector(dx:0.5,dy:0.5)
        first.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:last.coordinate(withNormalizedOffset:center))
        XCTAssertTrue(app.buttons["Remove selected (3)"].waitForExistence(timeout:5))
        last.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:first.coordinate(withNormalizedOffset:center))
        XCTAssertTrue(app.buttons["Remove selected (0)"].waitForExistence(timeout:5))
        let column=visible.filter { abs($0.frame.midX-first.frame.midX)<3 }.sorted { $0.frame.minY<$1.frame.minY }
        XCTAssertGreaterThanOrEqual(column.count,2)
        // C02: vertical-first movement belongs to native scrolling, not selection.
        first.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:column[1].coordinate(withNormalizedOffset:center))
        XCTAssertTrue(app.buttons["Remove selected (0)"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["sticker-save"].exists)
        // A horizontal-first diagonal crosses a row and then the next row.
        let target=try XCTUnwrap(visible.filter {
            $0.frame.midY>first.frame.midY+20 && abs($0.frame.midX-first.frame.midX)>1.25*abs($0.frame.midY-first.frame.midY)
        }.max(by:{$0.frame.midX<$1.frame.midX}))
        first.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:target.coordinate(withNormalizedOffset:center))
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(target.isSelected)
        XCTAssertFalse(app.buttons["Remove selected (0)"].exists)
        app.buttons["sticker-select-all"].tap()
        XCTAssertTrue(app.buttons["Remove selected (11)"].waitForExistence(timeout:5))
        app.buttons["sticker-select-all"].tap()
        XCTAssertTrue(app.buttons["Remove selected (0)"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["sticker-save"].exists)
        first.tap()
        XCTAssertTrue(app.buttons["Remove selected (1)"].waitForExistence(timeout:5))
    }

    @MainActor
    func testSelectedStickerPinchPreservesSelectionAndNextTapWorks() throws {
        let app=app(run:UUID().uuidString,backup:try sweepStickerBackup(count:6))
        openLibrary(app,section:"Stickers")
        app.buttons["library-options"].tap();app.buttons["Grid size"].tap();app.buttons["sticker-columns-4"].tap()
        app.buttons["library-options"].tap();app.buttons["Select stickers"].tap()
        let tiles=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout:5))
        let selectedID=tiles.element(boundBy:0).identifier
        let otherID=tiles.element(boundBy:1).identifier
        app.buttons[selectedID].tap()
        XCTAssertTrue(app.buttons["Remove selected (1)"].waitForExistence(timeout:5))
        let width=app.buttons[otherID].frame.width
        app.buttons[otherID].pinch(withScale:1.5,velocity:1.1)
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            app.buttons[otherID].exists && app.buttons[otherID].isHittable && app.buttons[otherID].frame.width>width*1.1
        },object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:7),.completed)
        XCTAssertTrue(app.buttons["Remove selected (1)"].exists)
        XCTAssertFalse(app.buttons["sticker-save"].exists)
        app.buttons[otherID].tap()
        XCTAssertTrue(app.buttons["Remove selected (2)"].waitForExistence(timeout:5))
    }

    @MainActor
    func testTrayAndCollectionManagementShareSelectAllWithoutJournalWritesUntilConfirmed() throws {
        let app=app(run:UUID().uuidString,backup:try sweepStickerBackup(count:6),trayDiagnostics:true)
        openLibrary(app,section:"Stickers")
        app.buttons["library-options"].tap();app.buttons["library-menu-new-collection"].tap()
        let name=app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout:5));name.typeText("Sweep")
        app.alerts.buttons["Save"].tap()
        let add=app.buttons["collection-add"]
        XCTAssertTrue(add.waitForExistence(timeout:5));add.tap()
        let all=app.buttons["collection-select-all"]
        XCTAssertTrue(all.waitForExistence(timeout:5))
        let candidates=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","collection-add-item-"))
        let a=candidates.element(boundBy:0),b=candidates.element(boundBy:1)
        XCTAssertTrue(a.waitForExistence(timeout:5));XCTAssertTrue(b.isHittable)
        let center=CGVector(dx:0.5,dy:0.5)
        a.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:b.coordinate(withNormalizedOffset:center))
        XCTAssertEqual(app.buttons["collection-add-confirm"].label,"Add (2)")
        b.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:a.coordinate(withNormalizedOffset:center))
        let removed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Add (0)"),object:app.buttons["collection-add-confirm"])
        XCTAssertEqual(XCTWaiter.wait(for:[removed],timeout:5),.completed,"Reverse sweep must remove both tiles")
        all.tap()
        XCTAssertEqual(app.buttons["collection-add-confirm"].label,"Add (6)")
        all.tap()
        XCTAssertEqual(app.buttons["collection-add-confirm"].label,"Add (0)")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(add.waitForExistence(timeout:5))
        tapWriteToday(app)
        tapEditorTool(app,"Choose from stickers")
        let traySelect=app.buttons["tray-select-stickers"]
        XCTAssertTrue(traySelect.waitForExistence(timeout:5))
        XCTAssertTrue(traySelect.isHittable,"Selection must not be hidden in the navigation overflow menu")
        XCTAssertEqual(traySelect.label,"Cancel selection","Approved default multi-select")
        XCTAssertTrue(traySelect.isSelected)
        let trayOptions=app.descendants(matching:.any).matching(NSPredicate(format:"identifier == %@","library-options")).firstMatch
        XCTAssertTrue(trayOptions.exists)
        XCTAssertTrue(trayOptions.isHittable,"Search, time and recent filters remain directly reachable")
        let trayAll=app.buttons["sticker-select-all"]
        XCTAssertTrue(trayAll.waitForExistence(timeout:5))
        let tray=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-"))
        let c=tray.element(boundBy:0),d=tray.element(boundBy:1)
        XCTAssertTrue(c.waitForExistence(timeout:5));XCTAssertTrue(d.isHittable)
        let cf=c.frame,df=d.frame
        XCTAssertGreaterThan(abs(cf.midX-df.midX),abs(cf.midY-df.midY)*1.20,
            "Tray forward sweep requires horizontal-first coordinates; first=\(cf) second=\(df)")
        c.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:d.coordinate(withNormalizedOffset:center))
        let trayAdd=app.buttons["tray-add-selected"]
        let selectedTwo=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@", "Add selected (2)"),object:trayAdd)
        let result=XCTWaiter.wait(for:[selectedTwo],timeout:5)
        let diagnostics=app.descendants(matching:.any)["tray-sweep-debug"].firstMatch
        let trace=diagnostics.exists ? diagnostics.label:"missing fixture diagnostics"
        XCTAssertEqual(result,.completed,"Forward sweep: "+trayAdd.label+"; "+trace)
        d.coordinate(withNormalizedOffset:center).press(forDuration:0.05,thenDragTo:c.coordinate(withNormalizedOffset:center))
        let selectedNone=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@", "Add selected (0)"),object:trayAdd)
        XCTAssertEqual(XCTWaiter.wait(for:[selectedNone],timeout:5),.completed,"Reverse sweep: "+trayAdd.label)
        trayAll.tap()
        let selectedAll=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@", "Add selected (6)"),object:trayAdd)
        XCTAssertEqual(XCTWaiter.wait(for:[selectedAll],timeout:5),.completed,"Select all: "+trayAdd.label)
        trayAll.tap()
        XCTAssertEqual(trayAdd.label,"Add selected (0)")
        XCTAssertEqual(traySelect.label,"Cancel selection")
        traySelect.tap()
        XCTAssertFalse(trayAll.exists)
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["Placed sticker"].exists)
    }

    @MainActor
    func testLibraryImportPhotoPickerCancelKeepsNamedCategory() throws {
        let id=UUID()
        let app=app(run:UUID().uuidString,backup:try stickerBackup(collectionID:id))
        openLibrary(app,section:"Stickers")
        let category=app.buttons["library-category-"+id.uuidString]
        XCTAssertTrue(category.waitForExistence(timeout:5));category.tap()
        let plus=app.buttons["library-import-photos"]
        XCTAssertTrue(plus.waitForExistence(timeout:5));plus.tap()
        // Real system PhotosPicker surface, not an injected test import.
        let source=app.buttons["creation-album"]
        XCTAssertTrue(source.waitForExistence(timeout:8));source.tap()
        let back=app.buttons["import-back"]
        XCTAssertTrue(back.waitForExistence(timeout:8),"System photo picker must present")
        back.tap()
        app.buttons["import-cancel"].tap()
        XCTAssertTrue(plus.waitForExistence(timeout:5))
        XCTAssertTrue(category.isSelected)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch.exists)
        XCTAssertFalse(app.buttons["journal-done"].exists)
    }

    @MainActor
    func testStickerSweepEdgeAutoScrollDoesNotOpenDetail() throws {
        let app=app(run:UUID().uuidString,backup:try sweepStickerBackup(count:80))
        openLibrary(app,section:"Stickers")
        app.buttons["library-options"].tap();app.buttons["Grid size"].tap();app.buttons["sticker-columns-4"].tap()
        app.buttons["library-options"].tap();app.buttons["Select stickers"].tap()
        let grid=app.scrollViews["sticker-library-grid"]
        XCTAssertTrue(grid.waitForExistence(timeout:5))
        let tiles=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout:5))
        // Start near the bottom and move mostly horizontally into the edge
        // band. Hold there to require sweep-driven scrolling, not native pan.
        let visible=tiles.allElementsBoundByIndex.filter{$0.isHittable && grid.frame.contains(CGPoint(x:$0.frame.midX,y:$0.frame.midY))}
        let edgeY=grid.frame.minY+grid.frame.height*0.97
        let first=try XCTUnwrap(visible.filter {
            $0.frame.midY<edgeY && $0.frame.midX<grid.frame.midX &&
            grid.frame.maxX-24-$0.frame.midX>1.25*(edgeY-$0.frame.midY)
        }.min(by:{$0.frame.midX<$1.frame.midX}))
        let startID=first.identifier,startY=first.frame.midY
        let edge=grid.coordinate(withNormalizedOffset:CGVector(dx:0.90,dy:0.97))
        first.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
            .press(forDuration:0.05,thenDragTo:edge,withVelocity:.slow,thenHoldForDuration:1.5)
        let moved=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            let tile=app.buttons[startID]
            return !tile.exists || !tile.isHittable || tile.frame.midY<startY-80
        },object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[moved],timeout:5),.completed,"Stationary edge hold must scroll")
        let remove=app.buttons.matching(NSPredicate(format:"label BEGINSWITH %@","Remove selected (")).firstMatch
        XCTAssertTrue(remove.exists)
        let count=Int(remove.label.filter { $0.isNumber }) ?? 0
        XCTAssertGreaterThan(count,3)
        XCTAssertFalse(app.buttons["sticker-save"].exists)
    }

    @MainActor
    private func sweepStickerBackup(count:Int) throws -> Data {
        var stickers:[String:Any]=[:],media:[String:String]=[:]
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        for i in 0..<count {
            let image=UIGraphicsImageRenderer(size:CGSize(width:48,height:48),format:format).image { c in
                UIColor(hue:CGFloat(i)/CGFloat(max(1,count)),saturation:0.7,brightness:0.8,alpha:1).setFill()
                c.cgContext.fillEllipse(in:CGRect(x:4,y:4,width:40,height:40))
            }
            let bytes=try XCTUnwrap(image.pngData())
            let key=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
            stickers[key]=["id":key,"day":"2024-10-05","created":1000+i]
            media[key]=bytes.base64EncodedString()
        }
        return try JSONSerialization.data(withJSONObject:["version":1,"notebook":["pages":[:],"drafts":[:],"theme":"Coffee","stickers":stickers],"media":media])
    }

    @MainActor
    private func tapEditorTool(_ app: XCUIApplication, _ label: String) {
        if label=="Write text",app.buttons["editor-add-text"].exists {
            let entry=app.buttons["editor-add-text"]
            XCTAssertTrue(entry.isHittable,"Text must be accessible on the first toolbar screen")
            entry.tap();return
        }
        let content=app.buttons["editor-content-drawer"]
        if ["Write text","Add photo","Take photo","Decor","Choose from stickers"].contains(label),content.exists {
            XCTAssertTrue(content.isHittable);content.tap()
            let action = label == "Choose from stickers" ? "tray-stickers-tab" : label == "Add photo" ? "tray-add-photo" : label
            let item=app.buttons[action].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout:5));XCTAssertTrue(item.isHittable);item.tap()
            return
        }
        let layout=app.buttons["editor-layout-menu"]
        if ["Auto layout","Templates","Photo layouts"].contains(label),layout.exists {
            if !app.buttons["layout-category-Ratio"].exists {layout.tap()}
            let category=label=="Templates" ? "Template":label=="Auto layout" ? "Auto":"Photo"
            let tab=app.buttons["layout-category-"+category]
            XCTAssertTrue(tab.waitForExistence(timeout:5));tab.tap()
            if label != "Templates" {
                let action=app.buttons[label=="Auto layout" ? "layout-open-auto":"layout-open-photo"]
                XCTAssertTrue(action.waitForExistence(timeout:5));action.tap()
            }
            return
        }
        // Photo precision belongs to More in the compact photo dock. A
        // selected sticker still exposes the same capability directly.
        let photoMore=app.buttons["editor-photo-more"]
        if label=="Precise transform and advanced style",photoMore.exists {
            tapScrollableEditorDockButton(app, identifier:"editor-photo-more")
            let precision=app.buttons.matching(NSPredicate(format:"label IN %@",[label,"Precision"])).firstMatch
            XCTAssertTrue(precision.waitForExistence(timeout:5),"More must expose the photo precision inspector")
            XCTAssertTrue(precision.isHittable)
            precision.tap()
            return
        }
        // The selected-object dock replaces the page dock asynchronously.
        // Prefer the actual selected-sticker tool; never tap a departing
        // page-level Style node merely because its AX identifier still exists.
        if label=="Art" {
            let local=app.buttons["editor-sticker-art"]
            if local.waitForExistence(timeout:2) {
                let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == true AND hittable == true"),object:local)
                XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:5),.completed)
                local.tap();return
            }
        }
        let style=app.buttons["editor-page-style"]
        if ["Paper finish","Art"].contains(label),style.exists {
            let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == true AND hittable == true"),object:style)
            XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:5),.completed,"Page Style must remain reachable after the previous transition")
            style.tap()
            let category=app.buttons[label=="Paper finish" ? "page-style-Paper":"page-style-Stickers"]
            XCTAssertTrue(category.waitForExistence(timeout:5));category.tap()
            if label=="Art" {
                let art=app.buttons["page-style-art"]
                XCTAssertTrue(art.waitForExistence(timeout:5));art.tap()
            }
            return
        }
        tapScrollableEditorDockButton(app, identifier: label)
    }

    @MainActor
    private func tapScrollableEditorDockButton(_ app: XCUIApplication, identifier: String, revealFromRight: Bool = false) {
        let button = app.buttons[identifier].firstMatch
        let dock = app.scrollViews["editor-scroll-dock"].firstMatch
        XCTAssertTrue(dock.waitForExistence(timeout: 5))
        func drag(from: CGFloat, to: CGFloat) {
            let start = dock.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
            let end = dock.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        func fullyVisible() -> Bool {
            guard button.exists else { return false }
            let frame = button.frame
            return !frame.isEmpty && dock.frame.insetBy(dx: -1, dy: -1).contains(frame) && button.isHittable
        }
        let passes: [(CGFloat, CGFloat)] = revealFromRight ? [(0.20, 0.82), (0.82, 0.20)] : [(0.82, 0.20), (0.20, 0.82)]
        for (from, to) in passes {
            for _ in 0..<12 {
                if fullyVisible() { button.tap(); return }
                drag(from: from, to: to)
            }
        }
        XCTAssertTrue(fullyVisible(), "Tool must remain fully reachable: \(identifier)")
        if fullyVisible() { button.tap() }
    }

    @MainActor
    func testIterationColdLaunchWithPersistedLegacyPhotoJournal() throws {
        continueAfterFailure = false
        let run = UUID().uuidString
        let initial = app(run: run, backup: try photoBackup())
        XCTAssertTrue(initial.buttons["tab-Journal"].waitForExistence(timeout: 10))
        initial.terminate()
        let reopened = app(run: run)
        XCTAssertTrue(reopened.buttons["tab-Journal"].waitForExistence(timeout: 10))
        openLibrary(reopened, section: "Journals")
        let cover = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        cover.tap()
        enterNotebookEditor(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertEqual(reopened.descendants(matching: .any)["journal-text"].firstMatch.value as? String, "A photo memory")
        XCTAssertTrue(reopened.buttons["Placed photo"].exists)
    }

    @MainActor
    func testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch() throws {
        continueAfterFailure = false
        let run = UUID().uuidString
        let initial = app(run: run, backup: try photoBackup())
        XCTAssertTrue(initial.buttons["tab-Journal"].waitForExistence(timeout: 10))
        initial.terminate()
        for _ in 0..<3 {
            // Read the same existing notebook without reinjecting fixture.
            let reopened = app(run: run)
            XCTAssertTrue(reopened.buttons["tab-Journal"].waitForExistence(timeout: 10))
            openLibrary(reopened, section: "Journals")
            let cover = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
            XCTAssertTrue(cover.waitForExistence(timeout: 5))
            cover.tap()
            enterNotebookEditor(reopened)
            XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
            XCTAssertEqual(reopened.descendants(matching: .any)["journal-text"].firstMatch.value as? String, "A photo memory")
            XCTAssertTrue(reopened.buttons["Placed photo"].exists)
            reopened.terminate()
        }
    }

    @MainActor
    func testMixedJournalBrowseSurfacesOpenOneCompositionAndKeepStickerLibrarySeparate() throws {
        continueAfterFailure = false
        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        let day = app.buttons["day-\(fixture.day)"]
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Mixed-journal-calendar")
        func verifyEditor() {
            XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.descendants(matching: .any)["journal-text"].firstMatch.value as? String,
                           "A little coffee and flowers")
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Placed sticker")).count, 2)
            XCTAssertTrue(app.buttons["Placed photo"].exists)
            app.buttons["journal-back"].tap()
            let departed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),
                                                    object:app.buttons["journal-done"])
            XCTAssertEqual(XCTWaiter.wait(for:[departed],timeout:5),.completed,
                           "One Back tap must return from the editor to the previous browse surface")
        }
        day.tap()
        openSelectedDailyJournal(app)
        verifyEditor()
        XCTAssertFalse(app.buttons["Timeline"].exists)
        let tabs = ["Journal", "Stickers"].map { app.buttons["tab-\($0)"].frame }
        XCTAssertEqual(tabs[0].width, tabs[1].width, accuracy: 2)
        XCTAssertEqual(tabs[0].midY, tabs[1].midY, accuracy: 2)
        XCTAssertEqual(app.buttons["write-today"].frame.midY, tabs[1].midY, accuracy: 2)
        let create = app.buttons["write-today"].frame
        XCTAssertEqual(create.midX, app.frame.midX, accuracy: 2)
        XCTAssertLessThan(tabs[0].maxX, create.minX)
        XCTAssertLessThan(create.maxX, tabs[1].minX)
        XCTAssertEqual(create.midX - tabs[0].midX, tabs[1].midX - create.midX, accuracy: 2)
        openLibrary(app, section: "Journals")
        let cover = app.buttons["cover-\(fixture.day)"]
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).count, 1)
        XCTAssertGreaterThan(cover.frame.width, app.frame.width * 0.84)
        // This fixture predates paperRatio. Its 340pt canvas expands to
        // include the rotated 190pt photo at y=0.79 plus 24pt of paper.
        // Validate the actual artwork proportions on tall as well as short phones.
        let angle=CGFloat.pi/60
        let width:CGFloat=190
        let halfHeight=width*(sin(angle)+0.625*cos(angle))/2
        let height:CGFloat=max(340,340*0.79+halfHeight+24)
        XCTAssertEqual(cover.frame.width,app.frame.width*0.90,accuracy:2)
        XCTAssertEqual(cover.frame.height,cover.frame.width*height/340,accuracy:2)
        captureScreenshot(app, name: "Mixed-journal-cover")
        cover.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Mixed-journal-editor")
        verifyEditor()
        openLibrary(app, section: "Stickers")
        let stickers = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sticker from "))
        XCTAssertTrue(stickers.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(stickers.count, 2)
        captureScreenshot(app, name: "Mixed-journal-independent-stickers")
    }

    @MainActor
    func testSwipeAcrossJournalCoversDoesNotEnterEditor() throws {
        let fixture = try mixedJournalBackup()
        var backup = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture.data) as? [String: Any])
        var notebook = try XCTUnwrap(backup["notebook"] as? [String: Any])
        var pages = try XCTUnwrap(notebook["pages"] as? [String: Any])
        let page = try XCTUnwrap(pages[fixture.day])
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let previous = formatter.string(from: Calendar.current.date(byAdding: .day, value: -1, to: Date())!)
        pages[previous] = page
        notebook["pages"] = pages
        backup["notebook"] = notebook
        let app = app(run: UUID().uuidString, backup: try JSONSerialization.data(withJSONObject: backup))
        openLibrary(app, section: "Journals")
        let first = app.buttons["cover-\(fixture.day)"]
        func centeredCover(_ cover: XCUIElement) -> Bool {
            guard cover.exists, !cover.frame.isEmpty,
                  abs(cover.frame.midX - app.frame.midX) <= 2 else { return false }
            return cover.isHittable
        }
        func waitForCenteredCover(_ cover: XCUIElement) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                centeredCover(cover)
            }, object: cover)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        }
        waitForCenteredCover(first)
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.5))
        let end = first.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertFalse(app.buttons["journal-done"].exists)
        let second = app.buttons["cover-\(previous)"]
        waitForCenteredCover(second)
        XCTAssertFalse(app.buttons["journal-done"].exists)
        second.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        app.buttons["journal-back"].tap()
        assertNotebookPager(app)
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        let centered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard second.exists, !second.frame.isEmpty,
                  abs(second.frame.midX - app.frame.midX) <= 2 else { return false }
            return second.isHittable
        }, object: second)
        XCTAssertEqual(XCTWaiter.wait(for: [centered], timeout: 5), .completed,
                       "Returning must settle on the same centered, tappable cover")
    }

    @MainActor
    func testTideBrowseModeSwitchKeepsPageAndReaderPath() throws {
        let fixture=try mixedJournalBackup()
        var backup=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(backup["notebook"] as? [String:Any])
        var pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        var page=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        page["paperRatio"]="9:16";pages[fixture.day]=page
        notebook["pages"]=pages;backup["notebook"]=notebook
        backup["version"]=4
        let app=app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:backup))
        openLibrary(app,section:"Journals")
        let cover=app.buttons["cover-"+fixture.day]
        func select(_ identifier:String) {
            if !app.buttons["Page layout"].exists {app.buttons["Notebook options"].tap()}
            app.buttons["Page layout"].tap()
            let option=app.buttons[identifier]
            XCTAssertTrue(option.waitForExistence(timeout:5))
            option.tap()
        }
        func waitCentered(minWidth:CGFloat=0) {
            let centered=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
                cover.exists && cover.isHittable && cover.frame.width>=minWidth &&
                abs(cover.frame.midX-app.frame.midX)<3
            },object:cover)
            XCTAssertEqual(XCTWaiter.wait(for:[centered],timeout:8),.completed)
        }
        select("notebook-presentation-cards")
        waitCentered()
        let cardWidth=cover.frame.width
        select("notebook-presentation-fullscreen")
        waitCentered(minWidth:cardWidth+2)
        XCTAssertFalse(app.buttons["journal-done"].exists)
        let screen=app.descendants(matching:.any)["book-pages-viewport"].firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout:5))
        XCTAssertGreaterThanOrEqual(screen.frame.height,app.frame.height-4,
            "Immersive pager extends behind system and floating control areas")
        XCTAssertEqual(cover.frame.width/max(1,cover.frame.height),9.0/16.0,accuracy:0.025)
        func assertMinimalChrome() {
            let options=app.buttons["Notebook options"]
            XCTAssertTrue(options.isHittable)
            XCTAssertLessThan(options.frame.midY,app.frame.height*0.2)
            for name in ["Back to journal","notebook-page-jump","notebook-new-page","Page layout","journal-reader-edit","Fit all content"] {
                XCTAssertFalse(app.buttons[name].exists,name)
            }
            XCTAssertFalse(app.descendants(matching:.any)["notebook-page-strip"].firstMatch.exists)
        }
        assertMinimalChrome()
        captureScreenshot(app,name:"Tide-full-screen-notebook")
        cover.tap()
        enterNotebookEditor(app)
        app.buttons["journal-done"].tap()
        waitCentered(minWidth:cardWidth+2)
        assertMinimalChrome()
        select("notebook-presentation-cards")
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            cover.exists && cover.isHittable && abs(cover.frame.width-cardWidth)<3 &&
            abs(cover.frame.midX-app.frame.midX)<3
        },object:cover)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:8),.completed)
        captureScreenshot(app,name:"Tide-card-notebook")
        app.terminate()

        page["paperRatio"]="3:4";pages[fixture.day]=page
        notebook["pages"]=pages;backup["notebook"]=notebook
        let portrait=self.app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:backup))
        openLibrary(portrait,section:"Journals")
        let original=portrait.buttons["cover-"+fixture.day]
        waitCenteredPage(portrait,original)
        XCTAssertEqual(original.frame.width/max(1,original.frame.height),0.75,accuracy:0.025)
        portrait.buttons["Page layout"].tap()
        let unavailable=portrait.buttons["notebook-presentation-fullscreen"]
        XCTAssertTrue(unavailable.waitForExistence(timeout:5))
        XCTAssertFalse(unavailable.isEnabled)
    }

    @MainActor
    func testNotebookStripScrubsWithoutEditingAndRestoresPage() throws {
        let fixture = try mixedJournalBackup()
        var backup = try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook = try XCTUnwrap(backup["notebook"] as? [String:Any])
        var pages = try XCTUnwrap(notebook["pages"] as? [String:Any])
        var other = try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"en_US_POSIX")
        formatter.calendar = Calendar(identifier:.gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let previous = formatter.string(from:try XCTUnwrap(Calendar.current.date(byAdding:.day,value:-1,to:.now)))
        var objects = try XCTUnwrap(other["items"] as? [[String:Any]])
        for i in objects.indices { objects[i]["id"] = UUID().uuidString }
        other["items"] = objects
        other.removeValue(forKey:"representative")
        pages[previous] = other
        notebook["pages"] = pages
        backup["notebook"] = notebook

        let app = app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:backup))
        openLibrary(app,section:"Journals")
        let strip = app.descendants(matching:.any)["notebook-page-strip"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout:8))
        let second = app.buttons["cover-"+previous]
        func waitForSecond() {
            let centered = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
                second.exists && second.isHittable && abs(second.frame.midX - app.frame.midX) < 2
            }, object:second)
            XCTAssertEqual(XCTWaiter.wait(for:[centered],timeout:8),.completed)
            XCTAssertFalse(app.buttons["journal-done"].exists)
        }
        let origin = strip.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        origin.press(forDuration:0.08,thenDragTo:origin.withOffset(CGVector(dx:-65,dy:0)))
        waitForSecond()
        XCTAssertTrue(app.buttons["notebook-page-jump"].exists)
        second.tap()
        enterNotebookEditor(app)
        app.buttons["journal-done"].tap()
        assertNotebookPager(app)
        waitForSecond()
        app.buttons["Back to journal"].tap()
        let diary = app.buttons["notebook-diary"]
        XCTAssertTrue(diary.waitForExistence(timeout:8))
        diary.tap()
        waitForSecond()
    }

    @MainActor
    func testWeekViewCancelAndMonthRestoreLeaveCreationUntouched() {
        let app = app(run:UUID().uuidString)
        let header = app.buttons["Go to month"]
        let mode = app.segmentedControls["home-calendar-mode"]
        let dates = app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","day-"))
        func openPicker() {
            XCTAssertTrue(header.waitForExistence(timeout:5))
            header.tap()
            XCTAssertTrue(mode.waitForExistence(timeout:5))
        }
        func expectWeek(_ week:Bool) {
            let settled = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
                !mode.exists && (week ? dates.count == 7 : dates.count >= 28)
            },object:nil)
            XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:8),.completed)
            XCTAssertFalse(app.buttons["journal-done"].exists)
            XCTAssertTrue(app.buttons["write-today"].exists)
            XCTAssertEqual(app.buttons["creation-month-export"].exists,!week)
            if !week {
                XCTAssertGreaterThanOrEqual(app.buttons["creation-month-export"].frame.width,44)
                XCTAssertGreaterThanOrEqual(app.buttons["creation-month-export"].frame.height,44)
                captureScreenshot(app,name:"V4-home-month-header")
            }
        }
        openPicker()
        mode.buttons.element(boundBy:0).tap()
        app.buttons["Cancel"].tap()
        expectWeek(false)
        openPicker()
        mode.buttons.element(boundBy:0).tap()
        app.buttons["Go"].tap()
        expectWeek(true)
        openPicker()
        mode.buttons.element(boundBy:1).tap()
        app.buttons["Go"].tap()
        expectWeek(false)
    }

    @MainActor
    func testV4MixedPhotoStickerSourceSwitchAndExplicitLayout() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        let plus=app.buttons["write-today"]
        XCTAssertTrue(plus.waitForExistence(timeout:8));plus.tap()
        let album=app.buttons["creation-album"]
        XCTAssertTrue(album.waitForExistence(timeout:8));album.tap()
        let grid=app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:10))
        let tile=grid.images.matching(NSPredicate(format:"label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@","Photo,","Image,")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:10))
        let frame=tile.frame,center=CGPoint(x:frame.midX,y:frame.midY)
        XCTAssertTrue(grid.frame.intersection(app.frame).contains(center))
        if tile.isHittable {tile.tap()}
        else {app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.x-app.frame.minX,dy:center.y-app.frame.minY)).tap()}
        let chooseStyle=app.buttons["creation-use-free"]
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in chooseStyle.exists && chooseStyle.isEnabled},object:nil)],timeout:8),.completed)
        app.buttons["creation-source-stickers"].tap()
        let sticker=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","creation-sticker-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout:8));sticker.tap()
        let selectedID=sticker.identifier
        app.buttons["creation-source-photos"].tap()
        XCTAssertTrue(chooseStyle.waitForExistence(timeout:8))
        XCTAssertTrue(chooseStyle.isEnabled)
        app.buttons["creation-source-stickers"].tap()
        let retained=app.buttons[selectedID]
        XCTAssertTrue(retained.waitForExistence(timeout:8));XCTAssertTrue(retained.isSelected)
        captureScreenshot(app,name:"V4-mixed-source-retained")
        let confirm=app.buttons["creation-use-stickers"]
        XCTAssertTrue(confirm.isEnabled);confirm.tap()
        let choices=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","direct-layout-"))
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout:20))
        XCTAssertFalse(app.buttons["journal-done"].exists)
        captureScreenshot(app,name:"V4-mixed-layout-choices")
        choices.firstMatch.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:20))
        XCTAssertEqual(self.r4MediaIDs(app,label:"Placed photo").count,1)
        XCTAssertEqual(self.r4MediaIDs(app,label:"Placed sticker").count,1)
        captureScreenshot(app,name:"V4-mixed-layout-result")
        // Finish directly, without closing the active layout drawer first.
        XCTAssertTrue(app.buttons["Close Layout"].waitForExistence(timeout:5))
        app.buttons["journal-done"].tap()
        XCTAssertTrue(app.buttons["notebook-page-jump"].waitForExistence(timeout:10))
        XCTAssertEqual(app.state,.runningForeground)
        captureScreenshot(app,name:"V4-layout-done-with-drawer")
    }

    @MainActor
    func testV4DiscardEmptyNewBookRestoresOriginalCreationSource() {
        let run=UUID().uuidString
        let app=app(run:run,language:"en")
        let plus=app.buttons["write-today"]
        XCTAssertTrue(plus.waitForExistence(timeout:8));plus.tap()
        let target=app.buttons["creation-target"]
        XCTAssertTrue(target.waitForExistence(timeout:8))
        XCTAssertTrue(target.label.contains("Save to"),target.label)
        target.tap()
        let newBook=app.buttons["import-new-book"]
        XCTAssertTrue(newBook.waitForExistence(timeout:8));newBook.tap()
        let name=app.textFields["import-notebook-name"]
        XCTAssertTrue(name.waitForExistence(timeout:5));name.tap();name.typeText("Temporary book")
        // The home action behind the sheet is also labelled Create.
        // Scope to the notebook form without changing either app control.
        let create=app.collectionViews.cells.buttons["Create"]
        XCTAssertTrue(create.waitForExistence(timeout:5))
        XCTAssertTrue(create.isEnabled)
        create.tap()
        let blank=app.buttons["creation-blank"]
        XCTAssertTrue(blank.waitForExistence(timeout:8));blank.tap()
        let back=app.buttons["journal-back"]
        XCTAssertTrue(back.waitForExistence(timeout:10));back.tap()
        XCTAssertTrue(plus.waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["notebook-page-jump"].exists)
        XCTAssertFalse(app.staticTexts["Temporary book"].exists)
        captureScreenshot(app,name:"V4-discard-new-book-restored")
        plus.tap()
        XCTAssertTrue(blank.waitForExistence(timeout:8));blank.tap()
        let done=app.buttons["journal-done"]
        XCTAssertTrue(done.waitForExistence(timeout:10));done.tap()
        let count=app.buttons["notebook-page-jump"]
        XCTAssertTrue(count.waitForExistence(timeout:8));XCTAssertEqual(count.label,"1 / 1")
        XCTAssertEqual(app.state,.runningForeground)
    }

    @MainActor
    func testV4GlobalBlankDoneReturnsToOnePersistedPage() throws {
        let run=UUID().uuidString
        let app=app(run:run)
        let plus=app.buttons["write-today"]
        XCTAssertTrue(plus.waitForExistence(timeout:8));plus.tap()
        let blank=app.buttons["creation-blank"]
        XCTAssertTrue(blank.waitForExistence(timeout:8));blank.tap()
        let done=app.buttons["journal-done"]
        XCTAssertTrue(done.waitForExistence(timeout:12))
        XCTAssertFalse(blank.exists)
        XCTAssertEqual(app.state,.runningForeground)
        captureScreenshot(app,name:"V4-global-blank-before-done")
        done.tap()
        let position=app.buttons["notebook-page-jump"]
        XCTAssertTrue(position.waitForExistence(timeout:10))
        XCTAssertEqual(position.label,"1 / 1")
        XCTAssertEqual(app.state,.runningForeground)
        captureScreenshot(app,name:"V4-global-blank-after-done")
        app.terminate()
        let reopened=self.app(run:run)
        openLibrary(reopened,section:"Journals")
        let saved=reopened.buttons["notebook-page-jump"]
        XCTAssertTrue(saved.waitForExistence(timeout:10))
        XCTAssertEqual(saved.label,"1 / 1")
        XCTAssertEqual(reopened.state,.runningForeground)
    }

    @MainActor
    func testV4MonthExportWithRecordedStickerCreatesPageInTwoActions() throws {
        let fixture=try mixedJournalBackup()
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        let pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        let diary=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let items=try XCTUnwrap(diary["items"] as? [[String:Any]])
        let sticker=try XCTUnwrap(items.first(where:{$0["kind"] as? String=="sticker"})?["sticker"] as? String)
        let source=try XCTUnwrap(items.first(where:{$0["kind"] as? String=="photo"})?["sticker"] as? String)
        notebook["dailyStickers"]=[["id":UUID().uuidString,"day":fixture.day,"asset":sticker,"source":source,"recorded":1000,"metadata":[:]]]
        root["notebook"]=notebook;root["version"]=4
        let app=app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:root))
        let export=app.buttons["creation-month-export"]
        XCTAssertTrue(export.waitForExistence(timeout:8))
        let search=app.buttons["journal-search-direct"]
        let today=app.buttons["Today"]
        XCTAssertTrue(search.exists);XCTAssertTrue(today.exists)
        XCTAssertLessThan(search.frame.midY,today.frame.midY)
        XCTAssertLessThan(today.frame.midX,export.frame.midX)
        captureScreenshot(app,name:"V4-month-home-recorded")
        let started=Date()
        export.tap()
        let choice=app.buttons["creation-template-time-night"]
        XCTAssertTrue(choice.waitForExistence(timeout:8))
        print("MOMENTS_V4_TIMING|monthly-style-open|"+String(Date().timeIntervalSince(started)))
        captureScreenshot(app,name:"V4-month-prefilled-choices")
        choice.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:15))
        XCTAssertFalse(app.buttons["creation-apply-template"].exists)
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,1)
        captureScreenshot(app,name:"V4-month-created-page")
    }

    @MainActor
    func testV4EmptyMonthExportCancelAndDraftDoNotCreatePage() throws {
        let run=UUID().uuidString
        let app=app(run:run)
        let export=app.buttons["creation-month-export"]
        XCTAssertTrue(export.waitForExistence(timeout:8))
        captureScreenshot(app,name:"V4-month-home-empty")
        export.tap()
        let month=app.buttons["creation-template-time-night"]
        XCTAssertTrue(month.waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["creation-template-calendar-Seven quiet days"].exists)
        XCTAssertFalse(app.buttons["creation-template-calendar-A year in pieces"].exists)
        XCTAssertFalse(app.buttons["creation-template-time-tree"].exists)
        XCTAssertFalse(app.buttons["creation-template-time-nine"].exists)
        XCTAssertTrue(app.buttons["creation-template-time-sea"].exists)
        captureScreenshot(app,name:"V4-empty-month-choices")
        month.tap()
        let blank=app.buttons["creation-empty-template"]
        XCTAssertTrue(blank.waitForExistence(timeout:8))
        blank.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:12))
        app.buttons["journal-back"].tap()
        app.terminate()
        let reopened=self.app(run:run)
        openLibrary(reopened,section:"Journals")
        XCTAssertTrue(reopened.staticTexts["No pages yet"].waitForExistence(timeout:8))
    }

    /// Owner reproduction: opening a dense notebook, idling on its cover
    /// rail, reversing the native pager, and editing the same photo page.
    @MainActor
    func testNotebookDenseReaderSurvivesOpenPauseAndReverseTurns() throws {
        let app=XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"]=UUID().uuidString
        app.launchEnvironment["MOMENTS_UI_PERFORMANCE_FIXTURE"]="1"
        app.launch()
        enterOriginalHome(app)
        openLibrary(app,section:"Journals")
        let date=DateFormatter()
        date.locale=Locale(identifier:"en_US_POSIX")
        date.calendar=Calendar(identifier:.gregorian)
        date.dateFormat="yyyy-MM-dd"
        let today=date.string(from:Date())
        let cover=app.buttons["cover-"+today]
        let centered=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            cover.exists && cover.isHittable && abs(cover.frame.midX-app.frame.midX)<=3
        },object:cover)
        XCTAssertEqual(XCTWaiter.wait(for:[centered],timeout:10),.completed)
        // Regression for the delayed crash after the initial render.
        let exit=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            app.state != .runningForeground
        },object:app)
        exit.isInverted=true
        wait(for:[exit],timeout:2.5)
        let yesterday=date.string(from:try XCTUnwrap(date.calendar.date(byAdding:.day,value:-1,to:Date())))
        let next=app.buttons["cover-"+yesterday]
        for _ in 0..<3 {
            turnNotebookPage(app,from:cover,to:next,forward:true)
            XCTAssertEqual(app.state,.runningForeground)
            turnNotebookPage(app,from:next,to:cover,forward:false)
        }
        cover.tap()
        enterNotebookEditor(app)
        let original=r4MediaIDs(app,label:"Placed photo")
        XCTAssertFalse(original.isEmpty)
        app.buttons["journal-done"].tap()
        waitCenteredPage(app,cover)
        cover.tap()
        enterNotebookEditor(app)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),original)
        app.buttons["journal-back"].tap()
        waitCenteredPage(app,cover)
        XCTAssertEqual(app.state,.runningForeground)
    }

    @MainActor
    func testV4CreateTurnEditAndReopenSamePage() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup()
        let run=UUID().uuidString
        let app=app(run:run,backup:fixture.data,language:"en")
        func centered(_ host:XCUIApplication,_ cover:XCUIElement,_ position:String) {
            let counter=host.buttons["notebook-page-jump"]
            let ready=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
                counter.exists && counter.label == position && cover.exists && cover.isHittable &&
                    abs(cover.frame.midX-host.frame.midX) <= 3
            },object:cover)
            XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:10),.completed,position)
        }
        // A newly saved blank page precedes the existing dated photo page.
        let plus=app.buttons["write-today"]
        XCTAssertTrue(plus.waitForExistence(timeout:8));plus.tap()
        let blank=app.buttons["creation-blank"]
        XCTAssertTrue(blank.waitForExistence(timeout:8));blank.tap()
        let done=app.buttons["journal-done"]
        XCTAssertTrue(done.waitForExistence(timeout:12));done.tap()
        let first=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","cover-book:")).firstMatch
        centered(app,first,"1 / 2")
        let firstID=first.identifier
        let secondID="cover-"+fixture.day
        first.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(r4MediaIDs(app,label:"Placed photo").isEmpty)
        done.tap()
        centered(app,first,"1 / 2")
        let second=app.buttons[secondID]
        turnNotebookPage(app,from:first,to:second,forward:true)
        centered(app,second,"2 / 2")
        second.tap()
        enterNotebookEditor(app)
        let placed=app.descendants(matching:.any).matching(
            NSPredicate(format:"label == %@ AND identifier BEGINSWITH %@","Placed photo","paper-object-"))
        XCTAssertTrue(placed.firstMatch.waitForExistence(timeout:5))
        let before=r4MediaIDs(app,label:"Placed photo")
        XCTAssertEqual(before.count,1)
        placed.firstMatch.tap()
        tapScrollableEditorDockButton(app,identifier:"editor-photo-more")
        let duplicate=app.buttons["photo-duplicate"]
        XCTAssertTrue(duplicate.waitForExistence(timeout:5));duplicate.tap()
        XCTAssertTrue(placed.element(boundBy:1).waitForExistence(timeout:5))
        let after=r4MediaIDs(app,label:"Placed photo")
        XCTAssertEqual(after.count,2)
        XCTAssertTrue(before.isSubset(of:after))
        done.tap()
        assertNotebookPager(app)
        centered(app,app.buttons[secondID],"2 / 2")

        app.terminate()
        let reopened=self.app(run:run,language:"en")
        openLibrary(reopened,section:"Journals")
        centered(reopened,reopened.buttons[secondID],"2 / 2")
        reopened.buttons[secondID].tap()
        enterNotebookEditor(reopened)
        for id in after {
            XCTAssertTrue(reopened.descendants(matching:.any)[id].firstMatch.waitForExistence(timeout:5))
        }
        XCTAssertEqual(r4MediaIDs(reopened,label:"Placed photo"),after)
        reopened.buttons["journal-done"].tap()
        let saved=reopened.buttons[secondID]
        centered(reopened,saved,"2 / 2")
        turnNotebookPage(reopened,from:saved,to:reopened.buttons[firstID],forward:false)
        // No Back tap or idle sleep to save the new bookmark on our behalf.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(reopened.wait(for:.runningBackground,timeout:5) || reopened.state == .runningBackgroundSuspended)
        reopened.terminate()
        let restored=self.app(run:run,language:"en")
        openLibrary(restored,section:"Journals")
        let original=restored.buttons[firstID]
        centered(restored,original,"1 / 2")
        original.tap()
        enterNotebookEditor(restored)
        XCTAssertTrue(r4MediaIDs(restored,label:"Placed photo").isEmpty)
    }

    @MainActor
    func testReaderPageTurnsReturnToExactPageAndCancelShortDrag() throws {
        let fixture=try mixedJournalBackup()
        var backup=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(backup["notebook"] as? [String:Any])
        var pages=try XCTUnwrap(notebook["pages"] as? [String:Any])
        var other=try XCTUnwrap(pages[fixture.day] as? [String:Any])
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.calendar=Calendar(identifier:.gregorian)
        formatter.dateFormat="yyyy-MM-dd"
        let previous=formatter.string(from:Calendar.current.date(byAdding:.day,value:-1,to:.now)!)
        var objects=try XCTUnwrap(other["items"] as? [[String:Any]])
        objects=objects.filter{$0["kind"] as? String != "photo"}
        for i in objects.indices {objects[i]["id"]=UUID().uuidString}
        other["items"]=objects;other.removeValue(forKey:"representative")
        pages[previous]=other
        notebook["pages"]=pages;backup["notebook"]=notebook
        let app=app(run:UUID().uuidString,backup:try JSONSerialization.data(withJSONObject:backup))
        openLibrary(app,section:"Journals")
        let first=app.buttons["cover-"+fixture.day],second=app.buttons["cover-"+previous]
        waitCenteredPage(app,first)
        let point=first.coordinate(withNormalizedOffset:CGVector(dx:0.72,dy:0.45))
        point.press(forDuration:0.05,thenDragTo:point.withOffset(CGVector(dx:-15,dy:0)))
        waitCenteredPage(app,first)
        first.tap()
        enterNotebookEditor(app)
        let before=r4MediaIDs(app,label:"Placed photo")
        XCTAssertEqual(before.count,1)
        app.buttons["journal-done"].tap()
        waitCenteredPage(app,first)
        turnNotebookPage(app,from:first,to:second,forward:true)
        second.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(r4MediaIDs(app,label:"Placed photo").isEmpty)
        app.buttons["journal-done"].tap()
        waitCenteredPage(app,second)
        turnNotebookPage(app,from:second,to:first,forward:false)
        first.tap()
        enterNotebookEditor(app)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),before)
    }

    @MainActor
    func testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor() throws {
        continueAfterFailure = false
        let app = app(run: UUID().uuidString, backup: try photoBackup())
        openLibrary(app, section: "Journals")
        let cover = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        let id = cover.identifier
        let source = cover.frame
        for index in 0..<20 {
            app.buttons[id].tap()
            enterNotebookEditor(app)
            let done = app.buttons["journal-done"]
            XCTAssertTrue(done.exists || done.waitForExistence(timeout: 5))
            XCTAssertFalse(app.alerts["Adapt legacy paper?"].exists, "Opening a legacy page must not interrupt editing")
            XCTAssertEqual(app.descendants(matching: .any)["journal-text"].firstMatch.value as? String, "A photo memory")
            XCTAssertTrue(app.buttons["journal-back"].isHittable)
            app.buttons["journal-back"].tap()
            assertNotebookPager(app)
            let returned = app.buttons[id]
            XCTAssertTrue(returned.exists || returned.waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).count, 1)
            XCTAssertEqual(app.buttons[id].frame.minX, source.minX, accuracy: 3, "cycle \(index)")
            XCTAssertEqual(app.buttons[id].frame.minY, source.minY, accuracy: 3, "cycle \(index)")
        }
        captureScreenshot(app, name: "Cover-after-20-returns")
    }

    @MainActor
    func testSearchResultReturnsToSameSearch() throws {
        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["Search journals"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("coffee")
        let result = app.buttons["search-journal-\(fixture.day)"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        XCTAssertTrue(app.buttons["journal-back"].waitForExistence(timeout: 5))
        app.buttons["journal-back"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "coffee")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["tab-Journal"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testNotebookShelfShortDragCancelsAndFullReturnKeepsAnchor() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        openLibrary(app,section:"Journals")
        let back=app.buttons["Back to journal"]
        let viewport=app.descendants(matching:.any)["book-pages-viewport"].firstMatch
        let cover=app.buttons["cover-"+fixture.day]
        XCTAssertTrue(cover.waitForExistence(timeout:8))
        XCTAssertTrue(viewport.waitForExistence(timeout:8))
        let center=viewport.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.65))
        center.press(forDuration:0.1,thenDragTo:center.withOffset(CGVector(dx:0,dy:-32)))
        XCTAssertTrue(back.waitForExistence(timeout:8),"Short upward drag must cancel without closing the notebook")
        XCTAssertTrue(cover.waitForExistence(timeout:8))
        let begin=viewport.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.8))
        let end=viewport.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.15))
        begin.press(forDuration:0.08,thenDragTo:end)
        let diary=app.buttons["notebook-diary"]
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in diary.exists && diary.isHittable && !back.exists},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:8),.completed)
        diary.tap()
        XCTAssertTrue(cover.waitForExistence(timeout:8),"Reopening must retain the same paper identity")
        XCTAssertFalse(app.buttons["journal-done"].exists)
    }

    @MainActor
    func testCalendarBannerReturnRestoresBrowsePosition() throws {
        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        let banner = app.buttons["notebook-diary"]
        let browse = app.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout: 5))
        func fullyVisible() -> Bool {
            guard banner.exists, banner.isHittable else { return false }
            return browse.frame.insetBy(dx: -1, dy: -1).contains(banner.frame)
                && banner.frame.maxY <= app.buttons["write-today"].frame.minY
        }
        for _ in 0..<6 where !fullyVisible() {
            let start = browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(banner.waitForExistence(timeout:5))
        XCTAssertTrue(fullyVisible(), "Diary must be fully visible before testing a tap")
        guard fullyVisible() else { return }
        // The banner now opens the Diary browser, not a duplicate date route.
        let before = banner.frame.midY
        XCTAssertTrue(banner.isHittable)
        banner.tap()
        XCTAssertTrue(app.buttons["Back to journal"].waitForExistence(timeout: 5))
        app.buttons["Back to journal"].tap()
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        let restored = NSPredicate { _, _ in
            banner.isHittable && abs(banner.frame.midY - before) < 12
        }
        expectation(for: restored, evaluatedWith: banner)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks() {
        continueAfterFailure = false
        let app = app(run: UUID().uuidString)
        let header = app.buttons["Go to month"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        func drag(_ dx: CGFloat) {
            let date = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-")).allElementsBoundByIndex.first {
                $0.isHittable && $0.isEnabled && $0.frame.midX > app.frame.width * 0.30 && $0.frame.midX < app.frame.width * 0.70
            }
            guard let date else { XCTFail("No visible date"); return }
            // Freeze the real date center before synthesizing either endpoint.
            // The month grid may re-render its accessibility nodes mid-drag.
            let frame=date.frame,appFrame=app.frame
            let origin=app.coordinate(withNormalizedOffset:.zero)
            let start=origin.withOffset(CGVector(dx:frame.midX-appFrame.minX,dy:frame.midY-appFrame.minY))
            // Deliver sustained horizontal samples even on a loaded simulator.
            // Keep both physical distances and the short-drag rejection check.
            start.press(forDuration:0.06,thenDragTo:start.withOffset(CGVector(dx:dx,dy:0)),
                        withVelocity:XCUIGestureVelocity(rawValue:180),thenHoldForDuration:0.08)
            XCTAssertTrue(header.exists)
            XCTAssertFalse(app.buttons["journal-done"].exists)
        }
        for _ in 0..<3 {
            let before = header.value as? String
            XCTAssertNotNil(before)
            drag(100)
            let switched=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
                guard let value=header.value as? String else{return false}
                return value != before
            },object:nil)
            XCTAssertEqual(XCTWaiter.wait(for:[switched],timeout:5),.completed,"A 100pt rightward drag must switch the month")
            drag(-100)
            let restored=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in header.value as? String == before },object:nil)
            XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:5),.completed,"A 100pt reverse drag must restore the original month")
            drag(30)
            XCTAssertEqual(header.value as? String, before)
        }
        guard let date = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-")).allElementsBoundByIndex.first(where: { $0.isHittable && $0.isEnabled }) else {
            XCTFail("No tappable date"); return
        }
        date.tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation() throws {
        continueAfterFailure = false
        let app = app(run: UUID().uuidString, backup: try photoBackup())
        let month = app.buttons["Go to month"]
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        let initialMonth = month.value as? String
        // Use the same real date-origin gesture as the passing calendar
        // interaction test; do not start from an unverified app coordinate.
        let dates=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","day-"))
        XCTAssertTrue(dates.firstMatch.waitForExistence(timeout:5))
        guard let date=dates.allElementsBoundByIndex.first(where:{
            $0.isEnabled && $0.isHittable && $0.frame.midX>app.frame.width*0.30 && $0.frame.midX<app.frame.width*0.55
        }) else {XCTFail("No visible central date for physical month gesture");return}
        let start=date.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        // A full intentional swipe in this context test, not a threshold probe.
        // The dedicated date-gesture test independently checks 100pt and 30pt drags.
        let end=app.coordinate(withNormalizedOffset:CGVector(dx:0.90,dy:(date.frame.midY-app.frame.minY)/app.frame.height))
        start.press(forDuration:0.05,thenDragTo:end)
        let changed=NSPredicate {_,_ in (month.value as? String) != initialMonth}
        let outcome=XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:changed,object:month)],timeout:5)
        if outcome != .completed {captureScreenshot(app,name:"Calendar-month-context-failure");print(app.debugDescription)}
        XCTAssertEqual(outcome,.completed,"Physical horizontal date gesture must change month")
        XCTAssertFalse(app.buttons["journal-done"].exists)
        XCTAssertFalse(app.buttons["Previous month"].exists)
        XCTAssertFalse(app.buttons["Next month"].exists)
        let before = month.frame
        let selectedMonth = month.value as? String
        let day = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        let id = day.identifier
        for _ in 0..<3 {
            openLibrary(app, section: "Journals")
            let cover = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
            XCTAssertTrue(cover.waitForExistence(timeout: 5))
            cover.tap()
            XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 5))
            app.buttons["Back"].tap()
            XCTAssertTrue(app.buttons["Back to journal"].waitForExistence(timeout: 5))
            app.buttons["Back to journal"].tap()
            // The previous scroll anchor is the Diary row, not necessarily
            // the calendar header. Reveal the calendar, then verify its month.
            let browse = app.scrollViews["calendar-browse-scroll"].firstMatch
            XCTAssertTrue(browse.waitForExistence(timeout: 5))
            // Use a native vertical swipe on the actual scroll viewport,
            // not the near-screen-edge back-gesture region.
            for _ in 0..<6 where !(app.buttons[id].exists && app.buttons[id].isHittable) {
                browse.swipeDown()
            }
            XCTAssertEqual(month.value as? String, selectedMonth)
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Exact date must survive calendar remount: \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Original day must remain reachable")
            XCTAssertEqual(month.frame.height, before.height, accuracy: 1)
        }
    }

    @MainActor
    func testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart() {
        let run = UUID().uuidString
        let first = app(run: run)
        XCTAssertTrue(first.buttons["write-today"].waitForExistence(timeout: 5))
        tapWriteToday(first)
        let field = first.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("A quiet afternoon")
        let delivered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "A quiet afternoon"), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [delivered], timeout: 8), .completed)
        XCTAssertEqual(field.value as? String, "A quiet afternoon", "The inline field must retain every typed character")
        first.buttons["journal-done"].tap()
        XCTAssertTrue(first.staticTexts["A quiet afternoon"].firstMatch.waitForExistence(timeout:5))
        first.terminate()

        let reopened = app(run: run)
        let calendarEntry = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ENDSWITH %@",
            "day-", ", journal")).firstMatch
        XCTAssertTrue(calendarEntry.waitForExistence(timeout: 5))
        calendarEntry.tap()
        openSelectedDailyJournal(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertEqual(reopened.descendants(matching: .any)["journal-text"].firstMatch.value as? String, "A quiet afternoon")
        reopened.buttons["Back"].tap()

        openLibrary(reopened, section: "Journals")
        let cover = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        cover.tap()
        enterNotebookEditor(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertEqual(reopened.descendants(matching: .any)["journal-text"].firstMatch.value as? String, "A quiet afternoon")
        reopened.buttons["Back"].tap()
        assertNotebookPager(reopened)
        reopened.buttons["Back to journal"].tap()
        reopened.buttons["Search journals"].tap()
        let search = reopened.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("quiet")
        let result = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-journal-")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertEqual(reopened.descendants(matching: .any)["journal-text"].firstMatch.value as? String, "A quiet afternoon")
    }

    @MainActor
    func testUnfinishedWritingAppearsInJournalsAfterRestart() {
        let run = UUID().uuidString
        let first = app(run: run)
        XCTAssertTrue(first.buttons["write-today"].waitForExistence(timeout: 5))
        tapWriteToday(first)
        let field = first.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Unfinished memory")
        // Wait for actual text delivery, not Done or a forced save. The app
        // persists synchronously in the input binding; terminate while editing.
        let complete = NSPredicate(format: "value == %@", "Unfinished memory")
        let typed = XCTNSPredicateExpectation(predicate: complete, object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 8), .completed)
        first.terminate()

        let reopened = app(run: run)
        XCTAssertTrue(reopened.buttons["tab-Stickers"].waitForExistence(timeout: 5))
        openLibrary(reopened, section: "Journals")
        let cover = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        cover.tap()
        enterNotebookEditor(reopened)
        let restored = reopened.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 5))
        XCTAssertEqual(restored.value as? String, "Unfinished memory")
    }

    @MainActor
    func testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone() {
        let app = app(run: UUID().uuidString)
        XCTAssertTrue(app.buttons["tab-Journal"].waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Calendar-empty")
        openLibrary(app, section: "Stickers")
        XCTAssertTrue(app.staticTexts["No stickers yet"].exists)
        captureScreenshot(app, name: "Collection-empty")
        tapWriteToday(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        let field = app.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Blank paper must still expose the editable first note")
        XCTAssertTrue((field.placeholderValue ?? "").isEmpty, "Blank paper must not render a writing prompt")
        XCTAssertFalse(app.staticTexts["Write here"].exists)
        captureScreenshot(app, name: "Editor-empty")
        app.buttons["journal-done"].tap()
        // Repeat the real empty editor route without introducing any media,
        // without relaunching. A crash must not be masked by a relaunch.
        for cycle in 0..<3 {
            tapWriteToday(app)
            XCTAssertEqual(app.state, .runningForeground, "blank editor cycle \(cycle)")
            XCTAssertTrue(app.descendants(matching: .any)["journal-text"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["editor-layout-menu"].exists)
            app.buttons["journal-done"].tap()
            XCTAssertEqual(app.state, .runningForeground)
        }
        openLibrary(app, section: "Journals")
        XCTAssertTrue(app.staticTexts["No pages yet"].exists)
    }

    @MainActor
    func testSettingsShowsInstalledAndVerifiedHistoricalBuildNotes() {
        let app=app(run:UUID().uuidString,language:"en")
        XCTAssertTrue(app.buttons["journal-settings"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["journal-settings"].isHittable)
        app.buttons["journal-settings"].tap()
        let notes=app.buttons["settings-release-notes"]
        XCTAssertTrue(notes.waitForExistence(timeout:5))
        notes.tap()
        XCTAssertTrue(app.staticTexts["installed-build"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["1.0.0 (38.1)"].exists)
        XCTAssertTrue(app.staticTexts["手帐正文动态播放"].exists)
    }

    @MainActor
    func testThemePersistsAndCancelPhotoSourceKeepsEditorOpen() {
        let run = UUID().uuidString
        let first = app(run: run)
        XCTAssertTrue(first.buttons["journal-settings"].waitForExistence(timeout:5))
        XCTAssertTrue(first.buttons["journal-settings"].isHittable)
        first.buttons["journal-settings"].tap()
        // The theme picker moved into the gallery. Verify the committed
        // theme, not just the transient selected preview.
        let gallery=first.buttons["settings-themes"]
        XCTAssertTrue(gallery.waitForExistence(timeout:5));gallery.tap()
        let forest=first.buttons["theme-card-builtin.forest"]
        for _ in 0..<4 where !forest.isHittable {first.swipeUp()}
        XCTAssertTrue(forest.isHittable);forest.tap()
        XCTAssertTrue(forest.isSelected)
        let apply=first.buttons["theme-use"]
        XCTAssertTrue(apply.isEnabled);apply.tap()
        let committed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == false"),object:apply)
        XCTAssertEqual(XCTWaiter.wait(for:[committed],timeout:5),.completed)
        XCTAssertTrue(forest.isSelected)
        first.terminate()

        let reopened = app(run: run)
        XCTAssertTrue(reopened.buttons["journal-settings"].waitForExistence(timeout:5))
        XCTAssertTrue(reopened.buttons["journal-settings"].isHittable)
        reopened.buttons["journal-settings"].tap()
        let restoredGallery=reopened.buttons["settings-themes"]
        XCTAssertTrue(restoredGallery.waitForExistence(timeout:5));restoredGallery.tap()
        let restoredForest=reopened.buttons["theme-card-builtin.forest"]
        XCTAssertTrue(restoredForest.waitForExistence(timeout:5))
        XCTAssertTrue(restoredForest.isSelected)
        XCTAssertTrue(reopened.buttons["theme-use"].exists)
        XCTAssertFalse(reopened.buttons["theme-use"].isEnabled)
        captureScreenshot(reopened, name: "Settings-forest")
        reopened.navigationBars.buttons.element(boundBy:0).tap()
        let done=reopened.navigationBars["Settings"].buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout:5));done.tap()
        tapWriteToday(reopened)
        let content=reopened.buttons["editor-content-drawer"]
        XCTAssertTrue(content.isHittable);content.tap()
        let photo = reopened.buttons["tray-add-photo"]
        let camera = reopened.buttons["tray-take-photo"]
        let stickers = reopened.buttons["tray-stickers-tab"]
        for item in [photo, camera, stickers] {
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            XCTAssertTrue(item.isHittable)
        }
        reopened.buttons["Cancel"].tap()
        XCTAssertTrue(reopened.buttons["journal-done"].isHittable)
    }

    // Real paper gesture, not a precision-inspector command or a direct store edit.
    @MainActor
    func testPhotoEraserSharesGestureAndUndoWithoutMovingPlacement() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        let photo=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout:5))
        photo.tap()
        let eraser=app.buttons["editor-tool-Photo eraser"].firstMatch
        XCTAssertTrue(eraser.waitForExistence(timeout:5))
        XCTAssertTrue(eraser.isHittable)
        eraser.tap()
        let canvas=app.descendants(matching:.any)["photo-eraser-canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        let before=photo.frame
        let center=photo.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        center.press(forDuration:0.05,thenDragTo:center.withOffset(CGVector(dx:12,dy:4)))
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        XCTAssertEqual(photo.frame.midX,before.midX,accuracy:3)
        XCTAssertEqual(photo.frame.midY,before.midY,accuracy:3)
        let cancel=app.buttons["editor-eraser-cancel"]
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(canvas.waitForExistence(timeout:5),"Undo must retain the active artwork eraser")
        XCTAssertTrue(cancel.isHittable)
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        app.buttons["Redo edit"].tap()
        XCTAssertTrue(canvas.waitForExistence(timeout:5),"Redo must retain the same eraser session")
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertFalse(canvas.exists)
        XCTAssertFalse(app.buttons["Undo edit"].isEnabled)
    }

    @MainActor
    func testDecorationEraserUsesSameControlsAndReturnsToOriginalSelection() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        tapEditorTool(app,"Decor")
        selectDecorationCategory(app,"ins")
        let search=app.textFields["decor-search"]
        XCTAssertTrue(search.waitForExistence(timeout:5));search.tap();search.typeText("headphones")
        app.buttons["decor-search-done"].tap()
        let asset=app.buttons["vector-add-ds2-ins-headphones"]
        XCTAssertTrue(asset.waitForExistence(timeout:5));asset.tap()
        let eraser=app.buttons["editor-tool-Decoration eraser"].firstMatch
        XCTAssertTrue(eraser.waitForExistence(timeout:5));eraser.tap()
        let canvas=app.descendants(matching:.any)["decoration-eraser-canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        XCTAssertTrue(app.sliders["Brush size"].exists)
        XCTAssertTrue(app.sliders["Brush hardness"].exists)
        app.buttons["Done Eraser"].tap()
        XCTAssertFalse(canvas.exists)
        XCTAssertTrue(eraser.exists)
    }

    @MainActor
    func testStickerEraserDoesNotMoveOrRemovePlacement() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:10))
        let stickers=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker"))
        XCTAssertTrue(stickers.firstMatch.waitForExistence(timeout:5))
        let objectID=stickers.firstMatch.identifier
        XCTAssertTrue(objectID.hasPrefix("paper-object-"))
        let object=app.descendants(matching:.any)[objectID].firstMatch
        object.tap()
        let eraser=app.buttons["editor-tool-Sticker eraser"]
        XCTAssertTrue(eraser.waitForExistence(timeout:5))
        // Opening the eraser refits the viewport. Compare the same object
        // before and after a stroke in brush mode, then in normal mode on cancel.
        let entry=object.frame
        eraser.tap()
        let canvas=app.descendants(matching:.any)["sticker-eraser-canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        XCTAssertTrue(app.sliders["Brush size"].exists)
        XCTAssertTrue(app.sliders["Brush hardness"].exists)
        let before=object.frame
        let point=object.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        point.press(forDuration:0.05,thenDragTo:point.withOffset(CGVector(dx:12,dy:4)))
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        XCTAssertEqual(object.frame.midX,before.midX,accuracy:3)
        XCTAssertEqual(object.frame.midY,before.midY,accuracy:3)
        XCTAssertEqual(stickers.count,2)
        app.buttons["Undo edit"].tap()
        XCTAssertEqual(stickers.count,2)
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled,"A completed stroke is one reversible action")
        app.buttons["Redo edit"].tap()
        let cancel=app.buttons["editor-eraser-cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout:5))
        cancel.tap()
        XCTAssertFalse(canvas.exists)
        XCTAssertEqual(stickers.count,2)
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            guard object.exists,eraser.isHittable else{return false}
            let frame=object.frame
            return abs(frame.midX-entry.midX)<=3 && abs(frame.midY-entry.midY)<=3
        },object:object)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:5),.completed)
        XCTAssertEqual(object.frame.midX,entry.midX,accuracy:3)
        XCTAssertEqual(object.frame.midY,entry.midY,accuracy:3)
        XCTAssertFalse(app.buttons["Undo edit"].isEnabled,"Cancelling the eraser restores its entry checkpoint")
    }

    @MainActor
    func testSelectedPaperStickerDragUndoRedoAndColdRestart() throws {
        let fixture=try mixedJournalBackup()
        let run=UUID().uuidString
        let app=app(run:run,backup:fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:10))
        let stickers=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker"))
        XCTAssertTrue(stickers.firstMatch.waitForExistence(timeout:5))
        XCTAssertEqual(stickers.count,2)
        let ordered=stickers.allElementsBoundByIndex.sorted { $0.frame.midX < $1.frame.midX }
        let id=ordered[0].identifier,peerID=ordered[1].identifier
        XCTAssertNotEqual(id,peerID)
        let object=app.descendants(matching:.any)[id].firstMatch
        let peer=app.descendants(matching:.any)[peerID].firstMatch
        func relativeX(_ a:XCUIElement,_ b:XCUIElement)->CGFloat { a.frame.midX-b.frame.midX }
        func waitForX(_ expected:CGFloat,tolerance:CGFloat=10) {
            let predicate=NSPredicate { _,_ in
                object.exists && peer.exists && abs(relativeX(object,peer)-expected)<tolerance
            }
            let result=XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:predicate,object:app)],timeout:7)
            XCTAssertEqual(result,.completed,"Expected relative X \(expected), actual \(relativeX(object,peer)); undo enabled: \(app.buttons["Undo edit"].isEnabled)")
        }
        object.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Undo edit"].isEnabled,"Selection must not write")
        let initial=relativeX(object,peer)
        for step in 1...2 {
            let start=object.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
            start.press(forDuration:0.05,thenDragTo:start.withOffset(CGVector(dx:32,dy:0)))
            XCTAssertEqual(app.state,.runningForeground,"Dragging a selected sticker must not terminate the process")
            XCTAssertTrue(app.buttons["journal-done"].exists)
            XCTAssertTrue(app.buttons["Undo edit"].isEnabled,"A body drag must commit one actual edit")
            waitForX(initial+CGFloat(step)*32)
        }
        let moved=relativeX(object,peer)
        app.buttons["Undo edit"].tap()
        waitForX(initial+32)
        app.buttons["Undo edit"].tap()
        waitForX(initial)
        XCTAssertFalse(app.buttons["Undo edit"].isEnabled,"Exactly one history command per completed drag")
        app.buttons["Redo edit"].tap()
        waitForX(initial+32)
        app.buttons["Redo edit"].tap()
        waitForX(moved)
        // A completed drag must persist without requiring Done.
        app.terminate()
        let restored=self.app(run:run)
        restored.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(restored)
        XCTAssertTrue(restored.buttons["journal-done"].waitForExistence(timeout:10))
        let restoredObject=restored.descendants(matching:.any)[id].firstMatch
        let restoredPeer=restored.descendants(matching:.any)[peerID].firstMatch
        XCTAssertTrue(restoredObject.waitForExistence(timeout:5))
        XCTAssertTrue(restoredPeer.waitForExistence(timeout:5))
        XCTAssertEqual(relativeX(restoredObject,restoredPeer),moved,accuracy:10)
        XCTAssertEqual(restored.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,2)
    }

    @MainActor
    func testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup())
        continueAfterFailure = false
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sticker from ")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        sticker.tap()
        app.buttons["sticker-actions"].tap()
        app.buttons["Place in a journal"].tap()
        app.buttons["Today"].tap()
        let center=app.buttons["place-sticker-center"]
        XCTAssertTrue(center.waitForExistence(timeout:5));XCTAssertTrue(center.isHittable)
        center.tap()

        let placed = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Placed sticker")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout: 10),"Center placement must commit, not merely dismiss the held UI. "+app.debugDescription)
        XCTAssertFalse(app.descendants(matching:.any)["pending-placement"].firstMatch.exists)
        XCTAssertTrue(placed.isHittable,app.debugDescription)
        captureScreenshot(app,name:"Collection-placement-visible-after-commit")
        let outline=app.buttons["Outline"]
        XCTAssertTrue(outline.waitForExistence(timeout:5),"Center placement auto-selects the new sticker")
        placed.tap()
        let deselected=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:outline)
        XCTAssertEqual(XCTWaiter.wait(for:[deselected],timeout:5),.completed,"Tapping the already-selected sticker deselects it")
        placed.tap()
        XCTAssertTrue(outline.waitForExistence(timeout:5),"Tapping again restores the single-sticker dock")
        tapEditorTool(app, "Rotate sticker")
        tapEditorTool(app, "Outline")
        let originalEdge = app.buttons["editor-sample-Original"]
        XCTAssertTrue(originalEdge.waitForExistence(timeout: 5))
        originalEdge.tap()
        XCTAssertTrue(originalEdge.isSelected)
        app.buttons["Close Outline"].tap()
        app.buttons["journal-done"].tap()
        app.buttons["Back"].tap()

        sticker.tap()
        app.buttons["sticker-actions"].tap()
        app.buttons["Remove from collection"].tap()
        let confirm = app.buttons["Remove sticker"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["No stickers yet"].waitForExistence(timeout: 5))

        openLibrary(app, section: "Journals")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertTrue(placed.exists)
        placed.tap()
        tapEditorTool(app, "Remove placement")
        XCTAssertFalse(placed.exists)
    }

    @MainActor
    func testSourcePreviewHasUnifiedDockAndReturnsToSameJournal() throws {
        let fixture = try mixedJournalBackup(twoPhotos: true)
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        let source = app.buttons["Reopen original photo"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()
        XCTAssertTrue(app.buttons["photo-keep"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["photo-choose-subject"].exists)
        XCTAssertTrue(app.buttons["photo-add-all"].exists)
        XCTAssertFalse(app.buttons["editor-content-drawer"].exists)
        captureScreenshot(app, name: "Source-photo-v21-dock")
        app.buttons["photo-back"].tap()
        XCTAssertTrue(app.buttons["editor-content-drawer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Placed photo")).count, 2)
    }

    @MainActor
    func testSavedPhotoSourcesSwitchWithoutAddingAnotherPlacement() throws {
        let fixture = try mixedJournalBackup(twoPhotos: true)
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        app.buttons["Reopen original photo"].tap()
        let sources = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "photo-source-"))
        XCTAssertTrue(sources.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(sources.count, 2)
        let other = sources.allElementsBoundByIndex.first { !$0.isSelected }
        XCTAssertNotNil(other)
        other?.tap()
        XCTAssertTrue(other?.isSelected == true)
        app.buttons["photo-back"].tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Placed photo")).count, 2)
    }

    @MainActor
    func testChinesePreviewUsesStableNavigationAndDirectSearch() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup(includeSource: true), language: "zh-Hans")
        let journal=app.buttons["tab-Journal"]
        XCTAssertTrue(journal.waitForExistence(timeout:5))
        XCTAssertEqual(journal.label,"手帐")
        XCTAssertTrue(journal.isSelected)
        XCTAssertTrue(app.staticTexts["Moments"].exists)
        let journalSearch = app.buttons["journal-search-direct"]
        XCTAssertTrue(journalSearch.exists)
        XCTAssertEqual(journalSearch.label, "搜索手帐")
        app.buttons["tab-Stickers"].tap()
        XCTAssertTrue(app.staticTexts["贴纸"].waitForExistence(timeout: 5))
        let stickerSearch = app.buttons["library-search-direct"]
        XCTAssertEqual(stickerSearch.label, "搜索贴纸")
        stickerSearch.tap()
        XCTAssertTrue(app.textFields["library-search"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["library-search"].placeholderValue, "搜索名称或日期")
    }

    @MainActor
    func testEditorDoneButtonRemainsHorizontalWithPopulatedToolbar() throws {
        for language in ["zh-Hans","en"] {
            let fixture=try mixedJournalBackup(twoPhotos:true)
            let app=app(run:UUID().uuidString,backup:fixture.data,language:language)
            let day=app.buttons["day-"+fixture.day]
            XCTAssertTrue(day.waitForExistence(timeout:5));day.tap()
            openSelectedDailyJournal(app)
            let done=app.buttons["journal-done"]
            XCTAssertTrue(done.waitForExistence(timeout:8))
            XCTAssertEqual(done.label,language=="zh-Hans" ? "完成":"Done")
            XCTAssertTrue(done.isHittable)
            XCTAssertGreaterThanOrEqual(done.frame.width,67)
            XCTAssertGreaterThanOrEqual(done.frame.height,43)
            XCTAssertGreaterThan(done.frame.width,done.frame.height*1.25,"Done must not collapse into a circular/wrapped label")
            XCTAssertTrue(app.frame.contains(done.frame),"Done must remain within the visible window")
            let originalFrame=done.frame
            let menu=app.buttons["studio-page-menu"]
            XCTAssertTrue(menu.isHittable)
            let multi=app.buttons["paper-multi-open"]
            if !multi.isHittable {menu.tap()}
            XCTAssertTrue(multi.waitForExistence(timeout:5));multi.tap()
            let cancel=app.buttons["paper-multi-cancel"]
            XCTAssertTrue(cancel.waitForExistence(timeout:5));cancel.tap()
            XCTAssertTrue(done.waitForExistence(timeout:5))
            XCTAssertEqual(done.frame.maxX,originalFrame.maxX,accuracy:1)
            XCTAssertEqual(done.frame.width,originalFrame.width,accuracy:1)
            captureScreenshot(app,name:"Editor-Done-"+language)
            done.tap()
            XCTAssertTrue(app.buttons["journal-share-direct"].waitForExistence(timeout:5))
            app.terminate()
        }
    }

    @MainActor
    func testAutoLayoutPreviewCancelApplyAndUndo() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        r4FitLegacyPaperIfNeeded(app)
        let ids=r4MediaIDs(app),photos=r4MediaIDs(app,label:"Placed photo")
        let undo=app.buttons["Undo edit"],hadUndo=undo.isEnabled
        r4OpenLayout(app)
        XCTAssertTrue(app.buttons["Select page media"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        app.buttons["Close Layout"].tap()
        XCTAssertEqual(undo.isEnabled,hadUndo,"Opening and closing without choosing must not write")
        XCTAssertEqual(r4MediaIDs(app),ids)
        r4OpenLayout(app);openDirectLayoutCandidates(app)
        let candidate=directLayoutCandidates(app).firstMatch
        XCTAssertTrue(candidate.exists);candidate.tap()
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        XCTAssertTrue(undo.isEnabled)
        XCTAssertEqual(r4MediaIDs(app),ids)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        let close=app.buttons["Close Layout"]
        if close.exists {close.tap()}
        undo.tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        XCTAssertEqual(r4MediaIDs(app),ids)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
    }

    @MainActor
    func testAppliedMultiLayoutRestoresIndividualPhotoAndStickerEditing() throws {
        let fixture=try mixedJournalBackup(twoPhotos:true)
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        r4FitLegacyPaperIfNeeded(app)
        let photos=r4MediaIDs(app,label:"Placed photo")
        let stickers=r4MediaIDs(app)
        XCTAssertEqual(photos.count,2);XCTAssertEqual(stickers.count,2)
        app.buttons["paper-multi-open"].tap()
        let select=app.buttons["paper-multi-all"]
        XCTAssertTrue(select.waitForExistence(timeout:5));select.tap()
        app.buttons["paper-multi-arrange"].tap()
        let action=app.buttons["Layout selected"]
        XCTAssertTrue(action.waitForExistence(timeout:5));action.tap()
        let candidate=directLayoutCandidates(app).firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout:8));candidate.tap()
        XCTAssertFalse(app.buttons["paper-multi-all"].exists)
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        let close=app.buttons["Close Layout"]
        if close.exists {close.tap()}
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)
        let photo=app.descendants(matching:.any)[try XCTUnwrap(photos.sorted().first)].firstMatch
        XCTAssertTrue(photo.isHittable);photo.tap()
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:5))
        photo.tap()
        let deselected=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.buttons["Crop photo"])
        XCTAssertEqual(XCTWaiter.wait(for:[deselected],timeout:2),.completed,
                       "A second physical tap on the same selected photo must deselect on a full paper")
        photo.tap()
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:5))
        let sticker=app.descendants(matching:.any)[try XCTUnwrap(stickers.sorted().first)].firstMatch
        XCTAssertTrue(sticker.isHittable);sticker.tap()
        XCTAssertTrue(app.buttons["editor-sticker-art"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Crop photo"].exists)
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
    }

    @MainActor
    func testStudioWorkspaceDockStaysBelowActiveDrawerAndArrangeExplainsGesture() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        r4FitLegacyPaperIfNeeded(app)
        app.buttons["editor-template-menu"].tap()
        let life=app.buttons["Life"]
        XCTAssertTrue(life.waitForExistence(timeout:5));life.tap()
        let winter=app.buttons["quiet days"]
        XCTAssertTrue(winter.waitForExistence(timeout:5));winter.tap()
        let apply=app.buttons["studio-apply-preview"]
        XCTAssertTrue(apply.waitForExistence(timeout:5));apply.tap()
        let presets=app.buttons["editor-template-menu"]
        XCTAssertTrue(presets.waitForExistence(timeout:5));presets.tap()
        let tab=app.buttons["studio-workspace-group"]
        XCTAssertTrue(tab.waitForExistence(timeout:5));tab.tap()
        let hint=app.descendants(matching:.any)["studio-arrange-hint"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout:5))
        XCTAssertLessThan(hint.frame.maxY,tab.frame.minY)
        let initial=tab.frame
        let swap=app.buttons["studio-slot-edit"]
        XCTAssertTrue(swap.waitForExistence(timeout:5));swap.tap()
        XCTAssertTrue(hint.waitForExistence(timeout:5))
        XCTAssertLessThan(hint.frame.maxY,tab.frame.minY)
        XCTAssertEqual(tab.frame.midY,initial.midY,accuracy:3)
        app.buttons["studio-workspace-back"].tap()
        XCTAssertTrue(presets.waitForExistence(timeout:5))
    }

    @MainActor
    func testPhotoOnlyTemplateRetainsIncompatibleStickersOnShelf() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        r4FitLegacyPaperIfNeeded(app)
        let photos=r4MediaIDs(app,label:"Placed photo"),stickers=r4MediaIDs(app)
        XCTAssertEqual(photos.count,1);XCTAssertEqual(stickers.count,2)
        app.buttons["editor-template-menu"].tap()
        let life=app.buttons["Life"]
        XCTAssertTrue(life.waitForExistence(timeout:5));life.tap()
        let winter=app.buttons["quiet days"]
        XCTAssertTrue(winter.waitForExistence(timeout:5));winter.tap()
        XCTAssertTrue(app.buttons["studio-unplaced-preview"].waitForExistence(timeout:5))
        app.buttons["studio-apply-preview"].tap()
        let drawer=app.buttons["editor-content-drawer"]
        XCTAssertTrue(drawer.waitForExistence(timeout:8))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertTrue(r4MediaIDs(app).isEmpty)
        drawer.tap()
        for id in stickers {
            let restore="studio-restore-"+String(id.dropFirst("paper-object-".count))
            XCTAssertTrue(app.buttons[restore].waitForExistence(timeout:5),restore)
        }
    }

    @MainActor
    func testAppliedStudioTemplateFirstTapRestoresIndependentEditing() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        r4FitLegacyPaperIfNeeded(app)
        let photos=r4MediaIDs(app,label:"Placed photo"),stickers=r4MediaIDs(app)
        XCTAssertEqual(photos.count,1);XCTAssertEqual(stickers.count,2)
        let presets=app.buttons["editor-template-menu"]
        XCTAssertTrue(presets.waitForExistence(timeout:5));presets.tap()
        // The Life gallery is photo-only. Nine moments accepts both
        // media types, so all three original IDs must stay on the paper.
        let time=app.buttons["Time"]
        XCTAssertTrue(time.waitForExistence(timeout:5));time.tap()
        let mixed=app.buttons["Nine moments"]
        XCTAssertTrue(mixed.waitForExistence(timeout:5));mixed.tap()
        let apply=app.buttons["studio-apply-preview"]
        XCTAssertTrue(apply.waitForExistence(timeout:5));apply.tap()
        XCTAssertFalse(app.buttons["studio-choose-media"].exists,
                       "Applying a preset must return to the editable paper")
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)
        let photo=app.descendants(matching:.any)[try XCTUnwrap(photos.sorted().first)].firstMatch
        XCTAssertTrue(photo.isHittable);photo.tap()
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:5),"First tap must select only this photo")
        let replace=app.buttons["Replace photo"]
        XCTAssertTrue(replace.exists)
        let group=app.buttons["editor-template-group"]
        XCTAssertTrue(group.exists)
        XCTAssertLessThan(group.frame.midX,replace.frame.midX)
        group.tap()
        XCTAssertTrue(app.buttons["studio-group-position"].waitForExistence(timeout:5))
        let center=photo.frame
        app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.midX-app.frame.minX,dy:center.midY-app.frame.minY)).tap()
        XCTAssertTrue(replace.waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["studio-group-position"].exists)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)
        // The primary Replace action must open the same single-item
        // album picker as the original object-menu photo route.
        replace.tap()
        let directCancel=app.buttons["import-cancel"]
        XCTAssertTrue(directCancel.waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["import-camera"].exists)
        XCTAssertTrue(app.buttons["import-next"].exists)
        XCTAssertFalse(app.buttons["import-next"].isEnabled)
        XCTAssertFalse(app.buttons["layout-import-photos"].exists)
        directCancel.tap()
        XCTAssertTrue(replace.waitForExistence(timeout:8))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)

        // The existing object-menu route remains available.
        let more=app.buttons["paper-object-more-actions"]
        XCTAssertTrue(more.waitForExistence(timeout:5));more.tap()
        let library=app.buttons["Photo"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout:5));library.tap()
        let cancel=app.buttons["import-cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["import-camera"].exists)
        XCTAssertFalse(app.buttons["layout-import-photos"].exists)
        captureScreenshot(app,name:"V4-slot-replacement-picker")
        cancel.tap()
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:8))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)
        photo.tap()
        let deselected=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.buttons["Crop photo"])
        XCTAssertEqual(XCTWaiter.wait(for:[deselected],timeout:2),.completed,
                       "Tapping the same template photo again must deselect it")
        let sticker=app.descendants(matching:.any)[try XCTUnwrap(stickers.sorted().first)].firstMatch
        XCTAssertTrue(sticker.isHittable);sticker.tap()
        XCTAssertTrue(app.buttons["editor-sticker-art"].waitForExistence(timeout:5),"First tap must select only this sticker")
        XCTAssertFalse(app.buttons["Replace sticker"].exists)
        XCTAssertTrue(more.waitForExistence(timeout:5));more.tap()
        let extracted=app.buttons["Replace with extracted sticker"]
        XCTAssertTrue(extracted.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Stickers"].firstMatch.exists)
        try dismissPlacementActions(app,visibleAction:extracted)
        let closed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:extracted)
        XCTAssertEqual(XCTWaiter.wait(for:[closed],timeout:5),.completed)
        XCTAssertFalse(app.buttons["Crop photo"].exists)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)
    }

    @MainActor
    private func dismissPlacementActions(_ app:XCUIApplication,visibleAction:XCUIElement) throws {
        let cancel=app.buttons["Cancel"].firstMatch
        if cancel.exists,cancel.isHittable {cancel.tap();return}
        // The native confirmation dialog can adapt to an anchored popover
        // and hide its cancel action. Choose a point outside the MEASURED
        // dialog, not a fixed corner that can fall inside a taller menu.
        let screen=app.frame
        let popover=app.popovers.firstMatch
        let candidates=[visibleAction]+["Arrange","Duplicate","Lock","Delete"].map{app.buttons[$0].firstMatch}
        let rows=candidates.filter{$0.exists && $0.isHittable}.map(\.frame)
        var menu=try XCTUnwrap(rows.first,"Expected a visible placement action")
        for row in rows.dropFirst(){menu=menu.union(row)}
        if popover.exists,!popover.frame.isEmpty,popover.frame.width<screen.width-2 {
            menu=menu.union(popover.frame)
        }
        let protected=menu.insetBy(dx:-16,dy:-16)
        let sampleXs:[CGFloat]=[0.08,0.92]
        let sampleYs:[CGFloat]=[0.12,0.48,0.88]
        var best:CGPoint?
        var bestDistance:CGFloat = -1
        for y in sampleYs {
            for x in sampleXs {
                let px=screen.minX+x*screen.width
                let py=screen.minY+y*screen.height
                let candidate=CGPoint(x:px,y:py)
                guard !protected.contains(candidate) else{continue}
                let dx=px-menu.midX
                let dy=py-menu.midY
                let distance=dx*dx+dy*dy
                if distance>bestDistance {
                    bestDistance=distance
                    best=candidate
                }
            }
        }
        let point:CGPoint=try XCTUnwrap(best,"No safe outside-dimming point for placement dialog \(menu)")
        app.coordinate(withNormalizedOffset:.zero)
            .withOffset(CGVector(dx:point.x-screen.minX,dy:point.y-screen.minY)).tap()
    }

    @MainActor
    func testVectorKitTemplateNormalTrayPreviewAndApply() throws {

        let run = UUID().uuidString
        let app = app(run: run, backup: try stickerBackup())
        tapWriteToday(app)
        tapEditorTool(app, "Choose from stickers")
        r4ConfirmStickers(app, count: 1)
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 8))
        let ids = r4MediaIDs(app); XCTAssertEqual(ids.count, 1)
        let placed = app.buttons[try XCTUnwrap(ids.first)]
        XCTAssertTrue(placed.waitForExistence(timeout: 5))
        placed.tap()
        let outline = app.buttons["Outline"]
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format:"exists == false"), object: outline)
        XCTAssertEqual(XCTWaiter.wait(for:[cleared],timeout:5),.completed,"Tapping the selected sticker must restore paper-level tools")
        r4OpenPaper(app)
        let ocean = app.buttons["paper-background-Ocean"], forest = app.buttons["paper-background-Forest"]
        XCTAssertTrue(ocean.waitForExistence(timeout: 8)); ocean.tap()
        XCTAssertTrue(ocean.isSelected); XCTAssertFalse(forest.isSelected)
        XCTAssertEqual(r4MediaIDs(app), ids, "Paper asset must not replace placed stickers")
        XCTAssertFalse(app.buttons["page-style-apply"].exists)
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        r4OpenPaper(app)
        XCTAssertFalse(ocean.isSelected)
        forest.tap(); XCTAssertTrue(forest.isSelected)
        captureScreenshot(app, name: "VectorKit-reused-paper-artwork")
        app.buttons["journal-done"].tap()
        app.terminate()
        let reopened = self.app(run: run)
        tapWriteToday(reopened); r4OpenPaper(reopened)
        XCTAssertTrue(reopened.buttons["paper-background-Forest"].isSelected)
        XCTAssertEqual(r4MediaIDs(reopened), ids)
    }

    @MainActor
    func testVectorAtlasArtRecipeSurvivesSwitchAndUndo() throws {

        let app = app(run: UUID().uuidString, backup: try stickerBackup())
        tapWriteToday(app)
        tapEditorTool(app, "Choose from stickers")
        r4ConfirmStickers(app, count: 1)
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 8))
        let ids = r4MediaIDs(app); XCTAssertEqual(ids.count, 1)
        tapEditorTool(app, "Art")
        let apply = app.buttons["canvas-art-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 8))
        app.buttons["canvas-art-Retro Gouache"].tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: apply)], timeout: 25), .completed)
        XCTAssertEqual(app.staticTexts["canvas-art-count"].label, "1 / 1")
        apply.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        if app.buttons["Outline"].exists { tapEditorTool(app, "Deselect") }
        r4OpenPaper(app)
        let ocean = app.buttons["paper-background-Ocean"], forest = app.buttons["paper-background-Forest"]
        XCTAssertTrue(ocean.waitForExistence(timeout: 8)); ocean.tap(); forest.tap()
        XCTAssertTrue(forest.isSelected)
        XCTAssertEqual(r4MediaIDs(app), ids)
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        r4OpenPaper(app); XCTAssertTrue(ocean.isSelected)
        XCTAssertEqual(r4MediaIDs(app), ids, "Changing and undoing Paper must preserve art placement identity")
    }


    private func selectDecorationCategory(_ app:XCUIApplication,_ category:String) {
        let strip=app.scrollViews["decor-category-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout:5))
        let target=app.buttons["vector-category-"+category]
        func visible() -> Bool {
            guard target.exists, !target.frame.isEmpty,
                  strip.frame.insetBy(dx: -1, dy: -1).contains(target.frame) else { return false }
            return target.isHittable
        }
        let directions: [(CGFloat, CGFloat)] = [(0.78, 0.23), (0.23, 0.78)]
        for (from, to) in directions {
            for _ in 0..<10 {
                if visible() { target.tap(); return }
                let start = strip.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
                let end = strip.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
        }
        XCTAssertTrue(visible(),"Decoration category must be reachable: "+category)
        if visible() {target.tap()}
    }

    @MainActor
    func testContinuousDecorationInsertionKeepsLibraryAndUndo() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        tapEditorTool(app,"Decor")
        selectDecorationCategory(app,"ins")
        let toggle=app.buttons["decor-keep-adding"]
        XCTAssertTrue(toggle.waitForExistence(timeout:5));toggle.tap()
        let search=app.textFields["decor-search"]
        XCTAssertTrue(search.waitForExistence(timeout:5));search.tap();search.typeText("headphones")
        let done=app.buttons["decor-search-done"]
        XCTAssertTrue(done.waitForExistence(timeout:5));done.tap()
        let asset=app.buttons["vector-add-ds2-ins-headphones"]
        XCTAssertTrue(asset.waitForExistence(timeout:5));asset.tap()
        XCTAssertTrue(asset.waitForExistence(timeout:5));XCTAssertTrue(asset.isHittable);asset.tap()
        XCTAssertTrue(app.buttons["Close Decor"].waitForExistence(timeout:5))
        app.buttons["Close Decor"].tap()
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
    }

    @MainActor
    func testSupplementalDecorationSearchInsertAndUndo() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        tapEditorTool(app,"Decor")
        selectDecorationCategory(app,"ins")
        let search=app.textFields["decor-search"]
        XCTAssertTrue(search.waitForExistence(timeout:5))
        search.tap();search.typeText("headphones")
        let done=app.buttons["decor-search-done"]
        XCTAssertTrue(done.waitForExistence(timeout:5));done.tap()
        let asset=app.buttons["vector-add-ds2-ins-headphones"]
        XCTAssertTrue(asset.waitForExistence(timeout:5))
        XCTAssertTrue(asset.isHittable);asset.tap()
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        captureScreenshot(app,name:"DecorationSupplement-ins-headphones")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
    }

    @MainActor
    func testVectorKitNativeLabelEditingAndUndo() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        tapEditorTool(app,"Decor")
        selectDecorationCategory(app,"components")
        let search=app.textFields["decor-search"]
        XCTAssertTrue(search.waitForExistence(timeout:5));search.tap();search.typeText("a-02")
        app.buttons["decor-search-done"].tap()
        let label=app.buttons["vector-add-a-02"]
        XCTAssertTrue(label.waitForExistence(timeout:5));label.tap()
        tapEditorTool(app,"Style")
        let field=app.textFields["kit-component-text"]
        XCTAssertTrue(field.waitForExistence(timeout:5))
        field.tap()
        field.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:7)+"My day")
        XCTAssertEqual(field.value as? String,"My day")
        captureScreenshot(app,name:"VectorKit-native-label-editing")
        // The Style tool for a decoration opens the Decoration style inspector.
        // Preserve the user-facing text edit, real close action, and undo assertion.
        let close=app.buttons["Close Decoration style"]
        XCTAssertTrue(close.waitForExistence(timeout:5))
        XCTAssertTrue(close.isHittable)
        close.tap()
        let closed=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in !close.exists },object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[closed],timeout:5),.completed)
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
    }

    @MainActor
    func testKitPhotoLayoutSeparateFromStickerTemplates() throws {

        let fixture = try mixedJournalBackup(twoPhotos: true)
        let run = UUID().uuidString
        let app = app(run: run, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap(); openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 8))
        r4FitLegacyPaperIfNeeded(app)
        let stickers = r4MediaIDs(app), photos = r4MediaIDs(app, label: "Placed photo")
        XCTAssertEqual(stickers.count, 2); XCTAssertEqual(photos.count, 2)
        r4OpenLayout(app)
        openDirectLayoutCandidates(app)
        XCTAssertFalse(app.buttons["layout-category-Photo"].exists)
        XCTAssertFalse(app.buttons["layout-category-Template"].exists)
        directLayoutCandidates(app).firstMatch.tap()
        // 52.1 device stack overflow occurred during dock construction,
        // before opening its Menu. Verify the live group dock and menu.
        let more=app.buttons["direct-group-more"]
        XCTAssertTrue(more.waitForExistence(timeout:8))
        XCTAssertEqual(app.state,.runningForeground)
        tapScrollableEditorDockButton(app, identifier: "direct-group-more")
        let shape=app.buttons["Shape"]
        XCTAssertTrue(shape.waitForExistence(timeout:5))
        shape.tap()
        XCTAssertEqual(app.state,.runningForeground)
        tapScrollableEditorDockButton(app, identifier: "direct-group-tool-layout", revealFromRight: true)
        let dismiss=app.buttons["Close Layout"]
        XCTAssertTrue(dismiss.waitForExistence(timeout:5));dismiss.tap()
        r4OpenLayout(app)
        XCTAssertTrue(app.buttons["direct-group-more"].waitForExistence(timeout:8))
        XCTAssertEqual(app.state,.runningForeground)
        for key in ["gap","corner"] {
            let tool=app.buttons["direct-group-tool-"+key]
            XCTAssertTrue(tool.waitForExistence(timeout:5))
            tapScrollableEditorDockButton(app, identifier: "direct-group-tool-"+key)
            XCTAssertTrue(app.sliders["direct-parameter-"+key].waitForExistence(timeout:5))
        }
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        let close=app.buttons["Close Layout"];if close.exists {close.tap()}
        XCTAssertEqual(r4MediaIDs(app), stickers); XCTAssertEqual(r4MediaIDs(app, label: "Placed photo"), photos)
        captureScreenshot(app, name: "Unified-photo-and-sticker-layout")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        XCTAssertEqual(r4MediaIDs(app, label: "Placed photo"), photos)
        app.buttons["Redo edit"].tap()
        app.terminate()
        let reopened = self.app(run: run)
        reopened.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout:8))
        XCTAssertEqual(r4MediaIDs(reopened, label:"Placed photo"),photos)
        for _ in 0..<3 {
            r4OpenLayout(reopened)
            XCTAssertTrue(reopened.buttons["direct-group-more"].waitForExistence(timeout:8))
            XCTAssertEqual(reopened.state,.runningForeground)
            reopened.buttons["Close Layout"].tap()
        }
    }

    @MainActor
    func testVectorKitTrackerNativeToggle() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        tapEditorTool(app,"Decor")
        selectDecorationCategory(app,"components")
        let tracker=app.buttons["vector-add-b-08"]
        let assetGrid=app.scrollViews["vector-assets-grid"]
        XCTAssertTrue(assetGrid.waitForExistence(timeout:5))
        // Exercise actual catalog search without a global swipe that can
        // dismiss the whole inspector rather than just the keyboard.
        let search=app.textFields["decor-search"]
        XCTAssertTrue(search.waitForExistence(timeout:5))
        search.tap();search.typeText("b-08")
        let done=app.buttons["decor-search-done"]
        XCTAssertTrue(done.waitForExistence(timeout:5));done.tap()
        XCTAssertTrue(assetGrid.waitForExistence(timeout:5),"Finishing search must leave the inspector open")
        XCTAssertTrue(tracker.waitForExistence(timeout:5))
        XCTAssertTrue(tracker.isHittable);tracker.tap()
        tapEditorTool(app,"Style")
        let monday=app.buttons["kit-day-0"]
        XCTAssertTrue(monday.waitForExistence(timeout:5))
        XCTAssertFalse(monday.isSelected)
        monday.tap();XCTAssertTrue(monday.isSelected)
        captureScreenshot(app,name:"VectorKit-native-tracker")
    }

    @MainActor
    func testVectorKitDecorFromExistingInspector() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        tapEditorTool(app,"Decor")
        selectDecorationCategory(app,"ins")
        let search=app.textFields["decor-search"]
        XCTAssertTrue(search.waitForExistence(timeout:5));search.tap();search.typeText("ds2-ins-headphones")
        app.buttons["decor-search-done"].tap()
        let asset=app.buttons["vector-add-ds2-ins-headphones"]
        XCTAssertTrue(asset.waitForExistence(timeout:5))
        asset.tap()
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        captureScreenshot(app,name:"VectorKit-independent-decoration")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
    }

    /// Three separate groups on one fixed sheet. Fixture positions are
    /// authored explicitly so this tests paper taps, not an accessibility
    /// shortcut or a group picker. Each group has a distinct saved gap.
    @MainActor
    func testPaperTapSwitchesThreeGroupsWithoutChangingToolOrHistory() throws {
        let fixture=try mixedJournalBackup(twoPhotos:true)
        var root=try XCTUnwrap(JSONSerialization.jsonObject(with:fixture.data) as? [String:Any])
        var notebook=try XCTUnwrap(root["notebook"] as? [String:Any])
        var pages=try XCTUnwrap(notebook["pages"] as? [String:[String:Any]])
        var page=try XCTUnwrap(pages[fixture.day])
        var items=try XCTUnwrap(page["items"] as? [[String:Any]])
        XCTAssertEqual(items.count,5)
        let groups=(0..<3).map{_ in UUID().uuidString}
        let coords:[(Double,Double)]=[(0.24,0.29),(0.72,0.29),(0.28,0.60),(0.72,0.60)]
        let ranks=[0,0,1,2]
        for i in 0..<4 {
            let index=i+1,g=ranks[i]
            items[index]["at"]=["x":coords[i].0,"y":coords[i].1]
            items[index]["angle"]=0
            items[index]["scale"]=0.65
            items[index]["directLayoutGroup"]=groups[g]
            items[index]["directLayoutChoice"]=g==0 ? "balanced:7500":"L01-01:7500"
            items[index]["directLayoutOrder"]=g==0 ? i:0
            items[index]["directLayoutGap"]=[3,9,15][g]
        }
        page["items"]=items;page["paperRatio"]="3:4";pages[fixture.day]=page
        notebook["pages"]=pages;root["notebook"]=notebook
        // Fixed paper geometry requires capture backup schema v4; the
        // shared mixed-media fixture starts at v2 for legacy pages.
        root["version"]=4
        let data=try JSONSerialization.data(withJSONObject:root)
        let run=UUID().uuidString,app=app(run:run,backup:data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        let paper=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout:8))
        let before=r4MediaIDs(app,label:"Placed photo").union(r4MediaIDs(app))
        XCTAssertEqual(before.count,4)
        r4OpenLayout(app)
        let gap=app.buttons["direct-group-tool-gap"]
        XCTAssertTrue(gap.waitForExistence(timeout:5));gap.tap()
        let slider=app.sliders["direct-parameter-gap"]
        XCTAssertTrue(slider.waitForExistence(timeout:5))
        let undo=app.buttons["Undo edit"],wasUndoEnabled=undo.isEnabled
        func tapMedia(_ index:Int) throws {
            let id=try XCTUnwrap(items[index]["id"] as? String)
            let object=app.descendants(matching:.any)["paper-object-"+id.uppercased()].firstMatch
            XCTAssertTrue(object.waitForExistence(timeout:5))
            // Physical coordinate, even when the active group overlay owns it.
            object.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
            XCTAssertTrue(slider.exists,"Switching groups must retain Gap")
        }
        try tapMedia(3)
        let b=try XCTUnwrap(slider.value as? String)
        try tapMedia(4)
        let c=try XCTUnwrap(slider.value as? String)
        XCTAssertNotEqual(b,c)
        try tapMedia(1)
        let first=try XCTUnwrap(slider.value as? String)
        XCTAssertNotEqual(first,b);XCTAssertNotEqual(first,c)
        try tapMedia(3);XCTAssertEqual(slider.value as? String,b)
        XCTAssertEqual(undo.isEnabled,wasUndoEnabled,"Selecting groups must not create history")
        XCTAssertEqual(before,r4MediaIDs(app,label:"Placed photo").union(r4MediaIDs(app)))
        captureScreenshot(app,name:"Three-layout-groups-gap-retained")
        app.buttons["Close Layout"].tap()
        try tapIndependentPhoto(items[3],app:app)
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:5))
        app.buttons["journal-done"].tap()
        XCTAssertTrue(app.buttons["Edit journal"].waitForExistence(timeout:5))
        app.terminate()
        let reopened=self.app(run:run)
        reopened.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout:10))
        XCTAssertTrue(reopened.descendants(matching:.any)["fixed-paper-canvas"].firstMatch.waitForExistence(timeout:8))
        // The first accessibility snapshot may arrive while the restored
        // fixed paper is mounting its media. Wait for the SAME four IDs,
        // then keep the original exact equality (not a partial count).
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            before == self.r4MediaIDs(reopened,label:"Placed photo").union(self.r4MediaIDs(reopened))
        },object:reopened)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:8),.completed,"Restored media identity must match before group switching")
        XCTAssertEqual(before,r4MediaIDs(reopened,label:"Placed photo").union(r4MediaIDs(reopened)))
    }

    @MainActor
    private func tapIndependentPhoto(_ item:[String:Any],app:XCUIApplication) throws {
        let id=try XCTUnwrap(item["id"] as? String)
        let object=app.descendants(matching:.any)["paper-object-"+id.uppercased()].firstMatch
        XCTAssertTrue(object.waitForExistence(timeout:5))
        object.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
    }

    @MainActor
    func testReaderEditorWorkspaceKeepsSamePaperAndNoChromeSeam() throws {
        let fixture=try mixedJournalBackup(twoPhotos:true)
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        r4FitLegacyPaperIfNeeded(app)
        let paper=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout:5))
        app.buttons["journal-done"].tap()
        let edit=app.buttons["Edit journal"]
        XCTAssertTrue(edit.waitForExistence(timeout:5))
        let readerFrame=paper.frame
        captureScreenshot(app,name:"Workspace-01-reader")
        edit.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        let editorFrame=paper.frame
        XCTAssertEqual(editorFrame.width,readerFrame.width,accuracy:2)
        XCTAssertEqual(editorFrame.height,readerFrame.height,accuracy:2)
        XCTAssertEqual(editorFrame.midX,readerFrame.midX,accuracy:2)
        captureScreenshot(app,name:"Workspace-02-editor")
        assertWorkspaceMarginContinuity()
        r4OpenLayout(app)
        XCTAssertEqual(paper.frame.width,editorFrame.width,accuracy:2)
        captureScreenshot(app,name:"Workspace-03-layout-drawer")
        app.buttons["Close Layout"].tap()
        XCTAssertEqual(paper.frame.width,editorFrame.width,accuracy:2)
        let photo=try XCTUnwrap(r4MediaIDs(app,label:"Placed photo").sorted().first)
        app.descendants(matching:.any)[photo].firstMatch.tap()
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:5))
        captureScreenshot(app,name:"Workspace-04-object-selected")
        assertWorkspaceMarginContinuity()
        app.buttons["journal-done"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout:5))
        XCTAssertEqual(paper.frame.width,readerFrame.width,accuracy:2)
        captureScreenshot(app,name:"Workspace-05-reader-return")
    }

    // Sample the unobstructed side margin in the system-bar / workbench /
    // dock regions. The full screenshots above are retained for human review.
    @MainActor
    private func assertWorkspaceMarginContinuity(file:StaticString=#filePath,line:UInt=#line) {
        guard let image=XCUIScreen.main.screenshot().image.cgImage else{
            XCTFail("Cannot read screen pixels",file:file,line:line);return
        }
        func rgb(_ x:Double,_ y:Double)->[UInt8]? {
            guard let pixel=image.cropping(to:CGRect(x:CGFloat(Int(x*Double(image.width))),y:CGFloat(Int(y*Double(image.height))),width:1,height:1)) else{return nil}
            var rgba=[UInt8](repeating:0,count:4)
            return rgba.withUnsafeMutableBytes {buffer -> [UInt8]? in
                guard let context=CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
                context.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1))
                return [buffer[0],buffer[1],buffer[2]]
            }
        }
        guard let reference=rgb(0.018,0.48) else{XCTFail("Missing workbench sample",file:file,line:line);return}
        for y in [0.065,0.91,0.95] {
            guard let sample=rgb(0.018,y) else{XCTFail("Missing margin sample",file:file,line:line);continue}
            XCTAssertTrue(zip(reference,sample).allSatisfy{abs(Int($0.0)-Int($0.1))<=12},
                          "Hard background seam at normalized row \(y): \(reference) vs \(sample)",file:file,line:line)
        }
    }

    @MainActor
    func testDirectLayoutStationaryHoldSwapsOnlyTwoSlots() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup(twoPhotos:true)
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        r4FitLegacyPaperIfNeeded(app)
        r4OpenLayout(app);openDirectLayoutCandidates(app)
        directLayoutCandidates(app).firstMatch.tap()
        let body=app.descendants(matching:.any)["direct-layout-body"].firstMatch
        XCTAssertTrue(body.waitForExistence(timeout:5))
        let photos=r4MediaIDs(app,label:"Placed photo").sorted()
        XCTAssertEqual(photos.count,2)
        let first=app.descendants(matching:.any)[photos[0]].firstMatch
        let second=app.descendants(matching:.any)[photos[1]].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout:5));XCTAssertTrue(second.exists)
        let a=first.frame,b=second.frame
        XCTAssertGreaterThan(hypot(a.midX-b.midX,a.midY-b.midY),20)
        let stickers=r4MediaIDs(app)
        let others=Dictionary(uniqueKeysWithValues:stickers.map { id in
            (id,app.descendants(matching:.any)[id].firstMatch.frame)
        })
        // Keep the drag endpoints fixed in screen space while the source
        // is lifted. Neither coordinate should follow the moving artwork.
        let screen=app.frame
        let origin=app.coordinate(withNormalizedOffset:.zero)
        func slotCenter(_ rect:CGRect)->XCUICoordinate {
            origin.withOffset(CGVector(dx:rect.midX-screen.minX,dy:rect.midY-screen.minY))
        }
        // The layout drawer clips the lower slot without resizing paper.
        // Keep the UUID-selected direction, but touch visible slot interiors.
        let viewport = app.descendants(matching:.any)["paper-viewport"].firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout:5))
        let visiblePaper = viewport.frame.intersection(body.frame)
        let startSlot = a.intersection(visiblePaper)
        let endSlot = b.intersection(visiblePaper)
        XCTAssertGreaterThan(startSlot.height, 8, "Source outside visible paper: \(a), \(visiblePaper)")
        XCTAssertGreaterThan(endSlot.height, 8, "Destination outside visible paper: \(b), \(visiblePaper)")
        XCTAssertGreaterThan(min(startSlot.width,endSlot.width), 8)
        slotCenter(startSlot).press(forDuration:0.55,thenDragTo:slotCenter(endSlot))
        let swapped=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            abs(first.frame.midX-b.midX)<3 && abs(first.frame.midY-b.midY)<3 &&
            abs(second.frame.midX-a.midX)<3 && abs(second.frame.midY-a.midY)<3
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[swapped],timeout:5),.completed,"A stationary hold followed by drag must swap the two slot centers. Before \(a), \(b), now \(first.frame), \(second.frame), paper \(body.frame)")
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),Set(photos))
        XCTAssertEqual(r4MediaIDs(app),stickers)
        for (id,old) in others {
            let current=app.descendants(matching:.any)[id].firstMatch.frame
            XCTAssertEqual(current.midX,old.midX,accuracy:3)
            XCTAssertEqual(current.midY,old.midY,accuracy:3)
        }
        XCTAssertTrue(app.buttons["Close Layout"].exists)
        app.buttons["Undo edit"].tap()
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            abs(first.frame.midX-a.midX)<3 && abs(first.frame.midY-a.midY)<3 &&
            abs(second.frame.midX-b.midX)<3 && abs(second.frame.midY-b.midY)<3
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:5),.completed,"One undo must restore both slots")
    }

    @MainActor
    func testGridLayoutShowsIndependentSpacingControls() throws {
        let fixture=try mixedJournalBackup(twoPhotos:true)
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        r4FitLegacyPaperIfNeeded(app)
        r4OpenLayout(app);openDirectLayoutCandidates(app)
        let paper=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout:5))
        let width=paper.frame.width
        let expand=app.buttons["layout-gallery-expand"]
        XCTAssertTrue(expand.waitForExistence(timeout:5))
        expand.tap()
        XCTAssertEqual(paper.frame.width,width,accuracy:2,"Expanding the catalog must not refit the sheet")
        captureScreenshot(app,name:"Layout-expanded-catalog")
        expand.tap()
        XCTAssertEqual(paper.frame.width,width,accuracy:2)
        directLayoutCandidates(app).firstMatch.tap()
        let gap=app.buttons["direct-group-tool-gap"],corner=app.buttons["direct-group-tool-corner"]
        XCTAssertTrue(gap.waitForExistence(timeout:5));gap.tap()
        XCTAssertTrue(app.sliders["direct-parameter-gap"].waitForExistence(timeout:5))
        corner.tap()
        XCTAssertTrue(app.sliders["direct-parameter-corner"].waitForExistence(timeout:5))
        XCTAssertFalse(app.sliders["direct-parameter-gap"].exists)
        for removed in ["margin","size","position"] {
            XCTAssertFalse(app.buttons["direct-group-tool-"+removed].exists)
        }
        let handle=app.descendants(matching:.any)["direct-group-corner-3"].firstMatch
        let move=app.descendants(matching:.any)["direct-group-move"].firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout:5))
        let viewport=app.descendants(matching:.any)["paper-viewport"].firstMatch
        XCTAssertTrue(handle.isHittable,"Group corner \(handle.frame) must be reachable in viewport \(viewport.frame)")
        XCTAssertTrue(move.waitForExistence(timeout:5))
        let ids=r4MediaIDs(app,label:"Placed photo")
        XCTAssertEqual(ids.count,2)
        let photos=ids.sorted().map {app.descendants(matching:.any)[$0].firstMatch}
        let before=photos.map { $0.frame.size }
        let origin=handle.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        origin.press(forDuration:0.1,thenDragTo:origin.withOffset(CGVector(dx:-20,dy:-20)))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),ids)
        let changed=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            // The visible handle may stay pinned to the viewport edge; only
            // the actual media geometry can prove that the group was resized.
            zip(photos,before).contains { pair in
                pair.0.exists && (abs(pair.0.frame.width-pair.1.width)>2 || abs(pair.0.frame.height-pair.1.height)>2)
            }
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[changed],timeout:5),.completed,"A direct handle must really resize the group")
        XCTAssertTrue(app.sliders["direct-parameter-corner"].exists,"Resizing must not switch tools")
        let moveOrigin=move.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
        moveOrigin.press(forDuration:0.1,thenDragTo:moveOrigin.withOffset(CGVector(dx:8,dy:8)))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),ids)
        captureScreenshot(app,name:"Layout-direct-handles")
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        XCTAssertFalse(app.buttons["layout-apply"].exists)
    }

    @MainActor
    func testAutoLayoutArtRecipeSurvivesTemplateSwitchAndAppliesOnce() throws {

        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap(); openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 8))
        r4FitLegacyPaperIfNeeded(app)
        let ids = r4MediaIDs(app); XCTAssertEqual(ids.count, 2)
        tapEditorTool(app, "Art")
        let apply = app.buttons["canvas-art-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 8))
        app.buttons["canvas-art-Retro Gouache"].tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: apply)], timeout: 25), .completed)
        XCTAssertEqual(app.staticTexts["canvas-art-count"].label, "2 / 2")
        apply.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        // Art and Layout are now two independent transactions. Layout may not
        // replace either Art layer; the store regression also checks exact bytes.
        r4OpenLayout(app); r4ApplyLayout(app)
        XCTAssertEqual(r4MediaIDs(app), ids)
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        XCTAssertEqual(r4MediaIDs(app), ids)
        captureScreenshot(app, name: "Art-survives-layout-undo")
    }

    @MainActor
    func testNotebookFirstCoverIsCentered() throws {
        let app = app(run: UUID().uuidString, backup: try photoBackup())
        openLibrary(app, section: "Journals")
        let cover = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        let centered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            cover.exists && abs(cover.frame.midX - app.frame.midX) <= 2
        }, object: cover)
        XCTAssertEqual(XCTWaiter.wait(for: [centered], timeout: 5), .completed)
        let identifier = cover.identifier
        cover.tap()
        enterNotebookEditor(app)
        app.buttons["journal-back"].tap()
        assertNotebookPager(app)
        let returned = app.buttons[identifier]
        let aligned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            returned.exists && abs(returned.frame.midX - app.frame.midX) <= 2
        }, object: returned)
        XCTAssertEqual(XCTWaiter.wait(for: [aligned], timeout: 5), .completed)
    }

    @MainActor
    func testPaperPhotoReplaceUsesSharedPickerAndKeepsPlacement() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        r4FitLegacyPaperIfNeeded(app)
        let photos=r4MediaIDs(app,label:"Placed photo"),stickers=r4MediaIDs(app)
        XCTAssertEqual(photos.count,1)
        let id=try XCTUnwrap(photos.first)
        let placement=app.descendants(matching:.any)[id].firstMatch
        XCTAssertTrue(placement.isHittable);placement.tap()
        let replace=app.buttons["Replace photo"]
        XCTAssertTrue(replace.waitForExistence(timeout:5));replace.tap()
        XCTAssertTrue(app.buttons["import-camera"].waitForExistence(timeout:10))
        let confirm=app.buttons["import-next"]
        XCTAssertTrue(confirm.exists)
        XCTAssertFalse(confirm.isEnabled)
        XCTAssertFalse(app.buttons["layout-import-photos"].exists)
        let grid=app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:10))
        let tile=grid.images.matching(NSPredicate(format:"label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@","Photo,","Image,")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:10))
        let frame=tile.frame,center=CGPoint(x:frame.midX,y:frame.midY)
        guard !frame.isEmpty,!frame.isInfinite,grid.frame.intersection(app.frame).contains(center) else {
            XCTFail("Seeded photo is not visible");return
        }
        if tile.isHittable {tile.tap()}
        else {app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.x-app.frame.minX,dy:center.y-app.frame.minY)).tap()}
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in confirm.exists && confirm.isEnabled},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:8),.completed)
        confirm.tap()
        let returned=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in !confirm.exists && replace.exists},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[returned],timeout:25),.completed)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertEqual(r4MediaIDs(app),stickers)
    }

    @MainActor
    func testPaperImportShowsBothModesWithoutSecondPickerAndCancelIsZeroWrite() throws {
        let fixture=try mixedJournalBackup(twoPhotos:true)
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-"+fixture.day].tap();openSelectedDailyJournal(app)
        let bothVisible=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            self.r4MediaIDs(app,label:"Placed photo").count==2 && self.r4MediaIDs(app).count==2
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[bothVisible],timeout:8),.completed)
        let originalPhotos=r4MediaIDs(app,label:"Placed photo"),originalStickers=r4MediaIDs(app)
        XCTAssertEqual(originalPhotos.count,2);XCTAssertEqual(originalStickers.count,2)
        app.buttons["editor-content-drawer"].tap()
        app.buttons["tray-add-photo"].tap()
        let photo=app.buttons["layout-import-photos"],sticker=app.buttons["layout-import-stickers"]
        XCTAssertTrue(photo.waitForExistence(timeout:10))
        XCTAssertTrue(sticker.exists)
        XCTAssertTrue(app.buttons["import-camera"].exists,"Camera is available in the shared picker without a separate source route")
        XCTAssertGreaterThanOrEqual(photo.frame.height,44);XCTAssertGreaterThanOrEqual(sticker.frame.height,44)
        XCTAssertFalse(photo.isEnabled);XCTAssertFalse(sticker.isEnabled)
        XCTAssertFalse(app.buttons["import-next"].exists)
        captureScreenshot(app,name:"Paper-picker-explicit-import-modes")
        app.buttons["import-cancel"].tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        let restored=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            self.r4MediaIDs(app,label:"Placed photo")==originalPhotos && self.r4MediaIDs(app)==originalStickers
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[restored],timeout:8),.completed)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),originalPhotos)
        XCTAssertEqual(r4MediaIDs(app),originalStickers)
    }

    @MainActor
    func testPaperStickerExtractionShowsReviewBeforeAnyWrite() throws {
        let run=UUID().uuidString
        let app=app(run:run)
        tapWriteToday(app)
        let originalPhotos=r4MediaIDs(app,label:"Placed photo"),originalStickers=r4MediaIDs(app)
        app.buttons["editor-content-drawer"].tap()
        app.buttons["tray-add-photo"].tap()
        let stickerMode=app.buttons["layout-import-stickers"]
        XCTAssertTrue(stickerMode.waitForExistence(timeout:10))
        let grid=app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:10))
        let tile=grid.images.matching(NSPredicate(format:"label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@","Photo,","Image,")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:10))
        let frame=tile.frame,center=CGPoint(x:frame.midX,y:frame.midY)
        guard !frame.isEmpty,!frame.isInfinite,grid.frame.intersection(app.frame).contains(center) else {
            XCTFail("Seeded photo is not visible");return
        }
        if tile.isHittable {tile.tap()}
        else {app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.x-app.frame.minX,dy:center.y-app.frame.minY)).tap()}
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in stickerMode.exists && stickerMode.isEnabled},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:8),.completed)
        stickerMode.tap()
        let confirm=app.buttons["subject-review-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout:15),"Automatic extraction must show review even with no separable subject")
        captureScreenshot(app,name:"Paper-sticker-subject-review")
        let close=app.buttons["import-close"]
        XCTAssertTrue(close.waitForExistence(timeout:5));close.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),originalPhotos)
        XCTAssertEqual(r4MediaIDs(app),originalStickers)
    }

    @MainActor
    func testPaperPickerPhotoModeCommitsOnceAndRestoresIndependentEditing() throws {
        let run=UUID().uuidString,app=app(run:run)
        tapWriteToday(app)
        let before=r4MediaIDs(app,label:"Placed photo")
        XCTAssertTrue(before.isEmpty)
        app.buttons["editor-content-drawer"].tap()
        app.buttons["tray-add-photo"].tap()
        let photoMode=app.buttons["layout-import-photos"]
        let stickerMode=app.buttons["layout-import-stickers"]
        XCTAssertTrue(photoMode.waitForExistence(timeout:10))
        let grid=app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:10))
        let tile=grid.images.matching(NSPredicate(format:"label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@","Photo,","Image,")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:10))
        let frame=tile.frame,center=CGPoint(x:frame.midX,y:frame.midY)
        guard !frame.isEmpty,!frame.isInfinite,grid.frame.intersection(app.frame).contains(center) else {
            XCTFail("Seeded photo is not visible");return
        }
        if tile.isHittable {tile.tap()}
        else {app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(dx:center.x-app.frame.minX,dy:center.y-app.frame.minY)).tap()}
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            photoMode.exists && photoMode.isEnabled && stickerMode.exists && stickerMode.isEnabled
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:8),.completed)
        captureScreenshot(app,name:"Paper-import-selected-two-actions")
        photoMode.tap()
        let imported=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
            !photoMode.exists && self.r4MediaIDs(app,label:"Placed photo").count==1
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[imported],timeout:25),.completed,"Original photo import should return directly to paper")
        XCTAssertFalse(app.buttons["import-next"].exists)
        XCTAssertTrue(r4MediaIDs(app).isEmpty)
        let ids=r4MediaIDs(app,label:"Placed photo")
        let close=app.buttons["Close Layout"]
        if close.exists {close.tap()}
        let undo=app.buttons["Undo edit"];XCTAssertTrue(undo.isEnabled);undo.tap()
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),before)
        app.buttons["Redo edit"].tap()
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),ids)
        let id=try XCTUnwrap(ids.first)
        app.descendants(matching:.any)[id].firstMatch.tap()
        XCTAssertTrue(app.buttons["Crop photo"].waitForExistence(timeout:5))
        captureScreenshot(app,name:"Paper-import-original-independent")
        app.buttons["journal-done"].tap()
        app.terminate()
        let reopened=self.app(run:run)
        tapWriteToday(reopened)
        XCTAssertEqual(r4MediaIDs(reopened,label:"Placed photo"),ids)
    }

    @MainActor
    func testContentDrawerShowsImportSourcesBeforeStickerCollection() throws {
        let app=app(run:UUID().uuidString,backup:try stickerBackup())
        tapWriteToday(app)
        app.buttons["editor-content-drawer"].tap()
        for id in ["tray-add-photo","tray-motion","tray-import-stickers","tray-import-dynamic-stickers"] {
            let item=app.buttons[id]
            XCTAssertTrue(item.waitForExistence(timeout:5))
            XCTAssertTrue(item.isHittable)
        }
        let sticker=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch
        XCTAssertFalse(sticker.exists)
        app.buttons["tray-stickers-tab"].tap()
        XCTAssertTrue(sticker.waitForExistence(timeout:5))
    }

    @MainActor
    func testSystemMotionSourcePreservesPersonalSelectionAndUndo() throws {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString,backup:try stickerBackup())
        tapWriteToday(app)
        let drawer=app.buttons["editor-content-drawer"]
        XCTAssertTrue(drawer.waitForExistence(timeout:8));drawer.tap()
        app.buttons["tray-stickers-tab"].tap()
        let personal=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch
        XCTAssertTrue(personal.waitForExistence(timeout:5));personal.tap()
        let add=app.buttons["tray-add-selected"]
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertEqual(add.label,"Add selected (1)")
        let sources=app.segmentedControls["tray-sticker-source"]
        XCTAssertTrue(sources.waitForExistence(timeout:5))
        sources.buttons["System stickers"].tap()
        selectDecorationCategory(app,"motion")
        XCTAssertFalse(app.buttons["system-motion-frost-tree"].exists)
        let preset=app.buttons["system-motion-surface-orbit-v2"]
        XCTAssertTrue(preset.waitForExistence(timeout:5))
        XCTAssertTrue(preset.isHittable);preset.tap()
        // A pending personal selection keeps the drawer open. A system layer
        // must not implicitly add it or delete it on switching sources.
        XCTAssertTrue(sources.waitForExistence(timeout:5))
        sources.buttons["My stickers"].tap()
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertEqual(add.label,"Add selected (1)")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["tray-stickers-tab"].waitForExistence(timeout:5))
        app.buttons["Cancel"].tap()
        let layer=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Surface orbit")).firstMatch
        XCTAssertTrue(layer.waitForExistence(timeout:5))
        XCTAssertEqual(r4MediaIDs(app,label:"Placed sticker").count,0,"Unsubmitted personal sticker must not be placed")
        let undo=app.buttons["Undo edit"]
        XCTAssertTrue(undo.isEnabled);undo.tap()
        XCTAssertFalse(layer.exists)
        // The same previously selected personal asset remains available.
        drawer.tap();app.buttons["tray-stickers-tab"].tap()
        XCTAssertTrue(personal.waitForExistence(timeout:5))
    }

    @MainActor
    func testStationaryPhotoTapThenDirectCropTwice() throws {
        continueAfterFailure=false
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        let photo=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@", "Placed photo")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout:8))
        let handle=app.buttons["object-crop-handle"]
        XCTAssertFalse(handle.exists)
        let before=photo.frame
        photo.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
        for _ in 0..<2 {
            XCTAssertTrue(handle.waitForExistence(timeout:5))
            XCTAssertTrue(handle.isHittable)
            handle.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
            XCTAssertTrue(app.descendants(matching:.any)["editor-crop-surface"].firstMatch.waitForExistence(timeout:5))
            app.buttons["Close Crop"].tap()
            XCTAssertTrue(photo.waitForExistence(timeout:5))
            XCTAssertEqual(photo.frame.midX,before.midX,accuracy:1)
            XCTAssertEqual(photo.frame.midY,before.midY,accuracy:1)
        }
        // The last touch in the recording starts just left of the icon,
        // holds, then travels outward. Also exercise a real inward edit.
        for offset in [CGVector(dx:-28,dy:-20),CGVector(dx:24,dy:16)] {
            XCTAssertTrue(handle.waitForExistence(timeout:5))
            let start=handle.coordinate(withNormalizedOffset:CGVector(dx:0.32,dy:0.58))
            start.press(forDuration:0.35,thenDragTo:start.withOffset(offset))
            XCTAssertEqual(app.state,.runningForeground)
            XCTAssertFalse(app.descendants(matching:.any)["editor-crop-surface"].firstMatch.exists)
            XCTAssertTrue(handle.waitForExistence(timeout:5))
        }
        XCTAssertLessThan(photo.frame.width,before.width)
        let undo=app.buttons["Undo edit"]
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertEqual(photo.frame.width,before.width,accuracy:1)
    }

    @MainActor
    func testMediaCornerActionsOpenForPhotoAndSticker() throws {
        continueAfterFailure = false
        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        func select(_ name: String) {
            let item = app.descendants(matching:.any).matching(NSPredicate(format:"label == %@",name)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout:5))
            item.tap()
        }

        // Direct media controls coexist with accessible dock equivalents.
        select("Placed photo")
        for id in ["object-crop-handle","object-rotation-handle","paper-object-more-actions","object-corner-3"] {
            XCTAssertTrue(app.descendants(matching:.any)[id].firstMatch.waitForExistence(timeout:5),"Missing media control: "+id)
        }
        let more=app.buttons["paper-object-more-actions"]
        XCTAssertTrue(more.isHittable)
        more.tap()
        let livePhoto=app.buttons["Live Photo"]
        XCTAssertTrue(livePhoto.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Lock"].exists)
        try dismissPlacementActions(app,visibleAction:livePhoto)
        let dismissed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:livePhoto)
        XCTAssertEqual(XCTWaiter.wait(for:[dismissed],timeout:5),.completed)

        let crop=app.buttons["object-crop-handle"]
        XCTAssertTrue(crop.isHittable)
        crop.tap()
        XCTAssertTrue(app.descendants(matching:.any)["editor-crop-surface"].firstMatch.waitForExistence(timeout:5))
        app.buttons["Close Crop"].tap()
        let placed=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo")).firstMatch
        // Both closes animate the paper viewport. Compare settled screen
        // coordinates on both sides, retaining the one-point tolerance.
        func settledPhotoFrame() -> CGRect {
            var last=CGRect.null
            var since=ProcessInfo.processInfo.systemUptime
            let settled=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
                guard placed.exists else {last = .null;return false}
                let frame=placed.frame
                let now=ProcessInfo.processInfo.systemUptime
                guard !frame.isEmpty, !frame.isInfinite, frame==last else {
                    last=frame;since=now;return false
                }
                return now-since >= 0.35
            },object:placed)
            XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:5),.completed)
            return last
        }
        let originalFrame=settledPhotoFrame()
        placed.doubleTap()
        let closeReframe=app.buttons["Close Reframe"]
        XCTAssertTrue(closeReframe.waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["1:1"].exists)
        closeReframe.tap()
        let restoredFrame=settledPhotoFrame()
        XCTAssertEqual(restoredFrame.midX,originalFrame.midX,accuracy:1)
        XCTAssertEqual(restoredFrame.midY,originalFrame.midY,accuracy:1)
        XCTAssertEqual(restoredFrame.width,originalFrame.width,accuracy:1)
        XCTAssertEqual(restoredFrame.height,originalFrame.height,accuracy:1)

        tapScrollableEditorDockButton(app, identifier:"editor-photo-more")
        let live = app.buttons["editor-replace-live-photo"]
        XCTAssertTrue(live.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["photo-duplicate"].exists)
        XCTAssertTrue(app.buttons["photo-delete"].exists)
        let cancel=app.buttons["Cancel"]
        if cancel.isHittable {cancel.tap()}
        else {app.coordinate(withNormalizedOffset:CGVector(dx:0.95,dy:0.15)).tap()}
        XCTAssertFalse(live.exists)

        // Stickers expose Copy and Delete directly. Exercise both on a copy
        // and require the original sticker and photo IDs to be unchanged.
        let stickers = r4MediaIDs(app)
        let photos = r4MediaIDs(app, label:"Placed photo")
        select("Placed sticker")
        for id in ["object-rotation-handle","paper-object-more-actions","object-corner-3"] {
            XCTAssertTrue(app.descendants(matching:.any)[id].firstMatch.waitForExistence(timeout:5),"Missing sticker control: "+id)
        }
        tapScrollableEditorDockButton(app, identifier:"Duplicate")
        let duplicated = r4MediaIDs(app)
        XCTAssertEqual(duplicated.count,stickers.count+1)
        XCTAssertTrue(Set(stickers).isSubset(of:Set(duplicated)))
        XCTAssertFalse(live.exists)
        tapScrollableEditorDockButton(app, identifier:"Remove placement")
        XCTAssertEqual(r4MediaIDs(app),stickers)
        XCTAssertEqual(r4MediaIDs(app,label:"Placed photo"),photos)
        XCTAssertTrue(app.buttons["journal-done"].exists)
    }

    @MainActor
    func testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing() throws {
        let fixture = try mixedJournalBackup()
        let app = app(run: UUID().uuidString, backup: fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Adapt legacy paper?"].exists)
        app.buttons["journal-done"].tap()
        let readShare = app.buttons["journal-share-direct"]
        XCTAssertTrue(readShare.waitForExistence(timeout:5), "Done must return to reading without an adaptation prompt")
        readShare.tap()
        let share = app.buttons["journal-export-share"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        let format = app.segmentedControls["journal-export-format"]
        XCTAssertTrue(format.waitForExistence(timeout: 5))
        format.buttons["PDF"].tap()
        XCTAssertTrue(format.buttons["PDF"].isSelected)
        app.buttons["Close preview"].tap()
        XCTAssertTrue(app.buttons["Edit journal"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testJournalShareSocialCardTemplateAndBrandStayInPreview() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        app.buttons["day-\(fixture.day)"].tap()
        openSelectedDailyJournal(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        app.buttons["journal-done"].tap()
        app.buttons["journal-share-direct"].tap()
        let layout=app.segmentedControls["journal-share-template"]
        XCTAssertTrue(layout.waitForExistence(timeout:10))
        layout.buttons["1:1"].tap()
        let brand=app.switches["journal-share-brand"]
        XCTAssertTrue(brand.waitForExistence(timeout:5))
        XCTAssertEqual(brand.value as? String,"0")
        brand.tap()
        XCTAssertEqual(brand.value as? String,"1")
        layout.buttons["4:5"].tap()
        XCTAssertTrue(layout.buttons["4:5"].isSelected)
        XCTAssertTrue(app.buttons["journal-export-share"].isEnabled)
        layout.buttons["Original"].tap()
        XCTAssertFalse(brand.exists)
        app.buttons["Close preview"].tap()
        XCTAssertTrue(app.buttons["Edit journal"].waitForExistence(timeout:5))
    }

    @MainActor
    func testSelectedStickerFlatShareIsSeparateFromEditableGift() throws {
        let app=app(run:UUID().uuidString,backup:try stickerBackup(includeSource:true))
        openLibrary(app,section:"Stickers")
        let sticker=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout:5))
        app.buttons["library-options"].tap()
        app.buttons["Select stickers"].tap()
        sticker.tap()
        let action=app.buttons["library-share-selected"]
        XCTAssertTrue(action.waitForExistence(timeout:5));action.tap()
        app.buttons["library-share-selected-images"].tap()
        let count=app.staticTexts["batch-share-count"]
        XCTAssertTrue(count.waitForExistence(timeout:5))
        XCTAssertEqual(count.label,"1 stickers")
        let formats=app.segmentedControls["batch-share-format"]
        // CF-07: default preserves the current appearance. Explicit PNG
        // removes the outline; Outlined forces an outline if none was saved.
        let current=formats.buttons["Current appearance"]
        XCTAssertTrue(current.waitForExistence(timeout:5))
        XCTAssertTrue(current.isSelected)
        formats.buttons["PNG"].tap()
        XCTAssertTrue(formats.buttons["PNG"].isSelected)
        formats.buttons["Outlined"].tap()
        XCTAssertTrue(formats.buttons["Outlined"].isSelected)
        current.tap()
        XCTAssertTrue(current.isSelected)
        XCTAssertTrue(app.buttons["batch-share-images"].exists)
        XCTAssertTrue(app.buttons["batch-save-images"].exists)
        XCTAssertFalse(app.switches["work-include-sources"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(sticker.waitForExistence(timeout:5))
    }

    @MainActor
    private func dismissStickerDetail(_ app: XCUIApplication) {
        XCTAssertFalse(app.buttons["sticker-close"].exists, "No visible cross in sticker detail")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.5)).tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
            return !app.buttons["sticker-save"].exists && tile.exists && tile.isHittable
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
    }

    @MainActor
    func testPhysicalStickerPinchDoesNotOpenOrSelectTile() throws {
        let fixture=try mixedJournalBackup()
        let app=app(run:UUID().uuidString,backup:fixture.data)
        openLibrary(app,section:"Stickers")
        let tile=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:5))
        app.buttons["library-options"].tap()
        app.buttons["Grid size"].tap()
        app.buttons["sticker-columns-4"].tap()
        let id=tile.identifier,before=tile.frame.width
        // Real two-contact XCUI gesture centered on a material tile.
        tile.pinch(withScale:1.7,velocity:1.3)
        let enlarged=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            let restored=app.buttons[id]
            return restored.exists && restored.isHittable && restored.frame.width>before*1.18
        },object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[enlarged],timeout:7),.completed)
        XCTAssertFalse(app.buttons["sticker-save"].exists)
        XCTAssertFalse(app.buttons["Remove selected (1)"].exists)
        app.buttons[id].tap()
        XCTAssertTrue(app.buttons["sticker-save"].waitForExistence(timeout:5))
    }

    @MainActor
    func testPhysicalPaperPinchOnPhotoChangesViewportNotObject() throws {
        // M04: ordinary artwork is not the owner of a physical two-finger pair.
        let app=app(run:UUID().uuidString,backup:try photoBackup())
        openLibrary(app,section:"Journals")
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","cover-")).firstMatch.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        let fit=app.buttons["Fit all content"]
        XCTAssertTrue(fit.waitForExistence(timeout:5))
        let photo=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout:5))
        let before=fit.value as? String
        XCTAssertFalse(app.buttons["Undo edit"].isEnabled)
        photo.pinch(withScale:1.5,velocity:1.1)
        let zoomed=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            fit.exists && (fit.value as? String) != before
        },object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[zoomed],timeout:7),.completed)
        XCTAssertFalse(app.buttons["Undo edit"].isEnabled,"Viewport zoom must not change the photo or write history")
        XCTAssertTrue(photo.exists)
    }

    @MainActor
    func testPhysicalBlankPaperPairChangesViewportWithoutHistory() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let paper=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        let fit=app.buttons["Fit all content"]
        XCTAssertTrue(paper.waitForExistence(timeout:5))
        XCTAssertTrue(fit.waitForExistence(timeout:5))
        let original=fit.value as? String
        let undo=app.buttons["Undo edit"]
        XCTAssertFalse(undo.isEnabled)
        paper.pinch(withScale:1.5,velocity:1)
        let zoomed=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            fit.exists && (fit.value as? String) != original
        },object:app)
        XCTAssertEqual(XCTWaiter.wait(for:[zoomed],timeout:7),.completed)
        XCTAssertFalse(undo.isEnabled,"A physical pair on empty paper must not write artwork")
        XCTAssertTrue(r4MediaIDs(app).isEmpty)
        XCTAssertTrue(r4MediaIDs(app,label:"Placed photo").isEmpty)
    }

    @MainActor
    func testPhysicalBookPinchReflowsWithoutOpeningEditor() throws {
        let app=app(run:UUID().uuidString,backup:try photoBackup())
        openLibrary(app,section:"Journals")
        let cover=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout:5))
        cover.pinch(withScale:0.55,velocity:-1.1)
        let tile=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","notebook-grid-")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout:7))
        XCTAssertFalse(app.buttons["journal-done"].exists)
        XCTAssertTrue(app.buttons["Back to journal"].exists)
    }

    @MainActor
    func testStickerGridCanResizeAndOpenSameSticker() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup(includeSource: true))
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        let id = sticker.identifier
        func choose(_ columns: Int) {
            app.buttons["library-options"].tap()
            app.buttons["Grid size"].tap()
            let option = app.buttons["sticker-columns-\(columns)"]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
        }
        choose(4)
        let original = app.buttons[id].frame.width
        choose(2)
        let larger = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.buttons[id].exists && app.buttons[id].frame.width > original * 1.5
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [larger], timeout: 5), .completed)
        choose(6)
        XCTAssertLessThan(app.buttons[id].frame.width, original)
        choose(4)
        app.buttons[id].tap()
        XCTAssertTrue(app.buttons["sticker-save"].waitForExistence(timeout: 5))
        dismissStickerDetail(app)
        XCTAssertTrue(app.buttons[id].isHittable)
    }

    @MainActor
    func testStickerShareFormatsPreserveDefaultAndSourceAccess() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup(includeSource: true))
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        sticker.tap()
        let composite = app.buttons["sticker-format-Original + Sticker"]
        XCTAssertTrue(composite.waitForExistence(timeout: 5))
        if !composite.isHittable { app.swipeUp() }
        XCTAssertTrue(composite.isSelected)
        let png = app.buttons["sticker-format-PNG"]
        png.tap()
        XCTAssertTrue(png.isSelected)
        XCTAssertTrue(app.buttons["sticker-save"].isEnabled)
        XCTAssertTrue(app.buttons["sticker-share"].isEnabled)
        let card = app.buttons["sticker-format-Card"]
        card.tap()
        XCTAssertTrue(card.isSelected)
        composite.tap()
        XCTAssertTrue(composite.isSelected)
        XCTAssertTrue(app.buttons["sticker-view-original"].exists)
        dismissStickerDetail(app)
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
    }

    @MainActor
    func testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup(includeSource: true))
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        let before = sticker.frame
        sticker.tap()
        let composite = app.buttons["sticker-format-Original + Sticker"]
        let png = app.buttons["sticker-format-PNG"]
        let card = app.buttons["sticker-format-Card"]
        XCTAssertTrue(composite.waitForExistence(timeout: 5))
        XCTAssertTrue(composite.isSelected)
        let hero = app.descendants(matching: .any)["sticker-format-swipe-area"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 5))
        func drag(_ dx: CGFloat) {
            let start = hero.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)))
        }
        func waitSelected(_ item: XCUIElement) {
            expectation(for: NSPredicate { _, _ in item.isSelected }, evaluatedWith: item)
            waitForExpectations(timeout: 5)
        }
        drag(-110); waitSelected(png)
        drag(-110); waitSelected(card)
        drag(-110); XCTAssertTrue(card.isSelected)
        drag(110); waitSelected(png)
        drag(110); waitSelected(composite)
        XCTAssertTrue(app.buttons["sticker-view-original"].exists)
        // Tap outside the artwork, not a native sheet dismissal gesture.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.5)).tap()
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        XCTAssertFalse(composite.exists)
        XCTAssertEqual(sticker.frame.midY, before.midY, accuracy: 3)
    }

    @MainActor
    func testStickerShareStudioChangesOutlineAndSizeWithoutSwitchingFormat() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup(includeSource: true))
        openLibrary(app, section:"Stickers")
        let sticker=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout:5)); sticker.tap()
        let composite=app.buttons["sticker-format-Original + Sticker"]
        XCTAssertTrue(composite.waitForExistence(timeout:5)); XCTAssertTrue(composite.isSelected)
        let outline=app.buttons["sticker-studio-Outline"]
        XCTAssertTrue(outline.waitForExistence(timeout:5)); outline.tap()
        let dot=app.buttons["sticker-outline-Dot"]
        XCTAssertTrue(dot.waitForExistence(timeout:5)); dot.tap(); XCTAssertTrue(dot.isSelected)
        let viewport=app.descendants(matching:.any)["sticker-format-swipe-area"].firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout:5))
        let stable=viewport.frame
        XCTAssertGreaterThan(stable.width,100)
        func checkViewport(_ message:String) {
            let current=viewport.frame
            XCTAssertEqual(current.minX,stable.minX,accuracy:1,message)
            XCTAssertEqual(current.minY,stable.minY,accuracy:1,message)
            XCTAssertEqual(current.width,stable.width,accuracy:1,message)
            XCTAssertEqual(current.height,stable.height,accuracy:1,message)
        }
        // Keep the existing behavioral assertions; additionally check the real
        // on-screen geometry after repeated parameter/inspector changes.
        for _ in 0..<7 {
            app.buttons["sticker-studio-Size"].tap()
            checkViewport("Size")
            app.buttons["sticker-studio-Background"].tap()
            checkViewport("Background")
            outline.tap()
            checkViewport("Outline")
        }
        app.buttons["sticker-studio-Size"].tap()
        let slider=app.sliders["sticker-size-slider"]
        XCTAssertTrue(slider.waitForExistence(timeout:5)); slider.adjust(toNormalizedSliderPosition:0.15)
        checkViewport("Size slider")
        XCTAssertTrue(composite.isSelected)
        app.buttons["sticker-format-PNG"].tap()
        XCTAssertTrue(app.buttons["sticker-format-PNG"].isSelected)
        checkViewport("PNG")
        app.buttons["sticker-format-Original + Sticker"].tap()
        checkViewport("Composite")
        app.buttons["sticker-studio-Outline"].tap()
        XCTAssertTrue(dot.waitForExistence(timeout:5)); XCTAssertTrue(dot.isSelected)
    }

    @MainActor
    func testWorkSendShowsSelectedStickerAndSourceOptInDefaultsOff() throws {
        let app=app(run:UUID().uuidString,backup:try stickerBackup(includeSource:true))
        openLibrary(app,section:"Stickers")
        let sticker=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout:5));sticker.tap()
        let gift=app.buttons["sticker-send-work"]
        XCTAssertTrue(gift.waitForExistence(timeout:5));gift.tap()
        let count=app.staticTexts["work-send-count"]
        XCTAssertTrue(count.waitForExistence(timeout:5))
        XCTAssertEqual(count.label,"1 stickers · 0 pages")
        let toggle=app.switches["work-include-sources"]
        XCTAssertTrue(toggle.exists);XCTAssertEqual(toggle.value as? String,"0")
        XCTAssertTrue(app.buttons["work-send-file"].exists)
        XCTAssertTrue(app.buttons["work-send-nearby"].exists,"Nearby transfer must be reachable in production builds")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(sticker.waitForExistence(timeout:10))
    }

    @MainActor
    func testWorkReceiveFilePreviewDestinationAndDuplicateReceipt() throws {
        let app=app(run:UUID().uuidString)
        openLibrary(app,section:"Stickers")
        let options=app.buttons["library-options"]
        XCTAssertTrue(options.waitForExistence(timeout:5));options.tap()
        let receive=app.buttons["library-receive-work"]
        XCTAssertTrue(receive.waitForExistence(timeout:5));receive.tap()
        XCTAssertTrue(app.buttons["work-receive-nearby"].exists,"Nearby receive must be reachable in production builds")
        let invalid=app.buttons["work-receive-invalid-fixture"]
        XCTAssertTrue(invalid.waitForExistence(timeout:5));invalid.tap()
        let error=app.staticTexts["work-receive-error"]
        XCTAssertTrue(error.waitForExistence(timeout:10),"An invalid package should show a recoverable error")
        let fixture=app.buttons["work-receive-fixture"]
        XCTAssertTrue(fixture.waitForExistence(timeout:5));fixture.tap()
        let preview=app.staticTexts["work-receive-preview-count"]
        XCTAssertTrue(preview.waitForExistence(timeout:10))
        XCTAssertEqual(preview.label,"1 stickers · 1 pages")
        let chooseFile=app.buttons["work-receive-choose-file"]
        XCTAssertTrue(chooseFile.waitForExistence(timeout:5));chooseFile.tap()
        let pickerCancel=app.buttons.matching(NSPredicate(format:"label == %@ AND identifier != %@", "Cancel","work-receive-cancel")).firstMatch
        XCTAssertTrue(pickerCancel.waitForExistence(timeout:10),"The document picker must be cancellable")
        pickerCancel.tap()
        XCTAssertTrue(preview.waitForExistence(timeout:5),"Cancelling must preserve the previously staged package")
        XCTAssertEqual(preview.label,"1 stickers · 1 pages")
        XCTAssertTrue(app.textFields["Notebook name"].exists,"Receive must let the user choose a destination notebook")
        let confirm=app.buttons["work-receive-confirm"]
        XCTAssertTrue(confirm.isEnabled);confirm.tap()
        let status=app.staticTexts["work-receive-status"]
        XCTAssertTrue(status.waitForExistence(timeout:10))
        XCTAssertEqual(status.label,"Received")
        XCTAssertEqual(app.staticTexts["work-receive-receipt-count"].label,"1 stickers · 1 pages")
        let duplicate=app.buttons["work-receive-duplicate-fixture"]
        XCTAssertTrue(duplicate.waitForExistence(timeout:5));duplicate.tap()
        XCTAssertTrue(preview.waitForExistence(timeout:10))
        confirm.tap()
        XCTAssertTrue(status.waitForExistence(timeout:10))
        XCTAssertEqual(status.label,"Already received","Reopening the same package must be idempotent")
        app.buttons["Done"].tap()
        XCTAssertTrue(options.waitForExistence(timeout:5))
    }

    @MainActor
    func testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal() throws {
        let run = UUID().uuidString
        let app = app(run: run, backup: try stickerBackup(includeSource: true))
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        sticker.tap()
        let source = app.buttons["sticker-view-original"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        let initial = source.value as? String
        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 30)))
        let changed = NSPredicate { _, _ in
            source.value as? String != initial
        }
        expectation(for: changed, evaluatedWith: source)
        waitForExpectations(timeout: 5)
        let saved = source.value as? String
        XCTAssertTrue(app.buttons["sticker-format-Original + Sticker"].isSelected)
        XCTAssertFalse(app.navigationBars["Original photo"].exists)
        XCTAssertTrue(app.buttons["sticker-share"].isEnabled)
        dismissStickerDetail(app)
        let restoredHit = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            sticker.exists && sticker.isHittable && !app.buttons["sticker-save"].exists
        }, object: sticker)
        XCTAssertEqual(XCTWaiter.wait(for: [restoredHit], timeout: 8), .completed)
        XCTAssertFalse(app.buttons["sticker-save"].exists, "Detail must dismiss before re-opening")
        guard sticker.isHittable else { XCTFail("Library interaction must recover after close"); return }
        sticker.tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.value as? String, saved)
        captureScreenshot(app, name: "Sticker-composite-reopened")
        dismissStickerDetail(app)
    }

    @MainActor
    func testStickerOriginalPreviewReturnsToSameDrawerWithoutEditing() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup(includeSource: true))
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        sticker.tap()
        let original = app.buttons["sticker-view-original"]
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        if !original.isHittable { app.swipeUp() }
        original.tap()
        XCTAssertTrue(app.navigationBars["Original photo"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Keep photo"].exists)
        app.navigationBars["Original photo"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["sticker-save"].waitForExistence(timeout: 5))
        dismissStickerDetail(app)
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
    }

    @MainActor
    func testEmptyCollectionCanAddExistingStickerWithoutLeavingCategory() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup())
        openLibrary(app, section: "Stickers")
        app.buttons["library-options"].tap()
        app.buttons["library-menu-new-collection"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Cafe")
        app.alerts.buttons["Save"].tap()
        let add = app.buttons["collection-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let candidate = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "collection-add-item-")).firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 5))
        candidate.tap()
        app.buttons["collection-add-confirm"].tap()
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        XCTAssertFalse(add.exists)
        app.buttons["library-category-all"].tap()
        XCTAssertTrue(sticker.exists)
    }

    @MainActor
    func testTrayUsesNamedCollectionWithoutInheritingLibraryRecentFilter() throws {
        let id = UUID()
        let app = app(run: UUID().uuidString, backup: try stickerBackup(collectionID: id))
        openLibrary(app, section: "Stickers")
        app.buttons["library-options"].tap()
        app.buttons["Recently used"].tap()
        XCTAssertTrue(app.staticTexts["No matching stickers"].waitForExistence(timeout: 5))
        tapWriteToday(app)
        tapEditorTool(app,"Choose from stickers")
        let category = app.buttons["tray-category-\(id.uuidString)"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        // Back from the sticker library returns to the source tier without writing.
        XCTAssertTrue(app.buttons["tray-stickers-tab"].waitForExistence(timeout:5))
        XCTAssertFalse(sticker.exists)
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["tray-stickers-tab"].exists)
        app.buttons["journal-back"].tap()
        // Text-only journal entry is now the date route. The existing
        // library filter must still survive the trip through that route.
        XCTAssertTrue(app.scrollViews["calendar-browse-scroll"].firstMatch.waitForExistence(timeout:5))
        openLibrary(app,section:"Stickers")
        XCTAssertTrue(app.buttons["library-options"].waitForExistence(timeout:5))
        XCTAssertEqual(app.buttons["library-options"].value as? String,"Recently used")
        XCTAssertTrue(app.staticTexts["No matching stickers"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testEditorCollectionTapPlacesAndSelectsWithoutDateSelection() throws {
        let app = app(run: UUID().uuidString, backup: try stickerBackup())
        XCTAssertTrue(app.buttons["write-today"].waitForExistence(timeout: 5))
        tapWriteToday(app)
        tapEditorTool(app,"Choose from stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Material-tray")
        sticker.tap()
        XCTAssertFalse(app.buttons["Outline"].exists,"Selection alone must not insert")
        let add = app.buttons["tray-add-selected"]
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertEqual(add.label,"Add selected (1)")
        add.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Placed sticker")).firstMatch.exists)
        tapEditorTool(app, "Precise transform and advanced style")
        XCTAssertTrue(app.buttons["edge-Cream"].waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Sticker-style")
        if !app.buttons["edge-Cream"].isHittable { app.swipeUp() }
        app.buttons["edge-Cream"].tap()
        app.buttons["Cancel"].tap()
        tapEditorTool(app, "Precise transform and advanced style")
        XCTAssertTrue(app.buttons["edge-White"].isSelected)
        app.buttons["edge-Cream"].tap()
        app.buttons["Apply"].tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 5))
        tapEditorTool(app, "Deselect")
        XCTAssertTrue(app.buttons["editor-content-drawer"].isHittable)
    }

    @MainActor
    func testCanvasArtNormalEditorPreviewApplyUndoAndOriginal() throws {
        continueAfterFailure=false
        let run=UUID().uuidString
        var app=self.app(run:run,backup:try stickerBackup())
        tapWriteToday(app)
        let choose=app.buttons["editor-content-drawer"]
        XCTAssertTrue(choose.waitForExistence(timeout:8))
        choose.tap()
        app.buttons["tray-stickers-tab"].tap()
        let sticker=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout:5))
        sticker.tap()
        let add = app.buttons["tray-add-selected"]
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertEqual(add.label,"Add selected (1)")
        add.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout:5))
        tapEditorTool(app,"Art")
        let apply=app.buttons["canvas-art-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout:8))
        func waitReady() {
            let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:apply)
            XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:25),.completed)
        }
        waitReady()
        XCTAssertEqual(app.staticTexts["canvas-art-count"].label,"1 / 1")
        app.buttons["canvas-art-select-all"].tap()
        XCTAssertFalse(apply.isEnabled)
        app.buttons["canvas-art-select-all"].tap()
        app.buttons["canvas-art-Retro Gouache"].tap()
        waitReady()
        captureScreenshot(app,name:"CanvasArt-gouache")
        apply.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:30))
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        captureScreenshot(app,name:"CanvasArt-applied")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        app.buttons["Redo edit"].tap()
        // P0: a persisted Art placement must survive repeated editor entry and cold restart.
        for cycle in 0..<3 {
            XCTAssertTrue(app.buttons["journal-back"].waitForExistence(timeout:5))
            app.buttons["journal-back"].tap()
            tapWriteToday(app)
            XCTAssertEqual(app.state,.runningForeground,"Art journal entry cycle \(cycle)")
            XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,1)
        }
        app.terminate()
        app=self.app(run:run)
        tapWriteToday(app)
        XCTAssertEqual(app.state,.runningForeground,"Persisted Art journal must open after cold restart")
        XCTAssertEqual(app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).count,1)
        // Re-select via stable placement accessibility label, not a coordinate.
        let placed=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed sticker")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout:5));placed.tap()
        // Confirm selection actually completed before accessing its dock.
        XCTAssertTrue(app.buttons["editor-sticker-art"].waitForExistence(timeout:5))
        tapEditorTool(app,"Art")
        app.buttons["canvas-art-Original"].tap()
        waitReady()
        apply.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:15))
        captureScreenshot(app,name:"CanvasArt-restored")
    }

    @MainActor
    func testPaperMultiSelectUsesCurrentCanvasAndArtScope() throws {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString,backup:try stickerBackup())
        tapWriteToday(app)
        let choose=app.buttons["editor-content-drawer"]
        XCTAssertTrue(choose.waitForExistence(timeout:8))
        choose.tap()
        app.buttons["tray-stickers-tab"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-")).firstMatch.tap()
        let add = app.buttons["tray-add-selected"]
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertEqual(add.label,"Add selected (1)")
        add.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout:5))
        let multi=app.buttons["paper-multi-open"]
        XCTAssertTrue(multi.waitForExistence(timeout:5));multi.tap()
        XCTAssertTrue(app.staticTexts["paper-multi-count"].waitForExistence(timeout:5))
        let all=app.buttons["paper-multi-all"],art=app.buttons["paper-multi-art"]
        XCTAssertTrue(art.isEnabled)
        all.tap();XCTAssertFalse(art.isEnabled)
        let thumb=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","paper-multi-thumb-")).firstMatch
        XCTAssertTrue(thumb.waitForExistence(timeout:5));thumb.tap()
        XCTAssertTrue(art.isEnabled)
        art.tap()
        XCTAssertTrue(app.buttons["canvas-art-apply"].waitForExistence(timeout:8))
        XCTAssertEqual(app.staticTexts["canvas-art-count"].label,"1 / 1")
        app.buttons["canvas-art-cancel"].tap()
        XCTAssertTrue(app.buttons["paper-multi-art"].waitForExistence(timeout:5))
        app.buttons["paper-multi-cancel"].tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout:5))
    }

    @MainActor
    func testStickerDetailArtPreviewCancelAndSave() throws {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString,backup:try stickerBackup())
        openLibrary(app,section:"Stickers")
        let stickers=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-"))
        XCTAssertTrue(stickers.firstMatch.waitForExistence(timeout:5))
        stickers.firstMatch.tap()
        let open=app.buttons["sticker-art-open"]
        XCTAssertTrue(open.waitForExistence(timeout:5));open.tap()
        let save=app.buttons["sticker-art-save"]
        XCTAssertTrue(save.waitForExistence(timeout:8))
        let style=app.buttons["sticker-art-Retro Gouache"]
        let preview=app.descendants(matching:.any)["sticker-art-preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout:5))
        let frame=preview.frame
        XCTAssertGreaterThan(frame.height,60)
        func checkArtFrame() {
            let current=preview.frame
            XCTAssertEqual(current.minX,frame.minX,accuracy:1)
            XCTAssertEqual(current.minY,frame.minY,accuracy:1)
            XCTAssertEqual(current.width,frame.width,accuracy:1)
            XCTAssertEqual(current.height,frame.height,accuracy:1)
        }
        XCTAssertTrue(style.waitForExistence(timeout:5));style.tap()
        checkArtFrame()
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:save)
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:25),.completed)
        checkArtFrame()
        captureScreenshot(app,name:"StickerArt-preview")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(open.waitForExistence(timeout:5));open.tap()
        XCTAssertTrue(save.waitForExistence(timeout:8));style.tap()
        let second=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:save)
        XCTAssertEqual(XCTWaiter.wait(for:[second],timeout:25),.completed)
        save.tap()
        XCTAssertTrue(open.waitForExistence(timeout:30))
        XCTAssertFalse(save.exists)
        dismissStickerDetail(app)
        XCTAssertTrue(stickers.firstMatch.waitForExistence(timeout:5))
        XCTAssertEqual(stickers.count,1,"Applying Art must not create a new sticker")
        stickers.firstMatch.tap()
        XCTAssertTrue(open.waitForExistence(timeout:5));open.tap()
        XCTAssertTrue(style.waitForExistence(timeout:5));XCTAssertTrue(style.isSelected)
        let original=app.buttons["sticker-art-Original"]
        XCTAssertTrue(original.waitForExistence(timeout:5));original.tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:save)],timeout:15),.completed)
        save.tap()
        XCTAssertTrue(open.waitForExistence(timeout:20))
    }

    @MainActor
    func testStickerArtV6ColorOnlyAdjustmentAndReset() throws {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString,backup:try stickerBackup())
        openLibrary(app,section:"Stickers")
        let stickers=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","material-"))
        XCTAssertTrue(stickers.firstMatch.waitForExistence(timeout:5))
        stickers.firstMatch.tap()
        let open=app.buttons["sticker-art-open"]
        XCTAssertTrue(open.waitForExistence(timeout:5));open.tap()
        let color=app.buttons["sticker-art-Color only"]
        XCTAssertTrue(color.waitForExistence(timeout:8));color.tap()
        XCTAssertTrue(color.isSelected)
        let adjust=app.buttons["sticker-art-adjust-color"]
        XCTAssertTrue(adjust.waitForExistence(timeout:5));adjust.tap()
        let slider=app.sliders["sticker-art-grade-Brightness"]
        XCTAssertTrue(slider.waitForExistence(timeout:5))
        slider.adjust(toNormalizedSliderPosition:0.75)
        let reset=app.buttons["sticker-art-reset-color"]
        XCTAssertTrue(reset.waitForExistence(timeout:5))
        let save=app.buttons["sticker-art-save"]
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:save)],timeout:30),.completed)
        reset.tap()
        XCTAssertFalse(reset.exists)
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:save)],timeout:30),.completed)
        color.tap()
        XCTAssertTrue(color.isSelected)
        XCTAssertTrue(save.isEnabled,"Re-selecting the current recipe must not invalidate a completed preview")
        captureScreenshot(app,name:"Art-V6-color-only")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(open.waitForExistence(timeout:8))
        XCTAssertFalse(save.exists)
    }

    @MainActor
    func testBlankSecondaryTextDoesNotCreateAStoredObject() {
        let run = UUID().uuidString
        let first = app(run: run)
        tapWriteToday(first)
        let field = first.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("Only note")
        first.buttons["journal-done"].tap()
        first.buttons["Edit journal"].tap()
        tapEditorTool(first,"Write text")
        let extra = first.descendants(matching: .any)["inline-object-text"].firstMatch
        XCTAssertTrue(extra.waitForExistence(timeout: 5))
        first.buttons["Done editing text"].tap()
        XCTAssertFalse(extra.exists)
        first.buttons["journal-done"].tap()
        first.terminate()
        let reopened = app(run: run)
        tapWriteToday(reopened)
        XCTAssertTrue(reopened.descendants(matching: .any)["journal-text"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(reopened.descendants(matching: .any)["inline-object-text"].exists)
        XCTAssertFalse(reopened.descendants(matching:.any)
            .matching(NSPredicate(format:"identifier BEGINSWITH %@","paper-object-")).firstMatch.exists,
                       "An empty secondary editor must not persist an object")
        reopened.buttons["journal-done"].tap()
        XCTAssertTrue(reopened.buttons["Edit journal"].waitForExistence(timeout:5))
        XCTAssertTrue(reopened.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Only note")).firstMatch.waitForExistence(timeout:5))
    }

    @MainActor
    func testAddIndependentTextUndoRedoAndRestart() {
        let run = UUID().uuidString
        let first = app(run: run)
        XCTAssertTrue(first.buttons["write-today"].waitForExistence(timeout: 5))
        tapWriteToday(first)
        let field = first.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("First line of the day")
        XCTAssertEqual(field.value as? String, "First line of the day")
        first.buttons["journal-done"].tap()
        XCTAssertTrue(first.descendants(matching:.any).matching(NSPredicate(format:"label == %@","First line of the day")).firstMatch.waitForExistence(timeout: 5))
        first.buttons["Edit journal"].tap()
        tapEditorTool(first,"Write text")
        let extra = first.descendants(matching: .any)["inline-object-text"].firstMatch
        XCTAssertTrue(extra.waitForExistence(timeout: 5))
        extra.tap(); extra.typeText("Second note")
        XCTAssertEqual(extra.value as? String,"Second note",first.debugDescription)
        first.buttons["Done editing text"].tap()
        let edited=first.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Second note")).firstMatch
        XCTAssertTrue(edited.waitForExistence(timeout:5),first.debugDescription)
        XCTAssertTrue(first.buttons["Undo edit"].waitForExistence(timeout: 5))
        first.buttons["Undo edit"].tap()
        XCTAssertFalse(first.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Second note")).firstMatch.exists)
        XCTAssertTrue(first.buttons["Redo edit"].isEnabled)
        first.buttons["Redo edit"].tap()
        XCTAssertTrue(edited.waitForExistence(timeout:5),first.debugDescription)
        captureScreenshot(first,name:"Independent-text-after-redo")
        first.buttons["journal-done"].tap()
        XCTAssertTrue(first.buttons["Edit journal"].waitForExistence(timeout:5))
        XCTAssertTrue(first.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Second note")).firstMatch.waitForExistence(timeout:5),first.debugDescription)
        first.terminate()
        let reopened = app(run: run)
        openLibrary(reopened, section: "Journals")
        let cover = reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5)); cover.tap()
        enterNotebookEditor(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertEqual(reopened.descendants(matching:.any)["journal-text"].firstMatch.value as? String,"First line of the day")
        reopened.buttons["journal-done"].tap()
        assertNotebookPager(reopened)
        cover.tap()
        enterNotebookEditor(reopened)
        XCTAssertEqual(reopened.descendants(matching:.any)["journal-text"].firstMatch.value as? String,"First line of the day")
        XCTAssertTrue(reopened.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Second note")).firstMatch.waitForExistence(timeout:5),reopened.debugDescription)
        captureScreenshot(reopened,name:"Independent-text-after-cold-reopen")
    }

    @MainActor
    func testTextSpecialistControlsAndEraserEntry() {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let primary=app.descendants(matching:.any)["journal-text"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        primary.tap();primary.typeText("Memory")
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        tapEditorTool(app,"Write text")
        let input=app.descendants(matching:.any)["inline-object-text"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout:5))
        input.tap();input.typeText("Little moments")
        app.buttons["Done editing text"].tap()
        let handle=app.descendants(matching:.any)["text-transform-handle"].firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout:5))
        let dock=app.scrollViews["editor-scroll-dock"].firstMatch
        XCTAssertFalse(dock.buttons["Precise transform and advanced style"].exists)
        XCTAssertFalse(dock.buttons["Precision"].exists)
        XCTAssertFalse(dock.buttons["Duplicate"].exists,"Specialist duplication belongs to the paper handle")
        XCTAssertFalse(dock.buttons["Remove placement"].exists)
        app.buttons["editor-tool-Style"].tap()
        XCTAssertTrue(handle.exists,"Re-selecting the active tab must not exit text editing")
        let tabs=app.scrollViews["editor-text-style-tabs"].firstMatch
        let eraser=app.buttons["text-style-tab-Eraser"].firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout:5))
        for _ in 0..<4 where !eraser.isHittable {tabs.swipeLeft()}
        XCTAssertTrue(eraser.isHittable)
        eraser.tap()
        let canvas=app.descendants(matching:.any)["text-eraser-canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        XCTAssertFalse(handle.exists)
        XCTAssertTrue(app.sliders["Brush size"].isHittable)
        XCTAssertTrue(app.sliders["Brush hardness"].isHittable)
        let backToStyle=app.buttons["editor-tool-Style"].firstMatch
        XCTAssertTrue(backToStyle.isHittable)
        backToStyle.tap()
        XCTAssertTrue(handle.waitForExistence(timeout:5))
        XCTAssertFalse(canvas.exists)
        for _ in 0..<4 where !eraser.isHittable {tabs.swipeLeft()}
        XCTAssertTrue(eraser.isHittable)
        eraser.tap()
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        XCTAssertFalse(handle.exists)
        app.buttons["Done Text eraser"].tap()
        XCTAssertFalse(handle.exists)
        let open=app.buttons["editor-text-open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout:5))
        XCTAssertFalse(dock.buttons["Precise transform and advanced style"].exists)
        XCTAssertFalse(dock.buttons["Precision"].exists)
        XCTAssertTrue(dock.buttons["editor-text-more"].exists)
        open.tap()
        XCTAssertTrue(handle.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Edit text on paper"].exists)
    }

    @MainActor
    func testTextStyleHistoryAndSpecialistCopyDeleteKeepNormalSelection() throws {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let primary=app.descendants(matching:.any)["journal-text"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        primary.tap();primary.typeText("Memory")
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        tapEditorTool(app,"Write text")
        let input=app.descendants(matching:.any)["inline-object-text"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout:5))
        input.tap();input.typeText("Weekend notes")
        app.buttons["Done editing text"].tap()
        let target=app.descendants(matching:.any).matching(NSPredicate(format:"identifier BEGINSWITH %@ AND label == %@","paper-object-","Weekend notes"))
        let original=target.firstMatch
        XCTAssertTrue(original.waitForExistence(timeout:5))
        let copy=app.buttons["text-duplicate-handle"]
        let delete=app.buttons["text-delete-handle"]
        let transform=app.descendants(matching:.any)["text-transform-handle"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout:5))
        XCTAssertTrue(delete.exists)
        XCTAssertTrue(transform.exists)

        let bold=app.buttons["Bold"]
        let italic=app.buttons["Italic"]
        let underline=app.buttons["Underline"]
        let strike=app.buttons["Strike"]
        for chip in [bold,italic,underline,strike] {
            XCTAssertTrue(chip.waitForExistence(timeout:5))
            chip.tap()
            XCTAssertTrue(chip.isSelected)
        }
        let opacity=app.sliders["Opacity"]
        let styleControls=app.scrollViews["editor-text-style-controls"].firstMatch
        for _ in 0..<2 where !opacity.isHittable {styleControls.swipeUp()}
        XCTAssertTrue(opacity.isHittable)
        let before=opacity.value as? String
        opacity.adjust(toNormalizedSliderPosition:0.45)
        // As in the brightness regression, record the committed slider
        // value after release, never an intermediate accessibility sample.
        var mostRecent:String?
        var since=ProcessInfo.processInfo.systemUptime
        let settled=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            guard let sample=opacity.value as? String,sample != before else {mostRecent=nil;return false}
            let now=ProcessInfo.processInfo.systemUptime
            if sample != mostRecent {mostRecent=sample;since=now;return false}
            return now-since >= 0.35
        },object:opacity)
        XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:5),.completed)
        let after=opacity.value as? String
        XCTAssertNotEqual(before,after)
        XCTAssertEqual(after,mostRecent)
        app.buttons["Undo edit"].tap()
        let undone=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",try XCTUnwrap(before)),object:opacity)
        XCTAssertEqual(XCTWaiter.wait(for:[undone],timeout:5),.completed)
        XCTAssertEqual(opacity.value as? String,before)
        app.buttons["Redo edit"].tap()
        let redone=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",try XCTUnwrap(after)),object:opacity)
        XCTAssertEqual(XCTWaiter.wait(for:[redone],timeout:5),.completed)
        XCTAssertEqual(opacity.value as? String,after)
        let background=app.buttons["text-style-tab-Background"]
        let tabs=app.scrollViews["editor-text-style-tabs"].firstMatch
        for _ in 0..<3 where !background.isHittable {tabs.swipeLeft()}
        background.tap()
        let textTab=app.buttons["text-style-tab-Text"]
        for _ in 0..<3 where !textTab.isHittable {tabs.swipeRight()}
        textTab.tap()
        for _ in 0..<2 where !opacity.isHittable {styleControls.swipeUp()}
        XCTAssertEqual(opacity.value as? String,after)

        copy.tap()
        XCTAssertEqual(target.count,2)
        app.buttons["Undo edit"].tap()
        XCTAssertEqual(target.count,1)
        XCTAssertTrue(copy.exists)
        app.buttons["Redo edit"].tap()
        XCTAssertEqual(target.count,2)
        // Redo replaces the selected object. The copy and original have
        // identically labelled controls, so wait for one settled hit target.
        let handles=app.buttons.matching(identifier:"text-delete-handle")
        var lastDeleteFrame=CGRect.null
        let readyToDelete=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            guard handles.count==1,delete.isHittable else {lastDeleteFrame = .null;return false}
            let frame=delete.frame
            defer {lastDeleteFrame=frame}
            return !frame.isEmpty && !frame.isInfinite && frame==lastDeleteFrame
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[readyToDelete],timeout:5),.completed)
        delete.tap()
        let removed=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            target.count==1 && !transform.exists
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[removed],timeout:5),.completed)
        XCTAssertEqual(target.count,1)
        XCTAssertFalse(transform.exists)
        app.buttons["Undo edit"].tap()
        XCTAssertEqual(target.count,2)
        XCTAssertFalse(copy.exists)
        original.tap()
        let open=app.buttons["editor-text-open"]
        XCTAssertTrue(open.waitForExistence(timeout:5))
        XCTAssertFalse(transform.exists)
        original.tap()
        let deselected=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:open)
        XCTAssertEqual(XCTWaiter.wait(for:[deselected],timeout:2),.completed,
                       "A second physical tap on the same text must close the normal selection tools")
    }

    @MainActor
    func testPrimaryTextSpecialistUsesSameCancelableInput() {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let primary=app.descendants(matching:.any)["journal-text"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        primary.tap();primary.typeText("Original")
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        primary.doubleTap()
        let input=app.descendants(matching:.any)["inline-object-text"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout:5))
        input.tap();input.typeText(" added")
        let cancel=app.buttons["Cancel text input"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout:5))
        cancel.tap()
        XCTAssertFalse(input.exists)
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        XCTAssertTrue(primary.label=="Original" || (primary.value as? String)=="Original",primary.debugDescription)
        XCTAssertFalse(app.buttons["Precise transform and advanced style"].exists)
    }

    @MainActor
    func testTextMenusRememberSelectionAndKeyboardDoesNotResizePaper() {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let primary=app.descendants(matching:.any)["journal-text"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        primary.tap();primary.typeText("Memory")
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        let canvas=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        let width=canvas.frame.width
        let entry=app.buttons["editor-add-text"]
        XCTAssertTrue(entry.isHittable);entry.tap()
        let input=app.descendants(matching:.any)["inline-object-text"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout:5));XCTAssertTrue(input.isHittable)
        XCTAssertEqual(canvas.frame.width,width,accuracy:2)
        input.typeText("Little moments\nSunday")
        XCTAssertEqual(input.value as? String,"Little moments\nSunday")
        app.buttons["Done editing text"].tap()
        let tabs=app.scrollViews["editor-text-style-tabs"].firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout:5))
        for name in ["Text","Outline","Shadow","Glow","Background","Align"] {
            let button=app.buttons["text-style-tab-"+name].firstMatch
            for _ in 0..<4 where !button.isHittable {tabs.swipeLeft()}
            XCTAssertTrue(button.isHittable,name);button.tap()
            XCTAssertEqual(canvas.frame.width,width,accuracy:2,name)
        }
        let font=app.buttons["editor-tool-Font"]
        XCTAssertTrue(font.isHittable);font.tap()
        XCTAssertTrue(app.buttons["editor-device-fonts"].waitForExistence(timeout:5))
        XCTAssertEqual(canvas.frame.width,width,accuracy:2)
        let edit=app.buttons["Edit text on paper"]
        XCTAssertTrue(edit.isHittable);edit.tap()
        XCTAssertTrue(input.waitForExistence(timeout:5))
        XCTAssertEqual(input.value as? String,"Little moments\nSunday")
        app.buttons["Cancel text input"].tap()
        XCTAssertTrue(app.buttons["editor-device-fonts"].waitForExistence(timeout:5),"Return to last valid menu")
        let preset=app.buttons["editor-tool-Text presets"]
        XCTAssertTrue(preset.isHittable);preset.tap()
        XCTAssertTrue(app.buttons["Plain"].waitForExistence(timeout:5))
        XCTAssertEqual(canvas.frame.width,width,accuracy:2)
        app.buttons["Done Text presets"].tap()
        XCTAssertEqual(canvas.frame.width,width,accuracy:2)
        let open=app.buttons["editor-text-open"]
        XCTAssertTrue(open.waitForExistence(timeout:5));open.tap()
        XCTAssertTrue(app.buttons["Plain"].waitForExistence(timeout:5))
        captureScreenshot(app,name:"A02-A03-text-menu-restoration")
    }

    @MainActor
    func testTextPaperColorSamplingDoesNotShiftCanvas() throws {
        continueAfterFailure=false
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let primary=app.descendants(matching:.any)["journal-text"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout:5))
        primary.tap();primary.typeText("Memory")
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        tapEditorTool(app,"Write text")
        let input=app.descendants(matching:.any)["inline-object-text"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout:5))
        input.tap();input.typeText("Color study")
        app.buttons["Done editing text"].tap()
        let palette=app.scrollViews["text-paper-color-swatches"].firstMatch
        let picker=app.buttons["text-paper-color-picker"].firstMatch
        XCTAssertTrue(palette.waitForExistence(timeout:5))
        for _ in 0..<8 where !picker.isHittable {palette.swipeLeft()}
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        let area=app.descendants(matching:.any)["text-paper-color-sampling-area"].firstMatch
        let apply=app.buttons["text-paper-color-apply"].firstMatch
        XCTAssertTrue(area.waitForExistence(timeout:5))
        XCTAssertFalse(apply.isEnabled)
        let before=area.frame
        area.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
        XCTAssertTrue(apply.isEnabled)
        let after=area.frame
        XCTAssertEqual(before.midX,after.midX,accuracy:1)
        XCTAssertEqual(before.midY,after.midY,accuracy:1)
        XCTAssertEqual(before.width,after.width,accuracy:1)
        XCTAssertEqual(before.height,after.height,accuracy:1)
        captureScreenshot(app,name:"Text-paper-color-sampling-stable")
        apply.tap()
        XCTAssertTrue(app.buttons["Edit text on paper"].waitForExistence(timeout:5))

        let custom = palette.buttons["Custom color"].firstMatch
        let hex = app.textFields["editor-custom-color-hex"].firstMatch
        func openCustomColor() {
            if !custom.isHittable { palette.swipeRight() }
            XCTAssertTrue(custom.isHittable)
            custom.tap()
            XCTAssertTrue(hex.waitForExistence(timeout: 5))
        }
        func enterHex(_ value: String) throws {
            let old = try XCTUnwrap(hex.value as? String)
            hex.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            hex.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + value)
            XCTAssertEqual(hex.value as? String, value)
        }
        openCustomColor()
        try enterHex("#12AB34")
        app.buttons["Apply"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit text on paper"].waitForExistence(timeout: 5))
        openCustomColor()
        XCTAssertEqual(hex.value as? String, "#12AB34")
        try enterHex("#654321")
        app.buttons["Set"].firstMatch.tap()
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit text on paper"].waitForExistence(timeout: 5))
        openCustomColor()
        XCTAssertEqual(hex.value as? String, "#12AB34")
        app.buttons["Cancel"].firstMatch.tap()
    }

    @MainActor
    func testIndependentTextEditsOnPaperAndUndoRestoresOriginal() throws {
        continueAfterFailure = false
        let run = UUID().uuidString
        let app = app(run: run)
        tapWriteToday(app)
        let primary = app.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        primary.tap(); primary.typeText("First line")
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        tapEditorTool(app,"Write text")
        let extra = app.descendants(matching: .any)["inline-object-text"].firstMatch
        XCTAssertTrue(extra.waitForExistence(timeout: 5))
        extra.tap(); extra.typeText("Second")
        app.buttons["Done editing text"].tap()
        let edit = app.buttons["Edit text on paper"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
        let inline = app.descendants(matching: .any)["inline-object-text"].firstMatch
        XCTAssertTrue(inline.waitForExistence(timeout: 5))
        inline.tap()
        inline.typeText(" updated")
        let edited = try XCTUnwrap(inline.value as? String)
        XCTAssertTrue(edited.contains("updated"),"Independent editor dropped or reordered keyboard input: \(String(reflecting: edited))")
        app.buttons["Done editing text"].tap()
        XCTAssertFalse(inline.exists)
        app.buttons["Undo edit"].tap()
        app.buttons["journal-done"].tap()
        XCTAssertTrue(app.staticTexts["Second"].waitForExistence(timeout: 5))
        app.buttons["Edit journal"].tap()
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Second")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5)); item.doubleTap()
        XCTAssertTrue(inline.waitForExistence(timeout: 5))
        inline.tap(); inline.typeText(" again")
        let final = try XCTUnwrap(inline.value as? String)
        app.buttons["journal-done"].tap()
        app.terminate()
        let restored = self.app(run: run)
        openLibrary(restored, section: "Journals")
        restored.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch.tap()
        enterNotebookEditor(restored)
        XCTAssertTrue(restored.buttons["journal-done"].waitForExistence(timeout: 5))
        restored.buttons["journal-done"].tap()
        assertNotebookPager(restored)
        restored.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch.tap()
        enterNotebookEditor(restored)
        XCTAssertTrue(restored.descendants(matching:.any).matching(NSPredicate(format:"label == %@",final)).firstMatch.waitForExistence(timeout:5))
    }

    @MainActor
    func testCollectionSearchRenameAndReuseToday() throws {
        continueAfterFailure = false
        let app = app(run: UUID().uuidString, backup: try stickerBackup())
        openLibrary(app, section: "Stickers")
        let sticker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sticker from ")).firstMatch
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        sticker.tap()
        app.buttons["sticker-actions"].tap()
        app.buttons["Rename"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("Coffee")
        app.alerts.buttons["Save"].tap()
        let renamed = app.staticTexts["sticker-detail-name"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        XCTAssertEqual(renamed.label, "Coffee")
        dismissStickerDetail(app)
        let options = app.buttons["library-options"]
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["library-search"].exists)
        XCTAssertFalse(app.segmentedControls["Library filter"].exists)
        options.tap()
        let recent = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "library-filter-recent", "Recently used")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 5), "The actual options menu must appear")
        recent.tap()
        XCTAssertTrue(app.staticTexts["No matching stickers"].waitForExistence(timeout: 5))
        options.tap()
        let all = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "library-filter-all", "All stickers")).firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        all.tap()
        XCTAssertTrue(sticker.waitForExistence(timeout: 5))
        options.tap()
        app.buttons["Select stickers"].tap()
        XCTAssertTrue(app.buttons["Remove selected (0)"].waitForExistence(timeout: 5))
        options.tap()
        app.buttons["Cancel selection"].tap()
        XCTAssertFalse(app.buttons["Remove selected (0)"].exists)
        app.buttons["library-search-direct"].tap()
        let search = app.textFields["library-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("Coffee")
        XCTAssertTrue(sticker.exists)
        app.buttons["Close sticker search"].tap()
        XCTAssertFalse(search.exists)
        captureScreenshot(app, name: "Sticker-library-minimal")
        sticker.tap()
        app.buttons["sticker-actions"].tap()
        app.buttons["Place in today"].tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Placed sticker")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 5), "A committed item must remain selected after route transition")
        app.buttons["Undo edit"].tap()
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Placed sticker")).firstMatch.exists)
        app.buttons["Redo edit"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Placed sticker")).firstMatch.exists)
    }

    @MainActor
    func testPaperChoiceCommitsUndoAndRestart() throws {
        continueAfterFailure = false
        let run = UUID().uuidString
        let app = app(run: run)
        tapWriteToday(app)
        tapEditorTool(app, "Write text")
        let field = app.descendants(matching: .any)["inline-object-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout:5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Write text must focus the keyboard")
        field.typeText("Paper test")
        let delivered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Paper test"), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [delivered], timeout: 8), .completed)
        app.buttons["journal-done"].tap()
        app.buttons["Edit journal"].tap()
        r4OpenPaper(app)
        XCTAssertFalse(app.buttons["paper-Rough paper"].exists)
        XCTAssertFalse(app.buttons["paper-Fine paper"].exists)
        let forest=app.buttons["paper-background-Forest"]
        XCTAssertTrue(forest.waitForExistence(timeout:5))
        forest.tap()
        XCTAssertTrue(forest.isSelected)
        XCTAssertFalse(app.buttons["page-style-apply"].exists)
        XCTAssertFalse(app.buttons["page-style-cancel"].exists)
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        app.buttons["Undo edit"].tap()
        r4OpenPaper(app)
        XCTAssertFalse(forest.isSelected)
        app.buttons["Redo edit"].tap()
        app.buttons["journal-done"].tap()
        app.terminate()
        let reopened=self.app(run:run)
        tapWriteToday(reopened)
        r4OpenPaper(reopened)
        let restored=reopened.buttons["paper-background-Forest"]
        XCTAssertTrue(restored.waitForExistence(timeout:5))
        XCTAssertTrue(restored.isSelected)
        reopened.buttons["paper-section-Color"].tap()
        XCTAssertTrue(reopened.textFields["paper-custom-hex"].waitForExistence(timeout:5))
        reopened.buttons["paper-section-All"].tap()
        XCTAssertTrue(restored.waitForExistence(timeout:5))
        XCTAssertTrue(restored.isSelected,"Switching filters must not modify the paper")
    }

    @MainActor
    func testExistingJournalOpensEditableAndKeepsZoomThroughOriginalPhoto() throws {
        continueAfterFailure = false
        let app = app(run: UUID().uuidString, backup: try photoBackup())
        openLibrary(app, section: "Journals")
        let cover = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Actual-paper-cover")
        cover.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["editor-content-drawer"].exists)
        let fit = app.buttons["Fit all content"]
        XCTAssertTrue(fit.waitForExistence(timeout: 5))
        app.buttons["Zoom out canvas"].tap()
        XCTAssertEqual(fit.value as? String, "74%")
        fit.tap()
        let scale = try XCTUnwrap(fit.value as? String)
        let original = app.buttons["Reopen original photo"]
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        original.tap()
        XCTAssertTrue(app.buttons["photo-keep"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["journal-back"].exists, "Hidden paper navigation must not be exposed")
        XCTAssertFalse(app.buttons["journal-done"].exists)
        XCTAssertFalse(app.buttons["editor-content-drawer"].exists)
        XCTAssertTrue(app.buttons["photo-back"].isHittable)
        app.buttons["photo-back"].tap()
        XCTAssertTrue(fit.waitForExistence(timeout: 5))
        XCTAssertEqual(fit.value as? String, scale)
        XCTAssertTrue(app.buttons["journal-done"].exists)
        captureScreenshot(app, name: "Existing-journal-fit-and-source-return")
        original.tap()
        XCTAssertTrue(app.buttons["photo-keep"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["journal-back"].exists, "Hidden paper navigation must not be exposed")
        XCTAssertFalse(app.buttons["journal-done"].exists)
        XCTAssertFalse(app.buttons["editor-content-drawer"].exists)
        XCTAssertTrue(app.buttons["photo-back"].isHittable)
        app.buttons["photo-back"].tap()
        XCTAssertTrue(fit.waitForExistence(timeout: 5))
        XCTAssertEqual(fit.value as? String, scale)
    }

    @MainActor
    func testDensePhotoJournalOpensEditorWithBoundedPreviewResolution() throws {
        let app=XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"]=UUID().uuidString
        app.launchEnvironment["MOMENTS_UI_DENSE_PHOTOS"]="1"
        app.launch()
        enterOriginalHome(app)
        tapWriteToday(app)
        let photos=app.descendants(matching:.any).matching(NSPredicate(format:"label == %@","Placed photo"))
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout:8),"The real seeded page must retain its photo objects: "+app.debugDescription)
        let viewport=app.scrollViews["paper-viewport"].firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout:5))
        var seen=Set<String>()
        for _ in 0..<12 {
            seen.formUnion(photos.allElementsBoundByIndex.map(\.identifier).filter{$0.hasPrefix("paper-object-")})
            if seen.count>=12 {break}
            viewport.swipeUp()
        }
        XCTAssertEqual(seen.count,12,"All 12 distinct persisted photo layers must be reachable on the canvas")
        for _ in 0..<12 {
            if let visible=photos.allElementsBoundByIndex.first(where:{$0.isHittable}) {
                visible.tap()
                break
            }
            viewport.swipeDown()
        }
        XCTAssertTrue(app.buttons["Shape"].waitForExistence(timeout:5),"Selecting a photo must open its editor inspector")
        captureScreenshot(app, name: "Dense-journal-editor-open")
    }

    @MainActor
    func testV3PhotoShapeInspectorAndOnPaperCrop() throws {
        let app = app(run: UUID().uuidString, backup: try photoBackup())
        openLibrary(app, section:"Journals")
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "cover-")).firstMatch.tap()
        enterNotebookEditor(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        let initialPaper = app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        if !initialPaper.exists {
            app.buttons["studio-page-menu"].tap()
            let fit = app.buttons["studio-fit-legacy-paper"]
            XCTAssertTrue(fit.waitForExistence(timeout:5))
            fit.tap()
            let legacy=app.alerts["Adapt legacy paper?"]
            XCTAssertTrue(legacy.waitForExistence(timeout:5))
            legacy.buttons["Fit to notebook"].tap()
        }
        let placed = app.descendants(matching:.any).matching(NSPredicate(format:"label == %@", "Placed photo")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout:5))
        if !app.buttons["Shape"].exists { placed.tap() }
        let workspacePaper = app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(workspacePaper.waitForExistence(timeout:5),"Explicit fixed-paper adaptation must succeed")
        let initialPaperWidth = workspacePaper.frame.width
        app.buttons["Shape"].tap()
        let circle = app.buttons["editor-sample-Circle"]
        XCTAssertTrue(circle.waitForExistence(timeout:5))
        let secondaryWidth=workspacePaper.frame.width
        circle.tap()
        XCTAssertTrue(circle.isSelected)
        if initialPaperWidth > 0 { XCTAssertEqual(workspacePaper.frame.width,secondaryWidth,accuracy:1) }
        let original = app.buttons["editor-sample-Original"]
        original.tap()
        XCTAssertTrue(app.sliders["Corners"].exists)
        app.sliders["Corners"].adjust(toNormalizedSliderPosition:0.6)
        app.buttons["Close Shape"].tap()
        // Wait for the actual closing transition, not a fixed delay. Still
        // require the pre-drawer paper width before measuring the crop target.
        let restoredPaper = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                workspacePaper.exists && abs(workspacePaper.frame.width - initialPaperWidth) <= 1
            },
            object: workspacePaper
        )
        XCTAssertGreaterThan(initialPaperWidth, 0)
        XCTAssertEqual(XCTWaiter.wait(for: [restoredPaper], timeout: 5), .completed)
        XCTAssertEqual(workspacePaper.frame.width, initialPaperWidth, accuracy: 1)
        let beforeCrop = placed.frame
        app.buttons["Crop photo"].tap()
        let cropSurface = app.descendants(matching:.any)["editor-crop-surface"].firstMatch
        XCTAssertTrue(cropSurface.waitForExistence(timeout:5))
        if initialPaperWidth > 0 { XCTAssertEqual(workspacePaper.frame.width,secondaryWidth,accuracy:1) }
        XCTAssertLessThanOrEqual(cropSurface.frame.width,beforeCrop.width/0.88+2,
                                "Crop must use the existing photo's scale")
        // Original recording repeatedly dragged the crop boundary. Exercise
        // alternating direction and remounts, not only a preset button.
        let corner=app.descendants(matching:.any)["crop-resize-topLeft"].firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout:5))
        for index in 0..<8 {
            XCTAssertTrue(corner.exists && corner.isHittable)
            let start=corner.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
            let shift:CGFloat=index.isMultiple(of:2) ? 8:-6
            start.press(forDuration:0.06,thenDragTo:start.withOffset(CGVector(dx:shift,dy:shift)))
            XCTAssertEqual(app.state,.runningForeground)
            XCTAssertTrue(cropSurface.exists)
            XCTAssertEqual(workspacePaper.frame.width,secondaryWidth,accuracy:1)
        }
        app.buttons["1:1"].tap()
        XCTAssertTrue(cropSurface.exists,"Ordinary crop commits without closing its tools")
        app.buttons["Close Crop"].tap()
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        XCTAssertTrue(app.buttons["Shape"].waitForExistence(timeout:5))
        captureScreenshot(app,name:"Editor-v3-photo-shape")
    }

    @MainActor
    func testR6GlobalGradePersistsAndUndoDoesNotResizePaper() throws {
        let run=UUID().uuidString
        let app=app(run:run)
        tapWriteToday(app)
        let paper=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout:5))
        let width=paper.frame.width
        XCTAssertGreaterThan(width,0)
        app.buttons["editor-page-style"].tap()
        let adjust=app.buttons["page-style-Adjust"]
        XCTAssertTrue(adjust.waitForExistence(timeout:5))
        adjust.tap()
        let secondaryWidth=paper.frame.width
        let slider=app.sliders["Brightness"]
        XCTAssertTrue(slider.waitForExistence(timeout:5))
        XCTAssertTrue(slider.isHittable,"The whole adjustment control must be reachable within the bounded drawer")
        let original=slider.value as? String
        slider.adjust(toNormalizedSliderPosition:0.75)
        let changedValue=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value != %@",original ?? "0.00"),object:slider)
        XCTAssertEqual(XCTWaiter.wait(for:[changedValue],timeout:5),.completed)
        var mostRecent: String?
        var since = ProcessInfo.processInfo.systemUptime
        let settled = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            guard let sample=slider.value as? String,sample != original,Double(sample)?.isFinite==true else{return false}
            let now=ProcessInfo.processInfo.systemUptime
            if sample != mostRecent {mostRecent=sample;since=now;return false}
            return now-since>=0.35
        },object:slider)
        XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:5),.completed,"Brightness must settle at a non-default value after release")
        let changed=slider.value as? String
        XCTAssertNotEqual(changed,original)
        XCTAssertEqual(changed,mostRecent,"Brightness must still equal the value settled after release")
        XCTAssertEqual(paper.frame.width,secondaryWidth,accuracy:1)
        app.buttons["Close Style"].tap()
        // XCUI can snapshot the paper while the drawer close animation is still
        // presenting. Require the original width after it settles, with the same tolerance.
        let restoredPaperWidth = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in paper.exists && abs(paper.frame.width - width) <= 1 },
            object: paper
        )
        XCTAssertEqual(XCTWaiter.wait(for: [restoredPaperWidth], timeout: 5), .completed)
        XCTAssertEqual(paper.frame.width,width,accuracy:1)
        func checkBrightness(_ expected:String?,phase:String) {
            app.buttons["editor-page-style"].tap()
            let adjustments=app.buttons["page-style-Adjust"]
            XCTAssertTrue(adjustments.waitForExistence(timeout:5),phase)
            adjustments.tap()
            let current=app.sliders["Brightness"]
            XCTAssertTrue(current.waitForExistence(timeout:5),phase)
            XCTAssertEqual(current.value as? String,expected,phase)
            app.buttons["Close Style"].tap()
        }
        checkBrightness(changed,phase:"Close must preserve the exact final brightness")
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        app.buttons["Undo edit"].tap()
        checkBrightness(original,phase:"One undo must restore the original brightness")
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        app.buttons["Redo edit"].tap()
        checkBrightness(changed,phase:"Redo must restore the exact final brightness")
        app.buttons["journal-done"].tap()
        app.terminate()
        let reopened=self.app(run:run)
        tapWriteToday(reopened)
        reopened.buttons["editor-page-style"].tap()
        let nextAdjust=reopened.buttons["page-style-Adjust"]
        XCTAssertTrue(nextAdjust.waitForExistence(timeout:5))
        nextAdjust.tap()
        let nextSlider=reopened.sliders["Brightness"]
        XCTAssertTrue(nextSlider.waitForExistence(timeout:5))
        XCTAssertEqual(nextSlider.value as? String,changed)
    }

    @MainActor
    func testR6FixedWorkspaceAcrossEmptyFrameAndShapePanel() throws {
        let app=app(run:UUID().uuidString)
        tapWriteToday(app)
        let paper=app.descendants(matching:.any)["fixed-paper-canvas"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout:5))
        let initial=paper.frame
        XCTAssertGreaterThan(initial.width,0)
        app.buttons["editor-content-drawer"].tap()
        let empty=app.buttons["Empty frame"]
        XCTAssertTrue(empty.waitForExistence(timeout:5))
        empty.tap()
        let shape=app.buttons["Shape"]
        XCTAssertTrue(shape.waitForExistence(timeout:5))
        // Ten opens and ten closes exercise the approved 20-transition contract.
        var secondary: CGRect?
        for _ in 0..<10 {
            if !app.buttons["Close Shape"].exists {shape.tap()}
            let close=app.buttons["Close Shape"]
            XCTAssertTrue(close.waitForExistence(timeout:5))
            if let secondary { XCTAssertEqual(paper.frame.width,secondary.width,accuracy:1); XCTAssertEqual(paper.frame.height,secondary.height,accuracy:1) }
            else { secondary=paper.frame }
            XCTAssertGreaterThan(paper.frame.width,0)
            close.tap()
            let settled=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
                // Both dimensions must belong to the same accessibility snapshot.
                let frame=paper.frame
                return !frame.isEmpty && abs(frame.width-initial.width)<=1 && abs(frame.height-initial.height)<=1
            },object:paper)
            XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:3),.completed,"Closed panel must settle at the exact primary fit")
            XCTAssertEqual(paper.frame.width,initial.width,accuracy:1)
            XCTAssertEqual(paper.frame.height,initial.height,accuracy:1)
        }
        XCTAssertTrue(app.buttons["Replace photo"].exists)
        captureScreenshot(app,name:"R6-fixed-workspace-empty-frame")
    }

    @MainActor
    func testPhotoReaderPreviewAndStyleCancelPreserveOriginal() throws {
        continueAfterFailure = false
        let run = UUID().uuidString
        let fixture=try mixedJournalBackup()
        let app=app(run:run,backup:fixture.data)
        tapWriteToday(app)
        app.buttons["journal-done"].tap()
        let view=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","reader-photo-")).firstMatch
        XCTAssertTrue(view.waitForExistence(timeout:5));view.tap()
        XCTAssertTrue(app.navigationBars["Original photo"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Keep photo"].exists)
        app.navigationBars["Original photo"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Edit journal"].waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Reader-photo")
        app.buttons["Edit journal"].tap()
        let placed = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Placed photo")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout: 5)); placed.tap()
        XCTAssertTrue(app.buttons["Shape"].waitForExistence(timeout: 5))
        captureScreenshot(app, name: "Editor-photo-selected")
        tapEditorTool(app, "Precise transform and advanced style")
        XCTAssertTrue(app.descendants(matching: .any)["object-style-preview"].firstMatch.waitForExistence(timeout: 5))
        let crop = app.sliders["Crop width"]
        XCTAssertTrue(crop.waitForExistence(timeout: 5))
        XCTAssertEqual(crop.value as? String, "100%", "Original full-width crop")
        crop.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertNotEqual(crop.value as? String, "100%", "The proposed crop must actually change")
        captureScreenshot(app, name: "Photo-style")
        app.buttons["Cancel"].tap()
        let dismissed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:crop)
        XCTAssertEqual(XCTWaiter.wait(for:[dismissed],timeout:5),.completed,
                       "Cancel must dismiss the proposed crop before reopening")
        tapEditorTool(app, "Precise transform and advanced style")
        XCTAssertTrue(crop.waitForExistence(timeout: 5),"The style editor must reopen after Cancel")
        XCTAssertEqual(crop.value as? String, "100%", "Cancel must restore full crop width")
        app.buttons["Cancel"].tap()
        app.buttons["journal-done"].tap()
        app.terminate()
        let reopened = self.app(run: run)
        openLibrary(reopened, section: "Journals")
        reopened.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cover-")).firstMatch.tap()
        enterNotebookEditor(reopened)
        XCTAssertTrue(reopened.buttons["journal-done"].waitForExistence(timeout: 5))
        let photos=r4MediaIDs(reopened,label:"Placed photo")
        XCTAssertEqual(photos.count,1)
        reopened.buttons["journal-done"].tap()
        assertNotebookPager(reopened)
        reopened.buttons["cover-"+fixture.day].tap()
        enterNotebookEditor(reopened)
        XCTAssertEqual(r4MediaIDs(reopened,label:"Placed photo"),photos)
    }

    @MainActor
    func testCustomNotebookCreatePageBrowseAndReopen() {
        let run = UUID().uuidString
        let app = app(run: run)
        continueAfterFailure = false
        let create = app.buttons["notebook-create"]
        let browse = app.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout: 5))
        func createVisible() -> Bool {
            guard create.exists else { return false }
            let frame = create.frame
            let navTop = app.buttons["write-today"].frame.minY
            return !frame.isEmpty && browse.frame.insetBy(dx: -1, dy: -1).contains(frame) && frame.maxY <= navTop && create.isHittable
        }
        for _ in 0..<6 where !createVisible() {
            let start = browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        XCTAssertTrue(createVisible(), "Create notebook must be fully visible above the tab bar")
        create.tap()
        let name = app.textFields["notebook-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["notebook-ratio-9:16"].isSelected)
        name.tap(); name.typeText("Coffee days")
        let named = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Coffee days"), object: name)
        XCTAssertEqual(XCTWaiter.wait(for: [named], timeout: 8), .completed, "Full notebook name must be delivered")
        let confirmCreate=app.buttons["notebook-create-confirm"]
        XCTAssertTrue(confirmCreate.waitForExistence(timeout:5))
        XCTAssertTrue(confirmCreate.isHittable)
        confirmCreate.tap()
        let field = app.descendants(matching: .any)["journal-text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue((field.placeholderValue ?? "").isEmpty, "A new notebook page must be visually blank")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout:5),
                      "Tapping the blank new notebook page must focus its editor")
        field.typeText("Espresso")
        let typed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@", "Espresso"),object:field)
        XCTAssertEqual(XCTWaiter.wait(for:[typed],timeout:5),.completed)
        app.buttons["journal-done"].tap()
        let add = app.buttons["notebook-new-page"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        for entry in ["album","camera","blank","make-sticker"] {
            XCTAssertTrue(app.buttons["creation-"+entry].waitForExistence(timeout:8))
        }
        XCTAssertFalse(app.buttons["creation-journal"].exists)
        XCTAssertTrue(app.descendants(matching:.any)["creation-center-tabs"].firstMatch.exists)
        let time=app.segmentedControls.buttons["Time"]
        XCTAssertTrue(time.waitForExistence(timeout:8))
        time.tap()
        let template=app.buttons["creation-template-time-nine"]
        XCTAssertTrue(template.waitForExistence(timeout:5));template.tap()
        XCTAssertTrue(app.buttons["creation-empty-template"].waitForExistence(timeout:5))
        app.buttons["import-back"].tap()
        XCTAssertTrue(template.waitForExistence(timeout:5))
        let blankChoice=app.buttons["creation-blank"]
        XCTAssertTrue(blankChoice.waitForExistence(timeout:5));blankChoice.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:5))
        let leave=app.buttons["journal-back"]
        if leave.exists {
            leave.tap()
            XCTAssertTrue(app.buttons["notebook-page-jump"].waitForExistence(timeout:5))
            XCTAssertTrue(app.buttons["notebook-page-jump"].label.contains("/ 1"))
        } else {
            XCTFail("The blank editor must expose a back action")
        }
        let options=app.buttons["Notebook options"]
        XCTAssertTrue(options.waitForExistence(timeout:5));options.tap()
        let blank=app.buttons["New blank page"]
        XCTAssertTrue(blank.waitForExistence(timeout:5));blank.tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching:.any)["paper-missing-media"].exists,
                       "A newly created blank page must not render a missing-media placeholder")
        captureScreenshot(app,name:"New-notebook-page-empty")
        app.buttons["journal-done"].tap()
        app.buttons["Page layout"].tap()
        app.buttons["3 columns"].tap()
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "notebook-grid-"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(tiles.count, 2)
        app.buttons["notebook-page-jump"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("1")
        let firstPage = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "notebook-jump-", "Page 1")).firstMatch
        XCTAssertTrue(firstPage.waitForExistence(timeout: 5))
        XCTAssertTrue(firstPage.isHittable)
        let pageKey = String(firstPage.identifier.dropFirst("notebook-jump-".count))
        firstPage.tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !firstPage.exists }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 8), .completed, "Page selection must dismiss jump sheet")
        XCTAssertTrue(app.buttons["cover-" + pageKey].waitForExistence(timeout: 8), "Must return to selected page")
        app.terminate()
        let reopened = self.app(run: run)
        let parts = pageKey.split(separator: ":")
        XCTAssertEqual(parts.count, 3)
        let bookID = try? XCTUnwrap(UUID(uuidString: String(parts[1])))
        guard let bookID else { XCTFail("Invalid persisted notebook identity"); return }
        let book = reopened.buttons["notebook-" + bookID.uuidString]
        let reopenedBrowse = reopened.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(reopenedBrowse.waitForExistence(timeout: 5), "Reopen must reach Journal, not storage error")
        func bookVisible() -> Bool {
            guard book.exists else { return false }
            let frame = book.frame
            return !frame.isEmpty && reopenedBrowse.frame.insetBy(dx: -1, dy: -1).contains(frame)
                && frame.maxY <= reopened.buttons["write-today"].frame.minY && book.isHittable
        }
        for _ in 0..<6 where !bookVisible() {
            let start = reopenedBrowse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: reopenedBrowse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(book.waitForExistence(timeout: 5), "Created notebook ID must survive restart")
        XCTAssertTrue(bookVisible(), "Saved notebook must be reachable in Journal")
        XCTAssertEqual(book.label, "Coffee days, 2 pages")
        book.tap()
        XCTAssertTrue(reopened.buttons["notebook-page-jump"].waitForExistence(timeout: 5))
        XCTAssertTrue(reopened.buttons["notebook-page-jump"].label.contains("/ 2"))
    }

    @MainActor
    private func enterNotebookEditor(_ app:XCUIApplication) {
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout:8),"One centered tap must open the editor")
        XCTAssertFalse(app.buttons["journal-reader-edit"].exists)
        XCTAssertTrue(app.buttons["journal-back"].isHittable)
    }

    @MainActor
    private func assertNotebookPager(_ app:XCUIApplication) {
        XCTAssertTrue(app.buttons["Notebook options"].waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["journal-reader-edit"].exists)
        XCTAssertFalse(app.buttons["journal-done"].exists)
    }

    @MainActor
    private func waitCenteredPage(_ app:XCUIApplication,_ page:XCUIElement) {
        let centered=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            page.exists && page.isHittable && abs(page.frame.midX-app.frame.midX) <= 3
        },object:page)
        XCTAssertEqual(XCTWaiter.wait(for:[centered],timeout:8),.completed)
        assertNotebookPager(app)
    }

    @MainActor
    private func turnNotebookPage(_ app:XCUIApplication,from:XCUIElement,to:XCUIElement,forward:Bool) {
        let start=from.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.85:0.15,dy:0.5))
        let end=from.coordinate(withNormalizedOffset:CGVector(dx:forward ? 0.1:0.9,dy:0.5))
        start.press(forDuration:0.05,thenDragTo:end)
        waitCenteredPage(app,to)
    }

    @MainActor
    private func openLibrary(_ app: XCUIApplication, section: String) {
        if app.buttons["journal-reader-edit"].exists {app.buttons["Back"].tap()}
        if app.buttons["Notebook options"].exists && !app.buttons["Back to journal"].exists {
            app.buttons["Notebook options"].tap()
        }
        let back = app.buttons["Back to journal"]
        if back.exists { back.tap() }
        if section == "Journals" {
            let journal = app.buttons["tab-Journal"]
            XCTAssertTrue(journal.waitForExistence(timeout: 5))
            journal.tap()
            let diary = app.buttons["notebook-diary"]
            let browse = app.scrollViews["calendar-browse-scroll"].firstMatch
            XCTAssertTrue(browse.waitForExistence(timeout: 5))
            func visible() -> Bool {
                guard diary.exists, diary.isHittable else { return false }
                let frame = diary.frame
                return !frame.isEmpty && browse.frame.insetBy(dx: -1, dy: -1).contains(frame)
                    && frame.maxY <= app.buttons["write-today"].frame.minY
            }
            for _ in 0..<6 where !visible() {
                let start = browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                start.press(forDuration: 0.05, thenDragTo: browse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
            }
            XCTAssertTrue(visible(), "Diary row must be fully visible above navigation")
            guard visible() else { return }
            diary.tap()
            XCTAssertTrue(app.buttons["Notebook options"].waitForExistence(timeout: 5), "Diary browser must open")
        } else {
            let library = app.buttons["tab-Stickers"]
            XCTAssertTrue(library.waitForExistence(timeout: 5))
            library.tap()
        }
    }

    @MainActor
    private func captureScreenshot(_ app: XCUIApplication, name: String) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // Tests exclusively use isolated synthetic notebooks. Provide a
        // small review image in logs as well as the full xcresult attachment,
        // so remote review can inspect pixels without downloading a bundle.
        let source = shot.image
        let width: CGFloat = 360
        let height = width * source.size.height / max(1, source.size.width)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let preview = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
            source.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        if let jpeg = preview.jpegData(compressionQuality: 0.72) {
            let bytes = Array(jpeg.base64EncodedString().utf8)
            let chunkSize = 1000
            let count = (bytes.count + chunkSize - 1) / chunkSize
            for i in 0..<count {
                let range = (i * chunkSize)..<min(bytes.count, (i+1)*chunkSize)
                print("MOMENTS_VISUAL|\(name)|\(i)|\(count)|" + String(decoding: bytes[range], as: UTF8.self))
            }
        }
    }

    /// Opt-in, deterministic synthetic workload; not added to the usual
    /// fast CI critical path. Existing correctness tests remain mandatory.
    @MainActor
    func testPerformanceAuthoredArrivalMixedDensity() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MOMENTS_RUN_PERF_BENCHMARK"]=="1",
                         "Run via verify-performance-native.sh")
        let app=XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"]=UUID().uuidString
        app.launchEnvironment["MOMENTS_UI_PERFORMANCE_FIXTURE"]="1"
        app.launchEnvironment["MOMENTS_UI_ARRIVAL_FIXTURE"]="1"
        app.launchEnvironment["MOMENTS_PERF_TRACE"]="1"
        app.launch()
        enterOriginalHome(app)
        openLibrary(app,section:"Journals")
        let viewport=app.descendants(matching:.any)["book-pages-viewport"].firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout:10))
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX");formatter.calendar=Calendar(identifier:.gregorian)
        formatter.dateFormat="yyyy-MM-dd"
        let days=try (0..<6).map {index in
            formatter.string(from:try XCTUnwrap(formatter.calendar.date(byAdding:.day,value:-index,to:Date())))
        }
        func cover(_ index:Int)->XCUIElement {app.buttons["cover-"+days[index]]}
        func center(_ index:Int) {
            let item=cover(index)
            let ready=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
                item.exists && item.isHittable && abs(item.frame.midX-app.frame.midX)<=3
            },object:nil)
            XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:15),.completed,days[index])
        }
        func mode(_ id:String) {
            if !app.buttons["Page layout"].exists {app.buttons["Notebook options"].tap()}
            app.buttons["Page layout"].tap()
            let option=app.buttons[id]
            XCTAssertTrue(option.waitForExistence(timeout:5));option.tap()
        }
        func turn(_ from:Int,_ to:Int) {
            let item=cover(from)
            let left=to>from
            // Freeze the swipe in screen coordinates. The card itself moves
            // and scales while the drag is being delivered.
            let frame=item.frame,screen=app.frame
            let start=app.coordinate(withNormalizedOffset:.zero).withOffset(CGVector(
                dx:frame.midX-screen.minX+(left ? 0.36 : -0.36)*frame.width,
                dy:frame.midY-screen.minY))
            let end=start.withOffset(CGVector(dx:(left ? -0.78 : 0.78)*frame.width,dy:0))
            start.press(forDuration:0.08,thenDragTo:end,withVelocity:XCUIGestureVelocity(rawValue:340),thenHoldForDuration:0.06)
            center(to);XCTAssertFalse(app.buttons["journal-done"].exists)
        }
        mode("notebook-presentation-cards");center(0)
        for i in 1..<6 {turn(i-1,i)}
        for i in stride(from:4,through:0,by:-1) {turn(i+1,i)}
        mode("notebook-presentation-fullscreen");center(0)
        for i in 1...3 {turn(i-1,i)}
        cover(3).tap()
        enterNotebookEditor(app)
        app.buttons["journal-done"].tap()
        assertNotebookPager(app);center(3)
        mode("notebook-presentation-cards");center(3)
        app.buttons["Back to journal"].tap()
        openLibrary(app,section:"Journals");center(3)
        XCTAssertFalse(app.buttons["journal-done"].exists)
    }

    @MainActor
    func testPerformanceDensePagerAndReader() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MOMENTS_RUN_PERF_BENCHMARK"]=="1",
                         "Run via verify-performance-native.sh")
        continueAfterFailure=false
        let app=XCUIApplication()
        app.launchEnvironment["MOMENTS_UI_RUN"]=UUID().uuidString
        app.launchEnvironment["MOMENTS_UI_PERFORMANCE_FIXTURE"]="1"
        app.launchEnvironment["MOMENTS_PERF_TRACE"]="1"
        app.launch()
        enterOriginalHome(app)
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX");formatter.calendar=Calendar(identifier:.gregorian)
        formatter.dateFormat="yyyy-MM-dd"
        let day=formatter.string(from:Date())
        let browse=app.scrollViews["calendar-browse-scroll"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout:20))
        let rail=app.scrollViews["daily-ribbon-"+day].firstMatch
        app.buttons["day-"+day].tap()
        XCTAssertTrue(app.buttons["daily-back"].waitForExistence(timeout:5))
        app.buttons["daily-back"].tap()
        for _ in 0..<5 where !rail.isHittable {browse.swipeUp()}
        XCTAssertTrue(rail.exists && rail.isHittable)
        let railStart=ProcessInfo.processInfo.systemUptime
        for _ in 0..<8 {rail.swipeLeft()}
        for _ in 0..<8 {rail.swipeRight()}
        let railSeconds=ProcessInfo.processInfo.systemUptime-railStart
        openLibrary(app,section:"Journals")
        let viewport=app.descendants(matching:.any)["book-pages-viewport"].firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout:10))
        func centered(_ key:String) {
            let cover=app.buttons["cover-"+key]
            let ready=XCTNSPredicateExpectation(predicate:NSPredicate{_,_ in
                cover.exists && cover.isHittable && abs(cover.frame.midX-app.frame.midX)<=3
            },object:cover)
            XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:10),.completed)
        }
        centered(day)
        let pagingStart=ProcessInfo.processInfo.systemUptime
        for index in 1..<50 {
            let previous=try XCTUnwrap(formatter.calendar.date(byAdding:.day,value:1-index,to:Date()))
            let current=app.buttons["cover-"+formatter.string(from:previous)]
            current.coordinate(withNormalizedOffset:CGVector(dx:0.83,dy:0.5))
                .press(forDuration:0.05,thenDragTo:current.coordinate(withNormalizedOffset:CGVector(dx:0.1,dy:0.5)))
            let date=try XCTUnwrap(formatter.calendar.date(byAdding:.day,value:-index,to:Date()))
            centered(formatter.string(from:date))
            XCTAssertFalse(app.buttons["journal-done"].exists)
        }
        let pagingSeconds=ProcessInfo.processInfo.systemUptime-pagingStart
        let last=formatter.string(from:try XCTUnwrap(formatter.calendar.date(byAdding:.day,value:-49,to:Date())))
        let cover=app.buttons["cover-"+last]
        let flightStart=ProcessInfo.processInfo.systemUptime
        for _ in 0..<20 {
            cover.tap()
            enterNotebookEditor(app)
            app.buttons["journal-back"].tap()
            assertNotebookPager(app)
            centered(last)
        }
        let flightSeconds=ProcessInfo.processInfo.systemUptime-flightStart
        cover.tap();enterNotebookEditor(app)
        let objects=app.descendants(matching:.any).matching(NSPredicate(format:"identifier BEGINSWITH %@","paper-object-"))
        // Toolbar visibility precedes completion of the paper transition.
        // Require the full workload before taking any drag measurements.
        let mounted=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in objects.count>=20},object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[mounted],timeout:12),.completed,app.debugDescription)
        XCTAssertGreaterThanOrEqual(objects.count,20)
        let sticker=try XCTUnwrap(objects.allElementsBoundByIndex.filter{$0.label=="Placed sticker" && $0.isHittable}
            .max(by:{$0.frame.midY<$1.frame.midY}))
        let startFrame=sticker.frame
        let dragStart=ProcessInfo.processInfo.systemUptime
        for _ in 0..<5 {
            let point=sticker.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5))
            point.press(forDuration:0.05,thenDragTo:point.withOffset(CGVector(dx:10,dy:0)))
            XCTAssertEqual(app.state,.runningForeground)
        }
        XCTAssertGreaterThan(abs(sticker.frame.midX-startFrame.midX),5,"Fixture must exercise a real unlocked transform")
        let dragSeconds=ProcessInfo.processInfo.systemUptime-dragStart
        let summary="rail_16_swipes_s=\(railSeconds)\\npager_49_swipes_s=\(pagingSeconds)\\nreader_20_cycles_s=\(flightSeconds)\\neditor_5_drags_s=\(dragSeconds)"
        let attachment=XCTAttachment(string:summary)
        attachment.name="MomentsPerformanceWallTimes";attachment.lifetime = .keepAlways
        add(attachment)
        // Wall times include XCTest synchronization and gestures; use the
        // app signposts/Instruments for actual per-frame timing and hitches.
    }

    @MainActor
    private func mixedJournalBackup(twoPhotos: Bool = false) throws -> (day: String, data: Data) {
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.calendar = Calendar(identifier: .gregorian)
        date.dateFormat = "yyyy-MM-dd"
        let day = date.string(from: .now)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let coffee = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 80), format: format).image { c in
            UIColor(red: 0.73, green: 0.56, blue: 0.40, alpha: 1).setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 60, y: 20, width: 26, height: 32))
            UIBezierPath(roundedRect: CGRect(x: 10, y: 15, width: 60, height: 56), cornerRadius: 18).fill()
            UIColor.brown.setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 14, y: 12, width: 52, height: 20))
        }
        let flower = UIGraphicsImageRenderer(size: CGSize(width: 70, height: 90), format: format).image { c in
            UIColor(red: 0.43, green: 0.51, blue: 0.36, alpha: 1).setStroke()
            c.cgContext.setLineWidth(4)
            c.cgContext.move(to: CGPoint(x: 35, y: 35)); c.cgContext.addLine(to: CGPoint(x: 38, y: 88)); c.cgContext.strokePath()
            UIColor(red: 0.79, green: 0.54, blue: 0.59, alpha: 1).setFill()
            for i in 0..<5 {
                let a = CGFloat(i) * 2 * .pi / 5
                c.cgContext.fillEllipse(in: CGRect(x: 25 + cos(a)*17, y: 24 + sin(a)*17, width: 22, height: 22))
            }
            UIColor(red: 0.88, green: 0.73, blue: 0.44, alpha: 1).setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 29, y: 28, width: 14, height: 14))
        }
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 150), format: format).image { c in
            UIColor(red: 0.79, green: 0.82, blue: 0.73, alpha: 1).setFill()
            c.cgContext.fill(CGRect(x: 0, y: 0, width: 240, height: 150))
            UIColor(red: 0.48, green: 0.58, blue: 0.43, alpha: 1).setFill()
            c.cgContext.move(to: CGPoint(x: 0, y: 135)); c.cgContext.addLine(to: CGPoint(x: 78, y: 32))
            c.cgContext.addLine(to: CGPoint(x: 145, y: 105)); c.cgContext.addLine(to: CGPoint(x: 200, y: 52))
            c.cgContext.addLine(to: CGPoint(x: 240, y: 110)); c.cgContext.addLine(to: CGPoint(x: 240, y: 150))
            c.cgContext.addLine(to: CGPoint(x: 0, y: 150)); c.cgContext.closePath(); c.cgContext.fillPath()
        }
        let images = try [coffee, flower, photo].map { try XCTUnwrap($0.pngData()) }
        let keys = images.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
        func item(_ key: String, x: Double, y: Double, kind: String, angle: Double = 0) -> [String: Any] {
            ["id": UUID().uuidString, "sticker": key, "at": ["x": x, "y": y],
             "kind": kind, "angle": angle, "whiteEdge": true]
        }
        var note = item("", x: 0.5, y: 0.13, kind: "text")
        note["content"] = "A little coffee and flowers"; note["primaryNote"] = true
        var cup = item(keys[0], x: 0.29, y: 0.40, kind: "sticker", angle: -8)
        cup["stickerAspect"] = 90.0 / 80.0
        var blossom = item(keys[1], x: 0.73, y: 0.46, kind: "sticker", angle: 7)
        blossom["stickerAspect"] = 70.0 / 90.0
        var memory = item(keys[2], x: 0.49, y: 0.79, kind: "photo", angle: -3)
        memory["photoAspect"] = 240.0 / 150.0
        let stickers: [String: Any] = Dictionary(uniqueKeysWithValues: keys.prefix(2).map { key in
            (key, ["id": key, "day": day, "created": 1000] as [String: Any])
        })
        var objects = [note, cup, blossom, memory]
        var media = Dictionary(uniqueKeysWithValues: zip(keys, images.map { $0.base64EncodedString() }))
        if twoPhotos {
            let second = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 90), format: format).image { c in
                UIColor.blue.setFill()
                c.cgContext.fill(CGRect(x: 0, y: 0, width: 120, height: 90))
                UIColor.white.setFill()
                c.cgContext.fillEllipse(in: CGRect(x: 30, y: 10, width: 60, height: 60))
            }
            let bytes = try XCTUnwrap(second.pngData())
            let key = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            media[key] = bytes.base64EncodedString()
            var extra = item(key, x: 0.5, y: 1.35, kind: "photo")
            extra["photoAspect"] = 120.0 / 90.0
            objects.append(extra)
        }
        let notebook: [String: Any] = [
            "pages": [day: ["items": objects, "finish": "Fine paper", "representative": cup["id"]!]],
            "drafts": [:], "theme": "Coffee", "stickers": stickers
        ]
        let backup = try JSONSerialization.data(withJSONObject: ["version": 2, "notebook": notebook, "media": media])
        return (day, backup)
    }

    @MainActor
    private func photoBackup() throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 60)).image { context in
            UIColor.brown.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 120, height: 60))
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 20, y: 10, width: 40, height: 40))
        }
        let data = try XCTUnwrap(image.pngData())
        let key = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let notebook: [String: Any] = [
            "pages": ["2024-10-05": ["text": "A photo memory", "photos": [key], "layers": [], "finish": "Fine paper"]],
            "drafts": [:], "theme": "Coffee", "stickers": [:]
        ]
        return try JSONSerialization.data(withJSONObject: ["version": 1, "notebook": notebook, "media": [key: data.base64EncodedString()]])
    }

    @MainActor
    private func stickerBackup(collectionID: UUID? = nil, includeSource: Bool = false) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 28, height: 22)).image { context in
            UIColor.brown.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 2, y: 2, width: 24, height: 18))
        }
        let bytes = try XCTUnwrap(image.pngData())
        let key = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        var sticker: [String: Any] = [
            "id": key, "day": "2024-10-05", "created": 1000
        ]
        var media = [key: bytes.base64EncodedString()]
        if includeSource {
            let source = UIGraphicsImageRenderer(size: CGSize(width: 160, height: 100)).image { context in
                UIColor.lightGray.setFill()
                context.cgContext.fill(CGRect(x: 0, y: 0, width: 160, height: 100))
                UIColor.brown.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 40, y: 20, width: 80, height: 60))
            }
            let data = try XCTUnwrap(source.pngData())
            let sourceKey = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            sticker["sourcePhoto"] = sourceKey
            media[sourceKey] = data.base64EncodedString()
        }
        if let collectionID { sticker["collectionID"] = collectionID.uuidString }
        var notebook: [String: Any] = [
            "pages": [:], "drafts": [:], "theme": "Coffee", "stickers": [key: sticker]
        ]
        if let collectionID {
            notebook["stickerCollections"] = [["id": collectionID.uuidString, "name": "Cafe"]]
        }
        return try JSONSerialization.data(withJSONObject: [
            "version": 1, "notebook": notebook, "media": media
        ])
    }

    @MainActor
    func testObjectAtlasNormalTrayPreviewApplyUndo() throws {

        let app = app(run: UUID().uuidString, backup: try stickerBackup())
        tapWriteToday(app)
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        r4OpenLayout(app);r6ChooseLayoutMedia(app)
        XCTAssertTrue(app.buttons["tray-add-selected"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["tray-add-selected"].isEnabled)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["journal-done"].waitForExistence(timeout: 5))
        XCTAssertTrue(r4MediaIDs(app).isEmpty)
        r4OpenLayout(app);r6ChooseLayoutMedia(app);r4ConfirmStickers(app, count: 1)
        let preview=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in self.r4MediaIDs(app).count==1 },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[preview],timeout:8),.completed,"A single imported sticker appears without Apply")
        let ids=r4MediaIDs(app)
        XCTAssertEqual(ids.count,1)
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        XCTAssertTrue(app.buttons["Undo edit"].isEnabled)
        captureScreenshot(app, name: "Layout-empty-page-confirmed")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(app.buttons["Redo edit"].isEnabled)
        XCTAssertTrue(r4MediaIDs(app).isEmpty, "One undo must remove the confirmed batch")
    }

    @MainActor
    func testObjectAtlasAlternativePreviewThenApply() throws {

        let app = app(run: UUID().uuidString, backup: try objectAtlasBackup())
        tapWriteToday(app)
        r4OpenLayout(app);r6ChooseLayoutMedia(app);r4ConfirmStickers(app, count: 3)
        let candidates=directLayoutCandidates(app)
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout:8))
        let preview=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in self.r4MediaIDs(app).count==3 },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[preview],timeout:8),.completed,"All three imported stickers appear without Apply")
        let ids=r4MediaIDs(app);XCTAssertEqual(ids.count,3)
        // Choose a distinct candidate and require separate history for the
        // layout change and the already-saved import.
        XCTAssertGreaterThanOrEqual(candidates.count,3)
        let selected=candidates.allElementsBoundByIndex.first(where:{$0.isSelected})
        let alternative=try XCTUnwrap(candidates.allElementsBoundByIndex.first(where:{$0.identifier != selected?.identifier}))
        alternative.tap()
        XCTAssertFalse(app.buttons["layout-apply"].exists)
        XCTAssertEqual(r4MediaIDs(app),ids)
        let close=app.buttons["Close Layout"];if close.exists {close.tap()}
        captureScreenshot(app,name:"Direct-layout-alternative")
        app.buttons["Undo edit"].tap()
        XCTAssertEqual(r4MediaIDs(app),ids,"Undo of layout keeps the batch")
        app.buttons["Undo edit"].tap()
        XCTAssertTrue(r4MediaIDs(app).isEmpty,"Undo of import removes the whole batch")
        app.buttons["Redo edit"].tap()
        XCTAssertEqual(r4MediaIDs(app),ids,"Redo restores the same stickers")
    }

    private func objectAtlasBackup() throws -> Data {
        var stickers:[String:Any]=[:],media:[String:String]=[:]
        for i in 0..<3 {
            let size=CGSize(width:72+i*16,height:96)
            let image=UIGraphicsImageRenderer(size:size).image { ctx in
                UIColor(hue:CGFloat(i)/3,saturation:0.7,brightness:0.7,alpha:1).setFill()
                ctx.cgContext.fillEllipse(in:CGRect(x:4,y:4,width:size.width-8,height:size.height-8))
            }
            let data=try XCTUnwrap(image.pngData())
            let key=SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
            stickers[key]=["id":key,"day":"2024-10-05","created":1000+i]
            media[key]=data.base64EncodedString()
        }
        let notebook:[String:Any]=["pages":[:],"drafts":[:],"theme":"Coffee","stickers":stickers]
        return try JSONSerialization.data(withJSONObject:["version":1,"notebook":notebook,"media":media])
    }

}
