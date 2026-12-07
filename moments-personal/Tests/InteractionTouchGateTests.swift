import SwiftUI
import XCTest
@testable import MomentsPersonal

@MainActor
final class InteractionTouchGateTests:XCTestCase {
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
