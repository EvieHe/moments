import XCTest
import CoreGraphics
@testable import MomentsPersonal

final class DailyHomeRibbonSwipeTests: XCTestCase {
    func testEndingAtEdgeDoesNotRetroactivelyCrossTheDay() {
        let interior = DailyHomeRibbonSwipe.Edge(offset: 60, minimum: 0, maximum: 120)
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: interior, translation: CGPoint(x: 180, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: interior, translation: CGPoint(x: -180, y: 0)))
    }

    func testOnlyOutwardHorizontalDragsFromInitialBoundaryCross() {
        let first = DailyHomeRibbonSwipe.Edge(offset: -4, minimum: -4, maximum: 180)
        let last = DailyHomeRibbonSwipe.Edge(offset: 182, minimum: -4, maximum: 180)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: first, translation: CGPoint(x: 80, y: 0)), -1)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: -80, y: 0)), 1)
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: first, translation: CGPoint(x: -80, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: 80, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: -43, y: 0)))
        XCTAssertNil(DailyHomeRibbonSwipe.dayOffset(from: last, translation: CGPoint(x: -85, y: 80)))
    }

    func testEmptyDayCanStillBeLeftInEitherDirection() {
        let empty = DailyHomeRibbonSwipe.Edge(offset: 0, minimum: 0, maximum: 0)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: empty, translation: CGPoint(x: 80, y: 0)), -1)
        XCTAssertEqual(DailyHomeRibbonSwipe.dayOffset(from: empty, translation: CGPoint(x: -80, y: 0)), 1)
    }
}
