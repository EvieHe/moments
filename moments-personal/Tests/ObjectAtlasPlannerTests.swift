import XCTest
@testable import MomentsPersonal

final class ObjectAtlasPlannerTests: XCTestCase {
    func testAdaptiveAtlasOrderGeometryAndSizing() throws {
        let ratios: [CGFloat] = [0.08,0.45,0.8,1,1.3,2,8]
        for n in [0,1,3,6,9,12,15,16,30] {
            let input = (0..<n).map { i in VectorKitPlanner.Sticker(mediaID:"s\(i)",visibleSize:CGSize(width:ratios[i%ratios.count],height:1)) }
            let pages = try ObjectAtlasPlanner.plan(input)
            let output = pages.flatMap(\.stickers)
            XCTAssertEqual(output.map(\.mediaID),input.map(\.mediaID))
            XCTAssertEqual(output.map(\.selectionIndex),Array(0..<n))
            XCTAssertEqual(pages.count,(n+14)/15)
            for page in pages {
                XCTAssertTrue(page.elements.isEmpty)
                for (i,p) in page.stickers.enumerated() {
                    XCTAssertEqual(p.size.width/p.size.height,input[p.selectionIndex].visibleSize.width,accuracy:0.00001)
                    XCTAssertTrue(CGRect(origin:.zero,size:page.canvasSize).contains(p.collisionFrame))
                    _ = try p.editorSizing()
                    for q in page.stickers.prefix(i) {
                        let overlap=p.collisionFrame.intersection(q.collisionFrame)
                        XCTAssertTrue(overlap.isNull || overlap.width<0.001 || overlap.height<0.001)
                    }
                }
            }
        }
    }

    func testDeterministicAndAspectAdaptive() throws {
        let input = (0..<12).map { i in VectorKitPlanner.Sticker(mediaID:"s\(i)",visibleSize:CGSize(width:i%2==0 ? 1 : 0.5,height:1)) }
        let a = try ObjectAtlasPlanner.plan(input).flatMap(\.stickers)
        let b = try ObjectAtlasPlanner.plan(input).flatMap(\.stickers)
        XCTAssertEqual(a.map(\.center),b.map(\.center))
        XCTAssertEqual(a.map(\.size),b.map(\.size))
        XCTAssertGreaterThan(a.map { max($0.size.width,$0.size.height) }.max()!/a.map { max($0.size.width,$0.size.height) }.min()!,1.3)
        let changed = input.map { VectorKitPlanner.Sticker(mediaID:$0.mediaID,visibleSize:CGSize(width:2,height:1)) }
        XCTAssertNotEqual(a.map(\.center),try ObjectAtlasPlanner.plan(changed).flatMap(\.stickers).map(\.center))
        XCTAssertThrowsError(try ObjectAtlasPlanner.plan([.init(mediaID:"bad",visibleSize:.zero)]))
    }
}
