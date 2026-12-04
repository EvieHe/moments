import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class MomentIconTests: XCTestCase {
    func testEveryBundledIconResolves() {
        for name in MomentIcon.names {
            XCTAssertNotNil(UIImage(named: MomentIcon.assetName(name)), name)
        }
        for name in MomentIcon.selectable {
            XCTAssertNotNil(UIImage(named: MomentIcon.assetName(name, selected: true)), name)
        }
    }
}
