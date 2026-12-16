import XCTest
@testable import MomentsPersonal

final class DensityMorphTests:XCTestCase {
    func testUniformLibraryFramesMatchGridAndRemainBounded() throws {
        let keys=(0..<10_000).map(String.init)
        let viewport=CGSize(width:390,height:640)
        for columns in 2...6 {
            let width=StickerGridMetrics.tileWidth(viewport:viewport.width,columns:columns)
            let pitch=width+StickerGridMetrics.rowGap
            let grid=CGRect(x:18,y:13-300*pitch,width:354,height:100_000)
            let frames=StickerGridMetrics.visibleFrames(keys:keys,columns:columns,grid:grid,viewport:viewport)
            let index=300*columns
            let actual=try XCTUnwrap(frames[String(index)])
            XCTAssertEqual(actual.minX,18,accuracy:0.01)
            XCTAssertEqual(actual.minY,13,accuracy:0.01)
            XCTAssertEqual(actual.width,width,accuracy:0.01)
            XCTAssertLessThan(frames.count,120)
            XCTAssertNil(frames["0"])
            XCTAssertTrue(frames.values.allSatisfy{$0.intersects(CGRect(origin:.zero,size:viewport))})
        }
    }

    func testOneGestureCanTraverseEntireRangeAndRetainsAnchor() throws {
        let keys=(0..<1000).map(String.init)
        let viewport=CGSize(width:390,height:640)
        let frame=CGRect(x:18,y:100,width:81.75,height:81.75)
        let session=try XCTUnwrap(DensityMorphSession(kind:.stickers,keys:keys,viewport:viewport,
            start:4,frames:["400":frame],point:CGPoint(x:frame.midX,y:frame.midY)))
        XCTAssertEqual(session.snapped(0.5),6)
        XCTAssertEqual(session.snapped(2.1),2)
        for density in stride(from:CGFloat(2),through:6,by:0.1) {
            let rect=session.rect(400,density:density,translation:.zero,settled:false)
            XCTAssertEqual(rect.midX,frame.midX,accuracy:0.1)
            XCTAssertEqual(rect.midY,frame.midY,accuracy:0.1)
            XCTAssertLessThan(session.visible(density:density,translation:.zero,settled:false).count,121)
        }
    }
    func testDensityCentroidDriftDoesNotMoveLockedFocus() throws {
        let viewport=CGSize(width:390,height:640)
        let frame=CGRect(x:18,y:100,width:81.75,height:81.75)
        let keys=(0..<1000).map(String.init)
        for kind in [DensityMorphSession.Kind.stickers,.book] {
            let session=try XCTUnwrap(DensityMorphSession(kind:kind,keys:keys,viewport:viewport,
                start:4,frames:["400":frame],point:CGPoint(x:frame.midX+8,y:frame.midY-6)))
            for scale in [CGFloat(0.55),0.8,1,1.3,2] {
                let d=session.density(scale)
                for settled in [false,true] {
                    let expected=session.rect(400,density:d,translation:.zero,settled:settled)
                    let actual=session.rect(400,density:d,translation:CGSize(width:67,height:-92),settled:settled)
                    XCTAssertEqual(actual,expected)
                    XCTAssertEqual(session.visible(density:d,translation:.zero,settled:settled).map(\.frame),
                        session.visible(density:d,translation:CGSize(width:-43,height:101),settled:settled).map(\.frame))
                }
            }
        }
    }

    func testBookSingleCoverToOverviewKeepsKeyAndInterpolates() throws {
        let keys=(0..<90).map(String.init)
        let viewport=CGSize(width:390,height:560)
        let frame=CGRect(x:20,y:8,width:350,height:544)
        let session=try XCTUnwrap(DensityMorphSession(kind:.book,keys:keys,viewport:viewport,
            start:1,frames:["40":frame],point:CGPoint(x:195,y:280)))
        XCTAssertEqual(session.key,"40")
        XCTAssertEqual(session.snapped(0.24),4)
        let a=session.rect(40,density:1,translation:.zero,settled:false)
        let b=session.rect(40,density:1.5,translation:.zero,settled:false)
        let c=session.rect(40,density:2,translation:.zero,settled:false)
        XCTAssertGreaterThan(a.width,b.width);XCTAssertGreaterThan(b.width,c.width)
        XCTAssertEqual(b.midX,195,accuracy:1)
        XCTAssertEqual(b.midY,280,accuracy:1)
    }
}
