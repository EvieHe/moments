import XCTest
import UIKit
@testable import MomentsPersonal

final class VectorKitPlannerTests: XCTestCase {
    private func fixture() throws -> VectorKitTemplate {
        // Synthetic regular slots only: tests pure planning, NOT reference artwork.
        var variants: [String: Any] = [:]
        for count in 1...12 {
            var slots: [[String: Any]] = []
            for i in 0..<count {
                let x = 0.05 + Double(i % 3) * 0.31
                let y = 0.10 + Double(i / 3) * 0.20
                let rotation = Double(i % 3 - 1) * 4
                let slot: [String: Any] = ["x":x,"y":y,"w":0.28,"h":0.17,"fit":"contain","rotation":rotation]
                slots.append(slot)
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
    @MainActor
    func testBundledOriginalAssetsAndTemplateMatrix() throws {
        let catalog = try VectorKitBundle.catalog()
        XCTAssertEqual(catalog.assets.count,187)
        for asset in catalog.assets {
            XCTAssertNotNil(UIImage(named:asset.xcodeAssetName),asset.id)
        }
        let ratios: [CGFloat] = [0.05,0.25,0.5,1,2,4,20]
        for id in ["compression","objects","food-notes"] {
            let template = try VectorKitBundle.template(id)
            let counts = Set(Array(1...template.maxStickersPerPage)+[15,30])
            for n in counts.sorted() {
                for a in ratios {
                    for b in ratios {
                        let input = (0..<n).map { i in
                            VectorKitPlanner.Sticker(mediaID:"asset-\(i)",visibleSize:CGSize(width:i%2 == 0 ? a : b,height:1))
                        }
                        let pages = try VectorKitPlanner.plan(input,template:template)
                        let result = pages.flatMap(\.stickers)
                        XCTAssertEqual(result.map(\.mediaID),input.map(\.mediaID))
                        XCTAssertEqual(pages.count,(n+template.maxStickersPerPage-1)/template.maxStickersPerPage)
                        for page in pages {
                            for i in page.stickers.indices {
                                let p = page.stickers[i]
                                XCTAssertEqual(p.size.width/p.size.height,input[p.selectionIndex].visibleSize.width,accuracy:0.00001)
                                let sizing=try p.editorSizing()
                                XCTAssertTrue((0.25...2.5).contains(sizing.scale))
                                XCTAssertEqual((sizing.baseEdge ?? 108.8)*sizing.scale,max(p.size.width,p.size.height),accuracy:0.00001)
                                XCTAssertTrue(CGRect(origin:.zero,size:page.canvasSize).contains(p.collisionFrame))
                                for j in 0..<i {
                                    let overlap = p.collisionFrame.intersection(page.stickers[j].collisionFrame)
                                    XCTAssertTrue(overlap.isNull || overlap.width <= 0.01 || overlap.height <= 0.01)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
