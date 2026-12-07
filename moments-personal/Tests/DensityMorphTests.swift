import XCTest
@testable import MomentsPersonal

final class DensityMorphTests:XCTestCase {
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
