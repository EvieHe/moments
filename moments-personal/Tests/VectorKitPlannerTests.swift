import XCTest
@testable import MomentsPersonal

final class VectorKitPlannerTests: XCTestCase {
    private func fixture() throws -> VectorKitTemplate {
        // Synthetic regular slots only: tests pure planning, NOT reference artwork.
        var variants: [String: Any] = [:]
        for count in 1...12 {
            let slots: [[String: Any]] = (0..<count).map { i in
                ["x":0.05+Double(i%3)*0.31, "y":0.10+Double(i/3)*0.20,
                 "w":0.28, "h":0.17, "fit":"contain", "rotation":Double(i%3-1)*4]
            }
            variants[String(count)] = ["slots":slots, "elements":[]]
        }
        let json: [String: Any] = ["schemaVersion":1,"id":"compression","name":"Test",
          "canvas":["width":900,"height":1200,"background":"#faf8f5","units":"normalized"],
          "maxStickersPerPage":12,"variants":variants]
        return try VectorKitTemplate.decode(JSONSerialization.data(withJSONObject:json),assetIDs:[])
    }
    func testOrderedPaginationAndContain() throws {
        let t = try fixture()
        for count in [0,1,3,6,9,12,15,30] {
            let input = (0..<count).map { i in
                VectorKitPlanner.Sticker(mediaID:"asset-\(i)",visibleSize:CGSize(width:i%2 == 0 ? 800 : 40,height:i%2 == 0 ? 40 : 800))
            }
            let pages = try VectorKitPlanner.plan(input,template:t)
            let output = pages.flatMap(\.stickers)
            XCTAssertEqual(output.map(\.mediaID),input.map(\.mediaID))
            XCTAssertEqual(output.map(\.selectionIndex),Array(0..<count))
            XCTAssertEqual(pages.count,(count+11)/12)
            for page in pages {
                XCTAssertLessThanOrEqual(page.stickers.count,12)
                for p in page.stickers {
                    let expected = input[p.selectionIndex].visibleSize
                    XCTAssertEqual(p.size.width/p.size.height,expected.width/expected.height,accuracy:0.00001)
                    XCTAssertTrue(CGRect(origin:.zero,size:page.canvasSize).contains(p.collisionFrame))
                }
            }
        }
    }
    func testInvalidStickerDoesNotProducePartialPlan() throws {
        let t = try fixture()
        XCTAssertThrowsError(try VectorKitPlanner.plan([.init(mediaID:"bad",visibleSize:.zero)],template:t)) {
            XCTAssertEqual($0 as? VectorKitError,.invalidSticker)
        }
    }
}
