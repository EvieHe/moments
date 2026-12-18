import XCTest
import CoreGraphics
@testable import MomentsPersonal

final class StickerSweepOrderTests: XCTestCase {
    func testCoalescedReverseSweepPreservesPhysicalVisitOrder() {
        var sweep=StickerSweepSession(initial:[],start:"right")
        let frames=["left":CGRect(x:0,y:0,width:30,height:30),
                    "middle":CGRect(x:40,y:0,width:30,height:30),
                    "right":CGRect(x:80,y:0,width:30,height:30)]
        sweep.traverse(from:CGPoint(x:95,y:15),to:CGPoint(x:5,y:15),frames:frames,viewport:CGRect(x:0,y:0,width:120,height:50))
        XCTAssertEqual(sweep.visitOrder,["right","middle","left"])
        sweep.traverse(from:CGPoint(x:5,y:15),to:CGPoint(x:95,y:15),frames:frames,viewport:CGRect(x:0,y:0,width:120,height:50))
        XCTAssertEqual(sweep.visitOrder,["right","middle","left"])
        XCTAssertEqual(sweep.selected,Set(["right","middle","left"]))
    }
}
