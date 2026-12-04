import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class StickerSourceFramingTests: XCTestCase {
    func testPortraitAndLandscapeCoverWindowAtAllZoomAndPanLimits() {
        let window = CGSize(width: 320, height: 180)
        for image in [CGSize(width: 400, height: 600), CGSize(width: 600, height: 400), CGSize(width: 600, height: 200)] {
            for zoom in [1.0, 1.5, 3.0] {
                for x in [-1.0, 0, 1] {
                    for y in [-1.0, 0, 1] {
                        let rect = StickerSourceFraming(zoom: zoom, x: x, y: y).imageFrame(in: window, image: image)
                        XCTAssertLessThanOrEqual(rect.minX, 0.001)
                        XCTAssertLessThanOrEqual(rect.minY, 0.001)
                        XCTAssertGreaterThanOrEqual(rect.maxX, window.width - 0.001)
                        XCTAssertGreaterThanOrEqual(rect.maxY, window.height - 0.001)
                        XCTAssertEqual(rect.width / rect.height, image.width / image.height, accuracy: 0.001)
                    }
                }
            }
        }
    }

    func testFramingIsResolutionIndependentAndClamped() {
        let image = CGSize(width: 400, height: 600)
        let window = CGSize(width: 320, height: 180)
        let crop = StickerSourceFraming.initial.adjusted(in: window, image: image,
            delta: CGSize(width: 999, height: -999), multiplier: 9)
        XCTAssertTrue(crop.valid)
        XCTAssertEqual(crop.zoom, 3)
        XCTAssertEqual(crop.x, 1)
        XCTAssertEqual(crop.y, -1)
        let a = crop.imageFrame(in: window, image: image)
        let b = crop.imageFrame(in: CGSize(width: 960, height: 540), image: image)
        XCTAssertEqual(a.minX * 3, b.minX, accuracy: 0.001)
        XCTAssertEqual(a.minY * 3, b.minY, accuracy: 0.001)
        XCTAssertEqual(a.width * 3, b.width, accuracy: 0.001)
        XCTAssertEqual(a.height * 3, b.height, accuracy: 0.001)
        XCTAssertEqual(StickerShareLayout.topRatio / StickerShareLayout.compositeHeightRatio, 0.581, accuracy: 0.002)
    }
}
