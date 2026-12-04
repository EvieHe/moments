import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class MomentIconTests: XCTestCase {
    func testStartupRecoveryUsesAvailableSystemSymbols() {
        for name in MomentIcon.names {
            XCTAssertNotNil(UIImage(systemName: MomentIcon.fallbackSymbol(name)), name)
        }
    }
    func testAllBundledIconNamesResolve() {
        for name in MomentIcon.names {
            XCTAssertNotNil(UIImage(named: MomentIcon.assetName(name)), name)
        }
    }
    func testAssetNamesRemainStableForFutureValidation() {
        XCTAssertEqual(MomentIcon.assetName("calendar", selected: true), "moments-calendar-selected")
        XCTAssertEqual(MomentIcon.assetName("book.closed"), "moments-book-closed")
    }
}
