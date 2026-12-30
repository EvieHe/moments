import XCTest
import CoreGraphics
import UIKit
@testable import MomentsPersonal

final class StickerSweepOrderTests: XCTestCase {
    @MainActor
    func testNativeTrayFramesTrackActualScrollBoundsAndRejectOtherSurfaces() {
        let scroll=UIScrollView(frame:CGRect(x:37,y:120,width:240,height:180))
        scroll.contentSize=CGSize(width:240,height:500)
        let inner=UIView(frame:CGRect(x:10,y:100,width:200,height:200))
        scroll.addSubview(inner)
        let tile=UIView(frame:CGRect(x:20,y:40,width:70,height:50))
        inner.addSubview(tile)
        let elsewhere=UIView(frame:tile.frame)
        let controller=StickerSweepController()
        controller.registerNativeTile(tile,key:"tile")
        controller.registerNativeTile(elsewhere,key:"elsewhere")
        scroll.contentOffset=CGPoint(x:0,y:80)
        XCTAssertEqual(controller.nativeFrames(in:scroll),["tile":CGRect(x:30,y:60,width:70,height:50)])
        scroll.contentOffset=CGPoint(x:0,y:110)
        XCTAssertEqual(controller.nativeFrames(in:scroll),["tile":CGRect(x:30,y:30,width:70,height:50)])
        controller.unregisterNativeTile(elsewhere,key:"tile")
        XCTAssertEqual(controller.nativeFrames(in:scroll).count,1)
        controller.unregisterNativeTile(tile,key:"tile")
        XCTAssertTrue(controller.nativeFrames(in:scroll).isEmpty)
    }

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
