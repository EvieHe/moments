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

    func testSampledFootprintsAllowInterlockingAndRejectRealCollision() throws {
        let side=ObjectAtlasShape.side
        let left=ObjectAtlasShape(occupied:(0..<side*side).map{$0%side<9},darkness:0.8)
        let right=ObjectAtlasShape(occupied:(0..<side*side).map{$0%side>22},darkness:0.2)
        let a=try XCTUnwrap(ObjectAtlasFootprint.make(left,size:CGSize(width:100,height:100),rotation:0,cell:2.5,padding:2))
        let b=try XCTUnwrap(ObjectAtlasFootprint.make(right,size:CGSize(width:100,height:100),rotation:0,cell:2.5,padding:2))
        XCTAssertFalse(a.intersects(b,x:30,y:30,otherX:30,otherY:30))
        XCTAssertTrue(a.intersects(a,x:30,y:30,otherX:30,otherY:30))
        XCTAssertTrue(a.intersects(b,x:30,y:30,otherX:2,otherY:30))
        XCTAssertFalse(a.intersects(b,x:30,y:30,otherX:30,otherY:150))
        let input=(0..<12).map { VectorKitPlanner.Sticker(mediaID:"s\($0)",visibleSize:CGSize(width:1,height:1)) }
        let shapes:[ObjectAtlasShape?]=input.indices.map { $0%2==0 ? left : right }
        let pages=try ObjectAtlasPlanner.plan(input,shapes:shapes)
        XCTAssertEqual(pages.flatMap(\.stickers).map(\.mediaID),input.map(\.mediaID))
        for page in pages {
            let cell:CGFloat=page.canvasSize.width/80
            let padding:CGFloat=page.canvasSize.width*0.014
            for (i,p) in page.stickers.enumerated() {
                _ = try p.editorSizing()
                for q in page.stickers.prefix(i) where p.collisionFrame.intersects(q.collisionFrame) {
                    let first=try XCTUnwrap(ObjectAtlasFootprint.make(try XCTUnwrap(shapes[p.selectionIndex]),size:p.size,rotation:p.rotation,cell:cell,padding:padding))
                    let second=try XCTUnwrap(ObjectAtlasFootprint.make(try XCTUnwrap(shapes[q.selectionIndex]),size:q.size,rotation:q.rotation,cell:cell,padding:padding))
                    XCTAssertFalse(first.intersects(second,x:Int((p.center.x/cell).rounded()),y:Int((p.center.y/cell).rounded()),otherX:Int((q.center.x/cell).rounded()),otherY:Int((q.center.y/cell).rounded())))
                }
            }
        }
    }

    func testAlternativeLayoutsPreserveGeometryAndOrder() throws {
        let ratios:[CGFloat]=[0.65,0.9,1.1,1.6,2.5,0.4]
        let input=(0..<12).map { VectorKitPlanner.Sticker(mediaID:"alt-\($0)",visibleSize:CGSize(width:ratios[$0%ratios.count],height:1)) }
        var centers=[[CGPoint]]()
        for variant in 0..<ObjectAtlasPlanner.variantCount {
            let pages=try ObjectAtlasPlanner.plan(input,variant:variant)
            let placements=pages.flatMap(\.stickers)
            let repeated=try ObjectAtlasPlanner.plan(input,variant:variant).flatMap(\.stickers)
            XCTAssertEqual(placements.map(\.center),repeated.map(\.center))
            XCTAssertEqual(placements.map(\.size),repeated.map(\.size))
            XCTAssertEqual(placements.map(\.mediaID),input.map(\.mediaID))
            for page in pages {
                for (i,p) in page.stickers.enumerated() {
                    _=try p.editorSizing()
                    XCTAssertTrue(CGRect(origin:.zero,size:page.canvasSize).contains(p.collisionFrame))
                    for q in page.stickers.prefix(i) {
                        let overlap=p.collisionFrame.intersection(q.collisionFrame)
                        XCTAssertTrue(overlap.isNull || overlap.width<0.001 || overlap.height<0.001)
                    }
                }
            }
            centers.append(placements.map(\.center))
        }
        XCTAssertNotEqual(centers[0],centers[1])
        XCTAssertThrowsError(try ObjectAtlasPlanner.plan(input,variant:3))
    }
}
