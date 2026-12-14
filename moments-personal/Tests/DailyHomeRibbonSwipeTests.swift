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

    func testSnapKeepsNaturalEdgesAndShortLists() {
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:0,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),0)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:320,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),320)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:40,viewport:320,content:158,cellWidth:70,spacing:10,inset:4),0)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:-90,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),0)
        XCTAssertEqual(DailyRibbonGeometry.snap(proposed:900,viewport:320,content:640,cellWidth:70,spacing:10,inset:4),320)
    }

    func testSnapUsesNearestCenterToPredictedDestination() {
        let first=DailyRibbonGeometry.snap(proposed:112,viewport:320,content:800,cellWidth:70,spacing:10,inset:4)
        let fast=DailyRibbonGeometry.snap(proposed:380,viewport:320,content:800,cellWidth:70,spacing:10,inset:4)
        XCTAssertEqual(first,119,accuracy:0.001)
        XCTAssertEqual(fast,359,accuracy:0.001)
        XCTAssertGreaterThan(fast-first,160)
    }

    func testDensityReservesOrdinarySpacingWithoutHalfScreenPadding() {
        let width=DailyRibbonGeometry.cellWidth(viewport:342,density:4.5,spacing:10)
        XCTAssertEqual(4.5*width+3.5*10,342,accuracy:0.001)
        XCTAssertGreaterThan(DailyRibbonGeometry.cellWidth(viewport:342,density:2,spacing:10),width)
        XCTAssertLessThan(DailyRibbonGeometry.cellWidth(viewport:342,density:6,spacing:10),width)
    }
}
