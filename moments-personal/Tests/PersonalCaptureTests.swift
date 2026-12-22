import UIKit
import Combine
import XCTest
@testable import MomentsPersonal

@MainActor
final class PersonalCaptureTests: XCTestCase {
    private let origin = "2024-10-05"
    private let previous = "2024-10-03"

    private func setup() throws -> PersonalCapture {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { renderer in
            UIColor.red.setFill()
            renderer.cgContext.fill(CGRect(x: 2, y: 2, width: 16, height: 16))
        }
        let bitmap = try XCTUnwrap(image.cgImage)
        let subject = JournalLiftResult(source: bitmap, maskWidth: 2, maskHeight: 2, labels: [1, 1, 1, 0],
            cutouts: [1: bitmap], bounds: [1: CGRect(x: 0, y: 0, width: 1, height: 1)], elapsed: 0)
        let capture = PersonalCapture { _, complete in complete(.success(subject)) }
        capture.frames = [
            .photo: CGRect(x: 10, y: 90, width: 320, height: 460),
            .paper(origin): CGRect(x: 20, y: 150, width: 300, height: 340),
            .paper(previous): CGRect(x: 20, y: 150, width: 300, height: 340),
            .top: CGRect(x: 0, y: 0, width: 330, height: 62),
            .dates(previous): CGRect(x: 105, y: 180, width: 42, height: 47)
        ]
        capture.openPhoto(Data(), thumbnail: image, day: origin)
        return capture
    }

    private func liftToPaper(_ capture: PersonalCapture) {
        capture.touch(.began, at: CGPoint(x: 85, y: 165))
        XCTAssertNotNil(capture.held)
        capture.touch(.changed, at: CGPoint(x: 325, y: 365))
        XCTAssertEqual(capture.route, .paper(origin))
    }

    func testPointerSamplesPublishOnlyOnHeldPresentation() throws {
        let capture = try setup()
        liftToPaper(capture)
        var rootUpdates = 0
        var presentationUpdates = 0
        let root = capture.objectWillChange.sink { rootUpdates += 1 }
        let pointer = capture.presentation.objectWillChange.sink { presentationUpdates += 1 }
        for x in 120..<150 {
            capture.touch(.changed, at: CGPoint(x: x, y: 300))
        }
        XCTAssertEqual(rootUpdates, 0)
        XCTAssertGreaterThanOrEqual(presentationUpdates, 25)
        let rect = try XCTUnwrap(capture.presentation.snapshot.rect)
        XCTAssertTrue(capture.presentation.snapshot.ready)
        XCTAssertEqual(rect, capture.heldFrame(canvas: capture.frames[.paper(origin)], fallbackEdge: 110))
        withExtendedLifetime((root, pointer)) {}
    }

    func testTwentyContinuousLiftsReturnToSameSourceAndCommitExactlyOnce() throws {
        let capture = try setup()
        let source = capture.source?.id
        var drops: [String] = []
        capture.onDrop = { _, _, _, day, _ in drops.append(day) }
        var day = origin
        var samples: [Double] = []
        for index in 0..<20 {
            if index > 0 { capture.reopenPhoto() }
            XCTAssertEqual(capture.source?.id, source)
            let start = ProcessInfo.processInfo.systemUptime
            capture.touch(.began, at: CGPoint(x: 85, y: 165))
            XCTAssertNotNil(capture.held)
            samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            capture.touch(.changed, at: CGPoint(x: 325, y: 365))
            XCTAssertEqual(capture.route, .paper(day))
            if index.isMultiple(of: 3) {
                capture.touch(.changed, at: CGPoint(x: 112, y: 42))
                XCTAssertEqual(capture.route, .targets)
                day = day == origin ? previous : origin
                capture.selectDate(day)
            }
            capture.touch(.changed, at: CGPoint(x: 195, y: 300))
            capture.touch(.ended, at: CGPoint(x: 195, y: 300))
            capture.touch(.ended, at: CGPoint(x: 195, y: 300))
            XCTAssertEqual(drops.count, index + 1)
            XCTAssertEqual(drops.last, day)
            XCTAssertNil(capture.held)
            XCTAssertEqual(capture.source?.id, source)
        }
        let p50 = try XCTUnwrap(JournalTrace.percentile(samples, 0.5))
        let p95 = try XCTUnwrap(JournalTrace.percentile(samples, 0.95))
        print("PERF controller_cached_fixture_lift n=20 p50_ms=\(p50) p95_ms=\(p95)")
    }

