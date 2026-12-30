import SwiftUI
import XCTest
@testable import MomentsPersonal

@MainActor
final class InteractionTouchGateTests:XCTestCase {
    func testMeasuredStationaryHoldSurvivesNormalEndButNeverCancellationOrNextTouch() {
        let gate=InteractionTouchGate()
        gate.begin(at:10,point:.zero)
        gate.trackMovement(at:10.55,point:CGPoint(x:20,y:0))
        gate.end()
        XCTAssertFalse(gate.active)
        XCTAssertTrue(gate.qualifiesForSlotHold,"Late SwiftUI drag end must keep measured hold classification")
        gate.begin(at:20,point:.zero)
        gate.trackMovement(at:20.1,point:CGPoint(x:20,y:0))
        gate.end()
        XCTAssertFalse(gate.qualifiesForSlotHold,"Quick crop is not a slot swap")
        gate.begin(at:30,point:.zero)
        gate.trackMovement(at:30.6,point:CGPoint(x:20,y:0))
        gate.end(cancelled:true)
        XCTAssertFalse(gate.qualifiesForSlotHold)
        gate.begin(at:40,point:.zero)
        gate.end()
        XCTAssertFalse(gate.qualifiesForSlotHold,"A completed stationary tap is not a drag")
        gate.begin(at:50,point:.zero)
        gate.trackMovement(at:50.6,point:CGPoint(x:20,y:0))
        gate.multiple();gate.end()
        XCTAssertFalse(gate.qualifiesForSlotHold)
    }

    func testMultitouchRemainsBlockedAfterAllFingersLiftUntilFreshSequence() {
        let gate=InteractionTouchGate()
        gate.begin()
        XCTAssertFalse(gate.blocked);XCTAssertTrue(gate.active)
        gate.multiple()
        XCTAssertTrue(gate.blocked)
        gate.end()
        XCTAssertFalse(gate.active);XCTAssertTrue(gate.blocked,"Late activation must still be rejected")
        gate.begin()
        XCTAssertFalse(gate.blocked)
        gate.end()
        XCTAssertFalse(gate.blocked)
    }

    func testViewportProjectionUsesClampedScaleAndRetainsPanUntilReset() {
        let feedback=PaperZoomFeedback()
        feedback.begin(anchor:.topLeading)
        feedback.update(zoom:2,magnification:3,translation:CGSize(width:40,height:-20))
        XCTAssertEqual(feedback.sample.scale,2)
        XCTAssertEqual(feedback.sample.translation,CGSize(width:40,height:-20))
        XCTAssertEqual(feedback.sample.anchor,.topLeading)
        feedback.reset()
        XCTAssertEqual(feedback.sample.scale,1)
        XCTAssertEqual(feedback.sample.translation,.zero)
    }
}
