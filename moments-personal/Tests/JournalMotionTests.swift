import XCTest
import SwiftUI
@testable import MomentsPersonal

final class JournalMotionTests: XCTestCase {
    func testEdgeBackRejectsVerticalAndNonEdgeDragsAndCancelsShortSwipe() {
        XCTAssertEqual(JournalMotion.edgeProgress(startX: 90, translation: CGSize(width: 160, height: 0), width: 340), 0)
        XCTAssertEqual(JournalMotion.edgeProgress(startX: 8, translation: CGSize(width: 60, height: 90), width: 340), 0)
        let short = JournalMotion.edgeProgress(startX: 8, translation: CGSize(width: 50, height: 5), width: 340)
        XCTAssertFalse(JournalMotion.shouldCompleteBack(progress: short, projected: 80, width: 340))
        XCTAssertTrue(JournalMotion.shouldCompleteBack(progress: 130, projected: 130, width: 340))
        XCTAssertTrue(JournalMotion.shouldCompleteBack(progress: 70, projected: 210, width: 340))
        XCTAssertFalse(JournalMotion.shouldCompleteBack(progress: 8, projected: 210, width: 340))
    }

    func testMonthDirectionIgnoresDiagonalAndSmallMotion() {
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: -120, height: 10)), 1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 100, height: 10)), -1)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 40, height: 0)), 0)
        XCTAssertEqual(JournalMotion.monthDirection(CGSize(width: 100, height: 100)), 0)
    }

    func testReduceMotionDisablesCustomTransitions() {
        XCTAssertNil(JournalMotion.route(reduced: true))
        XCTAssertNil(JournalMotion.panel(reduced: true))
        XCTAssertNil(JournalMotion.local(reduced: true))
    }
}
