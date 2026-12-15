import XCTest
@testable import MomentsPersonal

final class HomeVisualGeometryTests: XCTestCase {
    func testAllGregorianMonthShapesUseOnlyRequiredRows() {
        for leading in 0...6 {
            for days in 28...31 {
                let rows = HomeVisualGeometry.rows(leading: leading, days: days)
                XCTAssertTrue((4...6).contains(rows))
                XCTAssertGreaterThanOrEqual(rows * 7, leading + days)
                XCTAssertLessThan((rows - 1) * 7, leading + days)
            }
        }
        XCTAssertEqual(HomeVisualGeometry.rows(leading: 0, days: 28), 4)
        XCTAssertEqual(HomeVisualGeometry.rows(leading: 2, days: 31), 5)
        XCTAssertEqual(HomeVisualGeometry.rows(leading: 6, days: 31), 6)
    }

    func testCoverFlightEndpointsAndFiniteContinuousMotion() {
        let start = HomeVisualGeometry.coverFlight(0, referenceWidth: 403)
        let end = HomeVisualGeometry.coverFlight(1, referenceWidth: 403)
        XCTAssertEqual(start.travel, 0)
        XCTAssertEqual(start.angle, 0)
        XCTAssertEqual(start.coverOpacity, 1)
        XCTAssertEqual(start.paperOpacity, 0)
        XCTAssertEqual(end.travel, 1)
        XCTAssertEqual(end.angle, -148)
        XCTAssertEqual(end.coverOpacity, 0)
        XCTAssertEqual(end.paperOpacity, 1)
        XCTAssertEqual(end.lift, 0, accuracy: 0.0001)
        var previous = start
        for index in 1...1000 {
            let pose = HomeVisualGeometry.coverFlight(CGFloat(index) / 1000, referenceWidth: 403)
            XCTAssertGreaterThanOrEqual(pose.travel, previous.travel)
            XCTAssertLessThanOrEqual(pose.angle, previous.angle)
            XCTAssertGreaterThanOrEqual(pose.paperOpacity, previous.paperOpacity)
            XCTAssertLessThanOrEqual(pose.coverOpacity, previous.coverOpacity)
            XCTAssertGreaterThanOrEqual(pose.lift, -18.001)
            XCTAssertLessThanOrEqual(abs(pose.tilt), 2.001)
            previous = pose
        }
    }

    func testCoverArcScalesWithViewportAndPreservesBackFace() {
        let progress: CGFloat = 0.385
        let reference = HomeVisualGeometry.coverFlight(progress, referenceWidth: 403)
        let narrow = HomeVisualGeometry.coverFlight(progress, referenceWidth: 320)
        XCTAssertEqual(reference.lift, -18, accuracy: 0.0001)
        XCTAssertEqual(narrow.lift, -18 * 320 / 403, accuracy: 0.0001)
        XCTAssertEqual(HomeVisualGeometry.coverFlight(0.85, referenceWidth: 403).coverOpacity, 0)
    }

    func testReferenceBrowseProjectionAndReduceMotion() {
        let width: CGFloat = 403
        let center = NotebookBrowseGeometry.projection(distance: 0, width: width, reduced: false)
        let left = NotebookBrowseGeometry.projection(distance: -1, width: width, reduced: false)
        let right = NotebookBrowseGeometry.projection(distance: 1, width: width, reduced: false)
        XCTAssertEqual(center.scale, 1)
        XCTAssertEqual(left.degrees, 51, accuracy: 0.001)
        XCTAssertEqual(right.degrees, -51, accuracy: 0.001)
        XCTAssertEqual(right.scale, 0.915, accuracy: 0.001)
        XCTAssertEqual(left.offset, -right.offset, accuracy: 0.001)
        XCTAssertEqual(NotebookBrowseGeometry.projection(distance: 3.1, width: width, reduced: false).opacity, 0)
        let reduced = NotebookBrowseGeometry.projection(distance: 1, width: width, reduced: true)
        XCTAssertEqual(reduced.offset, 0)
        XCTAssertEqual(reduced.degrees, 0)
        XCTAssertEqual(reduced.scale, 1)
    }

    func testBackdropDockAndChromeShareReversibleFlightClock() {
        XCTAssertEqual(HomeVisualGeometry.readerBackdrop(0),0)
        XCTAssertEqual(HomeVisualGeometry.readerBackdrop(0.45),1)
        XCTAssertEqual(HomeVisualGeometry.readerChrome(0.37),0)
        XCTAssertEqual(HomeVisualGeometry.readerChrome(1),1)
        XCTAssertEqual(HomeVisualGeometry.dockOpacity(0),1)
        XCTAssertEqual(HomeVisualGeometry.dockOpacity(0.77),0)
        var previous = CGFloat(0)
        for i in 0...740 {
            let t=CGFloat(i)/740
            let strength=HomeVisualGeometry.readerBackdrop(t)
            XCTAssertGreaterThanOrEqual(strength,previous)
            XCTAssertLessThanOrEqual(strength,1)
            previous=strength
        }
    }

    func testPaperDepthLightDoesNotShadeFocusedPageOrReducedMotion() {
        let center=NotebookBrowseGeometry.projection(distance:0,width:403,reduced:false)
        let side=NotebookBrowseGeometry.projection(distance:1,width:403,reduced:false)
        let reduced=NotebookBrowseGeometry.projection(distance:1,width:403,reduced:true)
        XCTAssertEqual(center.light,0)
        XCTAssertEqual(center.perspectiveScale,1)
        XCTAssertEqual(side.light,1,accuracy:0.001)
        XCTAssertLessThan(side.perspectiveScale,1)
        XCTAssertEqual(reduced.light,0)
        XCTAssertEqual(reduced.perspectiveScale,1)
    }

}