    func testPhotoBoundaryReleaseWithoutFurtherMoveDoesNotSave() throws {
        let capture = try setup()
        var count = 0
        capture.onDrop = { _, _, _, _, _ in count += 1 }
        // Make the exit point already be inside the destination paper.
        capture.frames[.paper(origin)] = CGRect(x: 10, y: 150, width: 340, height: 450)
        liftToPaper(capture)
        capture.touch(.ended, at: CGPoint(x: 325, y: 365))
        XCTAssertEqual(count, 0)
    }

    func testHeldPreviewUsesBoardBasisNotExpandedWorkspaceWidth() throws {
        let capture = try setup()
        liftToPaper(capture)
        let canvas = CGRect(x: -200, y: -100, width: 1000, height: 1200)
        let basis = CGRect(x: 100, y: 200, width: 170, height: 170)
        capture.frames[.paper(origin)] = canvas
        capture.frames[.paperBasis(origin)] = basis
        capture.frames[.viewport] = CGRect(x: 0, y: 70, width: 330, height: 480)
        capture.touch(.changed, at: CGPoint(x: 175, y: 350))
        let preview = try XCTUnwrap(capture.presentation.snapshot.rect)
        XCTAssertEqual(max(preview.width, preview.height), 170 * 0.32, accuracy: 0.001)
        var committed: LayerPoint?
        capture.onDrop = { _, _, _, _, point in
            committed = PaperBoardGeometry.logicalDrop(point, canvas: canvas, basisFrame: basis)
        }
        capture.touch(.ended, at: capture.finger)
        let logical = try XCTUnwrap(committed)
        XCTAssertEqual(basis.minX + logical.x * basis.width, preview.midX, accuracy: 0.001)
        XCTAssertEqual(basis.minY + logical.y * basis.width, preview.midY, accuracy: 0.001)
    }

    func testFreshLayoutRejectsOldRouteAndRequiresViewportBeforeDrop() throws {
        let capture = try setup()
        capture.requiresFreshFrames = true
        let firstEpoch = capture.layoutEpoch
        liftToPaper(capture)
        XCTAssertGreaterThan(capture.layoutEpoch, firstEpoch)
        let canvas = CGRect(x: 20, y: 150, width: 300, height: 340)
        capture.acceptFrames([firstEpoch: [.paper(origin): canvas, .viewport: canvas]])
        XCTAssertNil(capture.frames[.paper(origin)])
        XCTAssertFalse(capture.validDrop(at: CGPoint(x: 100, y: 250), canvas: canvas))
        capture.acceptFrames([capture.layoutEpoch: [.paper(previous): canvas, .paper(origin): canvas]])
        XCTAssertNil(capture.frames[.paper(previous)])
        XCTAssertFalse(capture.validDrop(at: CGPoint(x: 100, y: 250), canvas: canvas))
        capture.acceptFrames([capture.layoutEpoch: [.paper(origin): canvas, .viewport: canvas, .top: CGRect(x: 0, y: 0, width: 330, height: 62)]])
        var drops = 0
        capture.onDrop = { _, _, _, _, _ in drops += 1 }
        capture.touch(.changed, at: CGPoint(x: 195, y: 300))
        XCTAssertTrue(capture.canCommitContinuousDrop(at: capture.finger, canvas: canvas))
        capture.touch(.ended, at: capture.finger)
        XCTAssertEqual(drops, 1)
    }

