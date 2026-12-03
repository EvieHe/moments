import XCTest
import UIKit
@testable import MomentsPersonal

final class PaperBoardGeometryTests: XCTestCase {
    func testExpansionAndZoomNeverChangeStoredPoint() {
        let original = LayerPoint(x: 0.25, y: 0.6)
        let a = PaperBoardGeometry(extent: .init(x: 0, y: 0, width: 340, height: 340), unit: 1)
        let b = PaperBoardGeometry(extent: .init(x: -680, y: -340, width: 2040, height: 1700), unit: 0.27)
        XCTAssertEqual(a.logical(a.local(original)).x, original.x, accuracy: 0.000001)
        XCTAssertEqual(b.logical(b.local(original)).x, original.x, accuracy: 0.000001)
        XCTAssertEqual(b.logical(b.local(original)).y, original.y, accuracy: 0.000001)
        let outside = LayerPoint(x: -2, y: 4.5)
        XCTAssertEqual(b.logical(b.local(outside)).x, outside.x, accuracy: 0.000001)
        XCTAssertEqual(b.logical(b.local(outside)).y, outside.y, accuracy: 0.000001)
    }
    func testFitAllUsesRotatedOccupiedBoundsAndAllowsZoomOut() {
        var first = PersonalLayer(sticker: "", at: LayerPoint(x: -2, y: 1))
        first.angle = 45; first.scale = 2
        let second = PersonalLayer(sticker: "", at: LayerPoint(x: 4, y: 8))
        let bounds = PaperBoardGeometry.fitted([first, second])
        XCTAssertLessThan(bounds.minX, -680)
        XCTAssertGreaterThan(bounds.maxY, 2720)
        let viewport = CGSize(width: 390, height: 660)
        let zoom = PaperBoardGeometry.fitZoom(extent: bounds, viewport: viewport, baseWidth: 340)
        XCTAssertLessThan(zoom, 1)
        XCTAssertLessThanOrEqual(bounds.width * zoom, 340.001)
        XCTAssertLessThanOrEqual(bounds.height * zoom, 510.001)
    }
    func testDropMappingIgnoresExpandedCanvasWidth() {
        let canvas = CGRect(x: 10, y: 20, width: 680, height: 850)
        let basis = CGRect(x: 180, y: 360, width: 170, height: 170)
        let drop = PaperBoardGeometry.logicalDrop(LayerPoint(x: 0.5, y: 0.5), canvas: canvas, basisFrame: basis)
        XCTAssertEqual(drop.x, 1, accuracy: 0.000001)
        XCTAssertEqual(drop.y, 0.5, accuracy: 0.000001)
    }
}
