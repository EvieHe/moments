import XCTest
import UIKit
@testable import Moments

final class WatercolorVisualTests: XCTestCase {
    func testApprovedVisualAssetsAreInAppBundle() {
        let names = [
            "watercolor-ivory", "watercolor-control",
            "month-prev", "month-next", "add-paint",
            "a01-flower-vase", "a02-breakfast-coffee", "a03-french-cottage",
            "a04-picnic-basket", "a05-books-peach", "a06-couple-leaning",
            "a07-cafe-for-two", "a08-holding-hands", "a09-couple-walking",
            "a10-cat-butterfly", "a11-travel-suitcase", "a12-sealed-envelope",
            "a13-floral-ticket", "a14-rose-ribbon", "a15-floral-gift-box",
            "a16-strawberry-cake", "a17-lakeside-town", "a18-leaf-sprig",
            "a19-pink-blossoms", "a20-cherries", "a21-moon-stars", "a22-dusky-clouds"
        ]
        for name in names {
            XCTAssertNotNil(UIImage(named: name), "Missing approved resource: \(name)")
        }
    }

    func testWishIllustrationSelectionUsesExistingCategory() {
        XCTAssertEqual(MomentsArt.wish("美食"), "a02-breakfast-coffee")
        XCTAssertEqual(MomentsArt.wish("宅家"), "a03-french-cottage")
        XCTAssertEqual(MomentsArt.wish("户外"), "a04-picnic-basket")
        XCTAssertEqual(MomentsArt.wish("旅行"), "a11-travel-suitcase")
        XCTAssertEqual(MomentsArt.wish("自由安排"), "a01-flower-vase")
    }
}