    func testHeldStickerCanDwellBackToPhotoAndContinueWithoutNewTouch() async throws {
        let capture = try setup()
        let source = capture.source?.id
        var drops = 0
        capture.onDrop = { _, _, _, _, _ in drops += 1 }
        capture.frames[.sourceThumbnail] = CGRect(x: 270, y: 500, width: 55, height: 55)
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 200, y: 300))
        capture.touch(.changed, at: CGPoint(x: 295, y: 525))
        XCTAssertTrue(capture.returningToSource)
        capture.touch(.changed, at: CGPoint(x: 210, y: 300))
        XCTAssertFalse(capture.returningToSource)
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertEqual(capture.route, .paper(origin))
        capture.touch(.changed, at: CGPoint(x: 295, y: 525))
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertEqual(capture.route, .photo)
        XCTAssertEqual(capture.source?.id, source)
        XCTAssertTrue(capture.isTracking)
        XCTAssertNotNil(capture.held)
        XCTAssertEqual(drops, 0)
        capture.touch(.changed, at: CGPoint(x: 150, y: 300))
        capture.touch(.changed, at: CGPoint(x: 325, y: 365))
        XCTAssertEqual(capture.route, .paper(origin))
        capture.touch(.changed, at: CGPoint(x: 195, y: 300))
        capture.touch(.ended, at: CGPoint(x: 195, y: 300))
        XCTAssertEqual(drops, 1)
    }

    func testSingleOverlayProjectionMatchesFinalLandingAtSeveralWidths() throws {
        let capture = try setup()
        liftToPaper(capture)
        for width in [CGFloat(270), 300, 325, 380] {
            let canvas = CGRect(x: 20, y: 150, width: width, height: 580)
            capture.frames[.paper(origin)] = canvas
            capture.touch(.changed, at: CGPoint(x: canvas.maxX - 4, y: canvas.minY + 4))
            let held = try XCTUnwrap(capture.held)
            let preview = try XCTUnwrap(capture.heldFrame(canvas: canvas, fallbackEdge: 110))
            let landing = capture.placement(in: canvas, at: capture.finger, held: held)
            XCTAssertEqual(preview.midX, canvas.minX + landing.x * canvas.width, accuracy: 0.001)
            XCTAssertEqual(preview.midY, canvas.minY + landing.y * canvas.height, accuracy: 0.001)
            XCTAssertEqual(max(preview.width, preview.height), width * 0.32, accuracy: 0.001)
        }
        capture.cancel()
        XCTAssertNil(capture.heldFrame(canvas: nil, fallbackEdge: 110))
    }

    func testSameFingerDropsExactlyOnceAtPaperCoordinates() throws {
        let capture = try setup()
        var drops: [(String, LayerPoint)] = []
        capture.onDrop = { _, _, _, day, point in drops.append((day, point)) }
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 192, y: 310))
        let preview = try capture.placement(in: XCTUnwrap(capture.frames[.paper(origin)]),
                                           at: capture.finger, held: XCTUnwrap(capture.held))
        capture.touch(.ended, at: CGPoint(x: 192, y: 310))
        capture.touch(.ended, at: CGPoint(x: 192, y: 310))
        XCTAssertEqual(drops.count, 1)
        XCTAssertEqual(drops.first?.0, origin)
        XCTAssertEqual(drops.first?.1, preview)
    }

    func testSecondFingerSelectsDateAndStationaryReleaseDoesNotWrite() throws {
        let capture = try setup()
        var destinations: [String] = []
        capture.onDrop = { _, _, _, day, _ in destinations.append(day) }
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 112, y: 206))
        capture.touch(.changed, at: CGPoint(x: 112, y: 42))
        XCTAssertEqual(capture.route, .targets)
        capture.selectDate(previous)
        XCTAssertNotNil(capture.held)
        capture.touch(.ended, at: CGPoint(x: 112, y: 42))
        XCTAssertTrue(destinations.isEmpty)
        XCTAssertEqual(capture.route, .photo)

        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 112, y: 42))
        capture.selectDate(previous)
        capture.touch(.changed, at: CGPoint(x: 195, y: 355))
        capture.touch(.ended, at: CGPoint(x: 195, y: 355))
        XCTAssertEqual(destinations, [previous])
        XCTAssertTrue(capture.lastDropWasContinuous)
        XCTAssertEqual(capture.origin, previous)
        let original = capture.source?.id
        capture.reopenPhoto()
        XCTAssertEqual(capture.source?.id, original)
        capture.closePhoto()
        XCTAssertEqual(capture.route, .paper(previous))
    }

    func testBookHoverExpandsWithoutReleasingAndOpensCustomPage() async throws {
        let capture = try setup()
        let book = UUID()
        let key = PageRef.notebook(bookID: book, pageID: UUID()).key
        var expanded: [UUID] = [], drops: [String] = []
        capture.onExpandTargetBook = { expanded.append($0) }
        capture.onDrop = { _, _, _, day, _ in drops.append(day) }
        capture.frames[.targetsViewport] = CGRect(x: 0, y: 100, width: 330, height: 440)
        capture.frames[.notebookTarget(book)] = CGRect(x: 20, y: 300, width: 290, height: 44)
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 112, y: 42))
        capture.touch(.changed, at: CGPoint(x: 110, y: 320))
        XCTAssertEqual(capture.hoveredBook, book)
        try await Task.sleep(for: .milliseconds(1150))
        XCTAssertEqual(expanded, [book])
        XCTAssertEqual(capture.route, .targets)
        XCTAssertNotNil(capture.held)
        capture.frames[.dates(key)] = CGRect(x: 20, y: 355, width: 290, height: 44)
        capture.frames[.paper(key)] = CGRect(x: 20, y: 150, width: 300, height: 340)
        capture.touch(.changed, at: CGPoint(x: 110, y: 375))
        try await Task.sleep(for: .milliseconds(1150))
        XCTAssertEqual(capture.route, .paper(key))
        capture.touch(.changed, at: CGPoint(x: 195, y: 300))
        capture.touch(.ended, at: CGPoint(x: 195, y: 300))
        XCTAssertEqual(drops, [key])
    }

    func testHeldNavigationAndLibraryReleaseDoNotCreatePaperLayer() async throws {
        let capture=try setup()
        var actions:[CaptureTargetAction]=[],collected=0,drops=0
        capture.onNavigateTarget={actions.append($0)}
        capture.onCollect={_,_,_,_ in collected+=1}
        capture.onDrop={_,_,_,_,_ in drops+=1}
        liftToPaper(capture)
        capture.touch(.changed,at:CGPoint(x:112,y:42))
        capture.frames[.targetAction(.library)]=CGRect(x:220,y:510,width:90,height:44)
        capture.touch(.changed,at:CGPoint(x:250,y:530))
        try await Task.sleep(for:.milliseconds(1150))
        XCTAssertEqual(actions,[.library]);XCTAssertNotNil(capture.held)
        capture.frames[.targetsViewport]=CGRect(x:0,y:100,width:330,height:400)
        capture.frames[.libraryDrop]=CGRect(x:0,y:100,width:330,height:400)
        capture.touch(.changed,at:CGPoint(x:150,y:300))
        capture.touch(.ended,at:CGPoint(x:150,y:300))
        XCTAssertEqual(collected,1);XCTAssertEqual(drops,0)
        XCTAssertEqual(capture.route,.home);XCTAssertNil(capture.held)
    }

    func testStationaryPointerCannotRepeatedlyNavigateAfterLayoutRefresh() async throws {
        let capture=try setup()
        var actions:[CaptureTargetAction]=[]
        capture.onNavigateTarget={actions.append($0)}
        liftToPaper(capture)
        capture.touch(.changed,at:CGPoint(x:112,y:42))
        let frame=CGRect(x:220,y:90,width:90,height:44)
        capture.frames[.targetsViewport]=CGRect(x:0,y:70,width:330,height:440)
        capture.frames[.targetAction(.month(-1))]=frame
        capture.touch(.changed,at:CGPoint(x:250,y:112))
        try await Task.sleep(for:.milliseconds(1150))
        XCTAssertEqual(actions,[.month(-1)])
        capture.frames[.targetsViewport]=CGRect(x:0,y:70,width:330,height:440)
        capture.frames[.targetAction(.month(-1))]=frame
        try await Task.sleep(for:.milliseconds(1150))
        XCTAssertEqual(actions,[.month(-1)],"New geometry underneath an unmoved pointer must not navigate again")
        capture.touch(.changed,at:CGPoint(x:170,y:120))
        capture.touch(.changed,at:CGPoint(x:250,y:112))
        try await Task.sleep(for:.milliseconds(1150))
        XCTAssertEqual(actions,[.month(-1),.month(-1)])
        capture.touch(.cancelled,at:CGPoint(x:250,y:112))
    }

    func testStationaryReleaseAfterLibraryNavigationDoesNotCollect() throws {
        let capture=try setup()
        var collected=0
        capture.onCollect={_,_,_,_ in collected+=1}
        liftToPaper(capture)
        capture.touch(.changed,at:CGPoint(x:112,y:42))
        capture.activateTarget(.library)
        capture.frames[.targetsViewport]=CGRect(x:0,y:0,width:330,height:500)
        capture.frames[.libraryDrop]=CGRect(x:0,y:0,width:330,height:500)
        capture.touch(.ended,at:CGPoint(x:112,y:42))
        XCTAssertEqual(collected,0)
    }

    func testTargetEdgeRemainsSelectableAtScrollLimit() throws {
        let capture = try setup()
        let book = UUID()
        let key = PageRef.notebook(bookID: book, pageID: UUID()).key
        capture.frames[.targetsViewport] = CGRect(x: 0, y: 100, width: 330, height: 400)
        capture.frames[.dates(key)] = CGRect(x: 20, y: 455, width: 290, height: 44)
        capture.targetScrollVelocity = { point, viewport in
            NotebookTargetGeometry.scrollVelocity(point: point, viewport: viewport, canScrollDown: false)
        }
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 112, y: 42))
        capture.touch(.changed, at: CGPoint(x: 112, y: 485))
        XCTAssertEqual(capture.target, key)
        XCTAssertEqual(NotebookTargetGeometry.scrollVelocity(point: CGPoint(x: 112, y: 485),
            viewport: CGRect(x: 0, y: 100, width: 330, height: 400), canScrollDown: false), 0)
    }

    func testTargetsIgnoreClippedRowsAndScrollingEdge() throws {
        let capture = try setup()
        let book = UUID()
        capture.frames[.targetsViewport] = CGRect(x: 0, y: 150, width: 330, height: 300)
        capture.frames[.notebookTarget(book)] = CGRect(x: 20, y: 60, width: 290, height: 100)
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 112, y: 42))
        capture.touch(.changed, at: CGPoint(x: 100, y: 120))
        XCTAssertNil(capture.hoveredBook)
        capture.touch(.changed, at: CGPoint(x: 100, y: 154))
        XCTAssertNil(capture.hoveredBook)
        XCTAssertLessThan(NotebookTargetGeometry.scrollVelocity(point: CGPoint(x: 100, y: 154),
                           viewport: CGRect(x: 0, y: 150, width: 330, height: 300)), 0)
        capture.touch(.changed, at: CGPoint(x: 112, y: 206))
        XCTAssertEqual(capture.target, previous)
        capture.canTargetPage = { _ in false }
        capture.touch(.changed, at: CGPoint(x: 113, y: 207))
        XCTAssertNil(capture.target)
    }

    func testDateHoverSuspendsThenOpensDestination() async throws {
        let capture = try setup()
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 111, y: 42))
        capture.touch(.changed, at: CGPoint(x: 112, y: 206))
        XCTAssertEqual(capture.target, previous)
        XCTAssertEqual(capture.route, .targets)
        try await Task.sleep(for: .milliseconds(1150))
        XCTAssertEqual(capture.route, .paper(previous))
        XCTAssertNotNil(capture.held)
    }

    func testHoverFeedbackOnlyOnEntryAndOpenAndNeverOnCancel() async throws {
        let capture = try setup()
        var events: [PersonalCapture.TargetFeedback] = []
        capture.onTargetFeedback = { events.append($0) }
        liftToPaper(capture)
        capture.touch(.changed, at: CGPoint(x: 111, y: 42))
        capture.touch(.changed, at: CGPoint(x: 112, y: 206))
        for _ in 0..<20 { capture.touch(.changed, at: CGPoint(x: 113, y: 207)) }
        XCTAssertEqual(events, [.entered(previous)])
        capture.touch(.changed, at: CGPoint(x: 290, y: 220))
        XCTAssertNil(capture.target)
        try await Task.sleep(for: .milliseconds(1150))
        XCTAssertEqual(capture.route, .targets)
        XCTAssertEqual(events, [.entered(previous)])
        capture.touch(.changed, at: CGPoint(x: 112, y: 206))
        try await Task.sleep(for: .milliseconds(1150))
        XCTAssertEqual(events, [.entered(previous), .entered(previous), .opened(previous)])
        XCTAssertEqual(capture.route, .paper(previous))
        let frame = try XCTUnwrap(capture.frames[.paper(previous)])
        XCTAssertFalse(capture.canCommitContinuousDrop(at: capture.finger, canvas: frame))
        capture.touch(.changed, at: CGPoint(x: 195, y: 355))
        XCTAssertTrue(capture.canCommitContinuousDrop(at: capture.finger, canvas: frame))
        capture.cancel()
        XCTAssertNil(capture.held)
        XCTAssertEqual(events.count, 3)
    }

    func testEmptyPhotoSpaceAndSystemCancellationDoNotDrop() throws {
        let capture = try setup()
        var dropCount = 0
        var notices: [String] = []
        capture.onDrop = { _, _, _, _, _ in dropCount += 1 }
        capture.onNotice = { notices.append($0) }
        capture.touch(.began, at: CGPoint(x: 285, y: 450))
        XCTAssertNil(capture.held)
        XCTAssertEqual(notices.count, 1)
        capture.touch(.ended, at: CGPoint(x: 285, y: 450))
        XCTAssertEqual(capture.route, .photo)

        let original = capture.source?.id
        liftToPaper(capture)
        capture.touch(.cancelled, at: CGPoint(x: 200, y: 300))
        XCTAssertNil(capture.held)
        XCTAssertEqual(capture.route, .photo)
        XCTAssertEqual(capture.source?.id, original)
        XCTAssertEqual(dropCount, 0)
    }

    func testLibraryHoldContinuesIntoPaperAndRejectsOffscreenDrop() throws {
        let capture = try setup()
        let image = try XCTUnwrap(capture.source?.thumbnail)
        capture.reset()
        capture.route = .paper(origin)
        capture.frames[.material("asset")] = CGRect(x: 20, y: 400, width: 80, height: 60)
        capture.frames[.trayViewport] = CGRect(x: 0, y: 380, width: 330, height: 180)
        capture.frames[.viewport] = CGRect(x: 0, y: 100, width: 330, height: 270)
        capture.trayActive = true
        capture.materialImage = { $0 == "asset" ? image : nil }
        var lifts = 0, cancels = 0, drops = 0
        capture.onMaterialLift = { lifts += 1 }
        capture.onMaterialCancel = { cancels += 1 }
        capture.onDrop = { _, _, key, day, _ in
            XCTAssertEqual(key, "asset"); XCTAssertEqual(day, self.origin); drops += 1
        }
        capture.touch(.began, at: CGPoint(x: 50, y: 425))
        XCTAssertEqual(lifts, 1)
        XCTAssertNotNil(capture.held)
        capture.touch(.changed, at: CGPoint(x: 180, y: 280))
        capture.touch(.ended, at: CGPoint(x: 180, y: 280))
        XCTAssertEqual(drops, 1)
        capture.trayActive = true
        capture.touch(.began, at: CGPoint(x: 50, y: 425))
        capture.touch(.changed, at: CGPoint(x: 180, y: 420))
        capture.touch(.ended, at: CGPoint(x: 180, y: 420))
        XCTAssertEqual(drops, 1)
        XCTAssertEqual(cancels, 1)
        XCTAssertEqual(capture.route, .paper(origin))
    }

    func testExplicitCenterPlacementBeforeFreshGeometryCommitsOnce() throws {
        let capture=try setup()
        capture.requiresFreshFrames=true
        capture.chooseSubject()
        capture.selectDate(previous)
        XCTAssertEqual(capture.route,.paper(previous))
        XCTAssertTrue(capture.frames.isEmpty)
        var commits=0
        capture.onDrop={_,_,_,_,_ in XCTFail("No stale geometry may be used")}
        capture.choosePoint(CGPoint(x:100,y:100))
        XCTAssertNotNil(capture.held)
        capture.placeInCenter { _,day,_ in
            XCTAssertEqual(day,self.previous)
            commits+=1
        }
        capture.placeInCenter { _,_,_ in commits+=1 }
        XCTAssertEqual(commits,1)
        XCTAssertNil(capture.held)
        XCTAssertFalse(capture.selectingPlacement)
    }

    func testExplicitLogicalCenterIgnoresTransientVisibleGeometry() throws {
        let capture=try setup()
        capture.chooseSubject()
        capture.selectDate(previous)
        var commits=0
        capture.onDrop={_,_,_,_,_ in XCTFail("Explicit logical center must not use hit-test mapping")}
        capture.placeInCenter(preferVisibleGeometry:false) { _,day,_ in
            XCTAssertEqual(day,self.previous)
            commits+=1
        }
        capture.placeInCenter(preferVisibleGeometry:false) { _,_,_ in commits+=1 }
        XCTAssertEqual(commits,1)
        XCTAssertNil(capture.held)
    }

    func testExplicitCenterUsesSemanticCommitEvenWhenGeometryExists() throws {
        let capture=try setup()
        capture.chooseSubject()
        capture.selectDate(previous)
        XCTAssertNotNil(capture.frames[.paper(previous)])
        var commits=0
        capture.onDrop={_,_,_,_,_ in XCTFail("Explicit semantic center must not use the physical drop callback")}
        capture.placeInCenter(preferVisibleGeometry:false) { _,day,_ in
            XCTAssertEqual(day,self.previous)
            commits+=1
        }
        capture.placeInCenter(preferVisibleGeometry:false) { _,_,_ in commits+=1 }
        XCTAssertEqual(commits,1)
        XCTAssertFalse(capture.selectingPlacement)
        XCTAssertNil(capture.held)
    }

    func testTapPlacementRejectsOutsideCanvasAndSavesOnChosenDate() throws {
        let capture = try setup()
        var destinations: [String] = []
        var landing: LayerPoint?
        capture.onDrop = { _, _, _, day, point in
            destinations.append(day)
            landing = point
        }

        capture.chooseSubject()
        XCTAssertEqual(capture.route, .targets)
        XCTAssertTrue(capture.selectingPlacement)
        capture.selectDate(previous)
        XCTAssertEqual(capture.route, .paper(previous))
        capture.choosePoint(CGPoint(x: 8, y: 145))
        XCTAssertTrue(destinations.isEmpty)
        capture.placeInCenter()
        XCTAssertEqual(destinations, [previous])
        XCTAssertEqual(landing, .center)
        XCTAssertNil(capture.held)
        XCTAssertFalse(capture.selectingPlacement)
    }

    func testHomeRibbonLiftUsesExistingTargetFlowAndCancelDoesNotWrite() throws {
        let capture=try setup()
        let image=try XCTUnwrap(capture.source?.thumbnail)
        capture.reset()
        let id=UUID()
        capture.materialImage={_ in image}
        capture.frames=[
            .dailyRibbonViewport:CGRect(x:10,y:300,width:300,height:90),
            .dailyRibbonHostViewport:CGRect(x:10,y:290,width:300,height:110),
            .dailyMaterial(id,"daily-asset",origin):CGRect(x:20,y:310,width:75,height:75),
            .dailyMaterial(UUID(),"offscreen",origin):CGRect(x:320,y:310,width:75,height:75)
        ]
        XCTAssertFalse(capture.canBegin(CGPoint(x:350,y:340)))
        capture.frames[.dailyRibbonHostViewport]=CGRect(x:10,y:350,width:300,height:50)
        XCTAssertFalse(capture.canBegin(CGPoint(x:55,y:340)))
        capture.frames[.dailyRibbonHostViewport]=CGRect(x:10,y:290,width:300,height:110)
        XCTAssertTrue(capture.canBegin(CGPoint(x:55,y:340)))
        var count=0
        capture.onDrop={_,_,_,_,_ in count+=1}
        capture.touch(.began,at:CGPoint(x:55,y:340))
        XCTAssertEqual(capture.route,.targets)
        XCTAssertEqual(capture.held?.stickerKey,"daily-asset")
        XCTAssertTrue(capture.isTracking)
        capture.touch(.cancelled,at:CGPoint(x:55,y:340))
        XCTAssertEqual(capture.route,.home)
        XCTAssertNil(capture.held)
        XCTAssertEqual(count,0)
        capture.frames=[
            .dailyRibbonViewport:CGRect(x:10,y:300,width:300,height:90),
            .dailyRibbonHostViewport:CGRect(x:10,y:290,width:300,height:110),
            .dailyMaterial(id,"daily-asset",origin):CGRect(x:20,y:310,width:75,height:75)
        ]
        capture.touch(.began,at:CGPoint(x:55,y:340))
        capture.selectDate(previous)
        let canvas=CGRect(x:20,y:150,width:300,height:340)
        capture.frames=[.paper(previous):canvas,.viewport:canvas]
        capture.onDrop={_,original,key,day,_ in
            XCTAssertNil(original);XCTAssertEqual(key,"daily-asset")
            XCTAssertEqual(day,self.previous);count+=1
        }
        capture.touch(.changed,at:CGPoint(x:175,y:280))
        capture.touch(.ended,at:CGPoint(x:175,y:280))
        capture.touch(.ended,at:CGPoint(x:175,y:280))
        XCTAssertEqual(count,1)
        XCTAssertNil(capture.held)
    }
}
