import XCTest
import SwiftUI
@testable import MomentsPersonal

final class JournalContentTransitionTests:XCTestCase {
    func testDailyAndCollectionShareHorizontalIntentThresholds() {
        XCTAssertEqual(JournalContentTransition.direction(CGSize(width:-70,height:0),startX:30),1)
        XCTAssertEqual(JournalContentTransition.direction(CGSize(width:70,height:0),startX:30),-1)
        XCTAssertEqual(JournalContentTransition.direction(CGSize(width:-60,height:0),startX:30),0)
        XCTAssertEqual(JournalContentTransition.direction(CGSize(width:-100,height:70),startX:30),0)
        XCTAssertEqual(JournalContentTransition.direction(CGSize(width:-100,height:0),startX:12),0)
    }

    func testCollectionDragFollowsFingerWithBoundedResistance() {
        XCTAssertEqual(JournalContentTransition.dragOffset(CGSize(width:-100,height:0),startX:30),-20,accuracy:0.001)
        XCTAssertEqual(JournalContentTransition.dragOffset(CGSize(width:100,height:0),startX:30),20,accuracy:0.001)
        XCTAssertEqual(JournalContentTransition.dragOffset(CGSize(width:-400,height:0),startX:30),-48,accuracy:0.001)
        XCTAssertEqual(JournalContentTransition.dragOffset(CGSize(width:50,height:60),startX:30),0,accuracy:0.001)
    }

    func testScopeSettleHonorsReduceMotionAndUsesShortDuration() {
        XCTAssertNil(JournalContentTransition.settleAnimation(reducedMotion:true))
        XCTAssertNotNil(JournalContentTransition.settleAnimation(reducedMotion:false))
        XCTAssertEqual(JournalContentTransition.settleDuration,0.24,accuracy:0.001)
    }
}
