import XCTest
import UIKit
@testable import MomentsPersonal

final class PaperBoardGeometryTests: XCTestCase {
    @MainActor
    func testCoverCropOnlyLoadsIntersectingObjectsWithoutChangingPositions() {
        let near = PersonalLayer(sticker: "near", at: LayerPoint(x: 0.5, y: 0.5))
        let far = PersonalLayer(sticker: "far", at: LayerPoint(x: 0.5, y: 9))
        let board = PaperBoardGeometry(extent: .init(x: 0, y: 0, width: 340, height: 3400), unit: 1)
        let visible = JournalStaticCanvas.visibleItems([near, far], board: board, height: 480)
        XCTAssertEqual(visible.map(\.id), [near.id])
        XCTAssertEqual(board.local(visible[0].at), CGPoint(x: 170, y: 170))
        XCTAssertEqual(JournalStaticCanvas.visibleItems([near, far], board: board, height: 3400).map(\.id), [near.id, far.id])
    }

    func testHeldEdgeAutoPanHasDeadZoneAndRespectsNavigationTargets() {
        let viewport = CGRect(x: 0, y: 80, width: 340, height: 480)
        XCTAssertEqual(PaperBoardGeometry.edgeVelocity(point: CGPoint(x: 170, y: 300), viewport: viewport, excluded: []), .zero)
        let right = PaperBoardGeometry.edgeVelocity(point: CGPoint(x: 337, y: 300), viewport: viewport, excluded: [])
        XCTAssertGreaterThan(right.x, 300); XCTAssertEqual(right.y, 0)
        let corner = CGPoint(x: 3, y: 556)
        let velocity = PaperBoardGeometry.edgeVelocity(point: corner, viewport: viewport, excluded: [])
        XCTAssertLessThan(velocity.x, 0); XCTAssertGreaterThan(velocity.y, 0)
        XCTAssertEqual(PaperBoardGeometry.edgeVelocity(point: corner, viewport: viewport,
                                                       excluded: [CGRect(x: 0, y: 530, width: 44, height: 44)]), .zero)
        XCTAssertEqual(PaperBoardGeometry.edgeVelocity(point: CGPoint(x: 170, y: 50), viewport: viewport, excluded: []), .zero)
    }

    func testScrollRebaseKeepsLogicalPointDuringZoomAndExpansion() {
        let old = PaperBoardGeometry(extent: .init(x: 0, y: 0, width: 340, height: 680), unit: 1)
        let next = PaperBoardGeometry(extent: .init(x: -340, y: -170, width: 1020, height: 850), unit: 1.7)
        let point = LayerPoint(x: 0.3, y: 0.8)
        let delta = old.scrollDelta(to: next, keeping: point)
        XCTAssertEqual(next.local(point).x - delta.x, old.local(point).x, accuracy: 0.000001)
        XCTAssertEqual(next.local(point).y - delta.y, old.local(point).y, accuracy: 0.000001)
    }

    func testPinchRotateCompensatesAroundGrabbedAnchor() {
        let center = CGPoint(x: 100, y: 100), anchor = CGPoint(x: 130, y: 100)
        let scaled = PaperBoardGeometry.anchoredTranslation(center: center, anchor: anchor, scale: 2,
                                                             radians: 0, drag: .zero)
        XCTAssertEqual(scaled.width, -30, accuracy: 0.000001)
        XCTAssertEqual(scaled.height, 0, accuracy: 0.000001)
        let rotated = PaperBoardGeometry.anchoredTranslation(center: center, anchor: anchor, scale: 1,
                                                              radians: .pi / 2, drag: CGSize(width: 10, height: 20))
        XCTAssertEqual(rotated.width, 40, accuracy: 0.000001)
        XCTAssertEqual(rotated.height, -10, accuracy: 0.000001)
    }

    func testSignedFreePositionAvoidsExistingObject() {
        let layer = PersonalLayer(sticker: "", at: LayerPoint(x: -2, y: -1))
        var page = PersonalPage()
        page.items = [layer]
        let next = page.freePosition(for: layer, near: layer.at)
        let bounds = layer.logicalSize()
        let a = CGRect(x: layer.at.x * 340 - bounds.width / 2, y: layer.at.y * 340 - bounds.height / 2, width: bounds.width, height: bounds.height)
        let b = CGRect(x: next.x * 340 - bounds.width / 2, y: next.y * 340 - bounds.height / 2, width: bounds.width, height: bounds.height)
        XCTAssertFalse(a.intersects(b))
        XCTAssertLessThan(next.x, 0)
    }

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
